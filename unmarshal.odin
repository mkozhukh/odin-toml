package toml

import "core:fmt"
import "core:mem"
import "core:os"
import "core:reflect"
import "core:strings"
import "core:time"
import "core:unicode"

Unmarshal_Error :: enum {
	None,
	File_Not_Found,
	Parse_Failed,
	Type_Mismatch,
	Invalid_Target,
}

unmarshal_file :: proc(filename: string, target: any) -> Unmarshal_Error {
	data, ok := os.read_entire_file(filename)
	if !ok {
		return .File_Not_Found
	}
	defer delete(data)

	input := string(data)
	result := parse(input)

	if !result.success {
		return .Parse_Failed
	}

	return unmarshal_value(result.value, target)
}

unmarshal :: proc(toml_string: string, target: any) -> Unmarshal_Error {
	result := parse(toml_string)

	if !result.success {
		return .Parse_Failed
	}

	return unmarshal_value(result.value, target)
}

unmarshal_value :: proc(value: Value, target: any) -> Unmarshal_Error {
	target_info := type_info_of(target.id)
	target_ptr := target.data

	// Target must be a pointer
	ptr_info, is_ptr := target_info.variant.(reflect.Type_Info_Pointer)
	if !is_ptr {
		return .Invalid_Target
	}

	// Get the underlying type
	elem_info := ptr_info.elem

	// Check if the pointer is nil
	if target_ptr == nil {
		return .Invalid_Target
	}

	// Handle the root table
	if table, is_table := value.(^map[string]Value); is_table {
		// target_ptr is the pointer itself, we need what it points to
		actual_ptr := (^rawptr)(target_ptr)^
		if actual_ptr == nil {
			return .Invalid_Target
		}
		return unmarshal_table(table, actual_ptr, elem_info)
	}
	return .Type_Mismatch
}

unmarshal_table :: proc(
	table: ^map[string]Value,
	target_ptr: rawptr,
	type_info: ^reflect.Type_Info,
) -> Unmarshal_Error {

	// Handle named types (user-defined structs)
	actual_type_info := type_info
	if named_info, is_named := type_info.variant.(reflect.Type_Info_Named); is_named {
		actual_type_info = named_info.base
	}

	struct_info, is_struct := actual_type_info.variant.(reflect.Type_Info_Struct)
	if !is_struct {
		return .Type_Mismatch
	}

	// Iterate through struct fields
	field_count := int(struct_info.field_count)
	for idx := 0; idx < field_count; idx += 1 {
		field := struct_info.names[idx]
		field_info := struct_info.types[idx]
		field_offset := struct_info.offsets[idx]
		field_ptr := rawptr(uintptr(target_ptr) + field_offset)

		// Try to find matching field in TOML table (case-insensitive)
		field_lower := strings.to_lower(field)
		defer delete(field_lower)

		// Try exact match first
		val, ok := table[field]
		if ok {
			unmarshal_field(val, field_ptr, field_info)
			continue
		}

		// Try lowercase match
		val, ok = table[field_lower]
		if ok {
			unmarshal_field(val, field_ptr, field_info)
			continue
		}

		// Try case-insensitive search
		for key, v in table {
			key_lower := strings.to_lower(key)
			defer delete(key_lower)
			if key_lower == field_lower {
				unmarshal_field(v, field_ptr, field_info)
				break
			}
		}
	}

	return .None
}

unmarshal_field :: proc(
	value: Value,
	field_ptr: rawptr,
	field_type: ^reflect.Type_Info,
) -> Unmarshal_Error {
	// Handle named types (resolve to base type)
	actual_field_type := field_type
	if named_info, is_named := field_type.variant.(reflect.Type_Info_Named); is_named {
		actual_field_type = named_info.base
	}

	// Check for time.Time first
	if t, is_time := value.(time.Time); is_time {
		// Check if the field is also time.Time
		if named, is_named := field_type.variant.(reflect.Type_Info_Named); is_named {
			if named.name == "Time" {
				(^time.Time)(field_ptr)^ = t
				return .None
			}
		}
	}

	#partial switch v in value {
	case string:
		if _, is_string := actual_field_type.variant.(reflect.Type_Info_String); is_string {
			(^string)(field_ptr)^ = v
		}

	case i64:
		#partial switch info in actual_field_type.variant {
		case reflect.Type_Info_Integer:
			switch actual_field_type.size {
			case 1:
				(^i8)(field_ptr)^ = i8(v)
			case 2:
				(^i16)(field_ptr)^ = i16(v)
			case 4:
				(^i32)(field_ptr)^ = i32(v)
			case 8:
				(^i64)(field_ptr)^ = v
			case:
				// Default int size
				(^int)(field_ptr)^ = int(v)
			}
		case reflect.Type_Info_Float:
			// Allow integer values to be converted to float fields
			switch actual_field_type.size {
			case 4:
				(^f32)(field_ptr)^ = f32(v)
			case 8:
				(^f64)(field_ptr)^ = f64(v)
			}
		}

	case f64:
		#partial switch info in actual_field_type.variant {
		case reflect.Type_Info_Float:
			switch actual_field_type.size {
			case 4:
				(^f32)(field_ptr)^ = f32(v)
			case 8:
				(^f64)(field_ptr)^ = v
			}
		case reflect.Type_Info_Integer:
			// Allow float values to be converted to integer fields if they're whole numbers
			if v == f64(i64(v)) {	// Check if it's a whole number
				int_val := i64(v)
				switch actual_field_type.size {
				case 1:
					(^i8)(field_ptr)^ = i8(int_val)
				case 2:
					(^i16)(field_ptr)^ = i16(int_val)
				case 4:
					(^i32)(field_ptr)^ = i32(int_val)
				case 8:
					(^i64)(field_ptr)^ = int_val
				case:
					// Default int size
					(^int)(field_ptr)^ = int(int_val)
				}
			}
		}

	case bool:
		if _, is_bool := actual_field_type.variant.(reflect.Type_Info_Boolean); is_bool {
			(^bool)(field_ptr)^ = v
		}

	case []Value:
		// Handle arrays/slices
		if slice_info, is_slice := actual_field_type.variant.(reflect.Type_Info_Slice); is_slice {
			unmarshal_slice(v, field_ptr, slice_info)
		} else if array_info, is_array := actual_field_type.variant.(reflect.Type_Info_Array);
		   is_array {
			unmarshal_array(v, field_ptr, array_info)
		}

	case ^map[string]Value:
		// Handle nested structures
		if _, is_struct := actual_field_type.variant.(reflect.Type_Info_Struct); is_struct {
			unmarshal_table(v, field_ptr, actual_field_type)
		} else if ptr_info, is_ptr := actual_field_type.variant.(reflect.Type_Info_Pointer);
		   is_ptr {
			// Allocate memory for the nested struct
			if struct_info, is_struct := ptr_info.elem.variant.(reflect.Type_Info_Struct);
			   is_struct {
				nested_ptr := new_clone(ptr_info.elem.size, ptr_info.elem.align)
				(^rawptr)(field_ptr)^ = nested_ptr
				unmarshal_table(v, nested_ptr, ptr_info.elem)
			}
		}
	}

	return .None
}

unmarshal_slice :: proc(
	values: []Value,
	field_ptr: rawptr,
	slice_info: reflect.Type_Info_Slice,
) -> Unmarshal_Error {
	elem_type := slice_info.elem
	elem_size := elem_type.size

	// Create a new slice
	slice_len := len(values)
	if slice_len == 0 {
		return .None
	}

	// Allocate memory for slice elements
	data := make([]byte, slice_len * elem_size)

	// Set up the slice using raw memory operations
	slice_raw := (^mem.Raw_Slice)(field_ptr)
	slice_raw.data = raw_data(data)
	slice_raw.len = slice_len

	// Unmarshal each element
	for value, idx in values {
		elem_ptr := rawptr(uintptr(slice_raw.data) + uintptr(idx * elem_size))
		unmarshal_field(value, elem_ptr, elem_type)
	}

	return .None
}

unmarshal_array :: proc(
	values: []Value,
	field_ptr: rawptr,
	array_info: reflect.Type_Info_Array,
) -> Unmarshal_Error {
	elem_type := array_info.elem
	elem_size := elem_type.size
	array_count := array_info.count

	// Unmarshal each element up to array size
	for i := 0; i < min(len(values), array_count); i += 1 {
		elem_ptr := rawptr(uintptr(field_ptr) + uintptr(i * elem_size))
		unmarshal_field(values[i], elem_ptr, elem_type)
	}

	return .None
}

// Helper to allocate memory with proper alignment
new_clone :: proc(size: int, align: int) -> rawptr {
	ptr, _ := mem.alloc(size, align)
	return ptr
}
