package toml

import "core:fmt"
import "core:mem"
import "core:reflect"
import "core:strconv"
import "core:strings"
import "core:time"

Marshal_Error :: enum {
	None,
	Invalid_Input,
	Unsupported_Type,
}

marshal :: proc(data: any) -> ([]u8, Marshal_Error) {
	builder := strings.builder_make()
	defer strings.builder_destroy(&builder)

	err := marshal_value(data, &builder, "")
	if err != .None {
		return nil, err
	}

	result := strings.to_string(builder)
	return transmute([]u8)strings.clone(result), .None
}

marshal_value :: proc(data: any, builder: ^strings.Builder, key_prefix: string) -> Marshal_Error {
	data_info := type_info_of(data.id)
	data_ptr := data.data

	// Handle pointer types
	if ptr_info, is_ptr := data_info.variant.(reflect.Type_Info_Pointer); is_ptr {
		if data_ptr == nil {
			return .Invalid_Input
		}
		elem_ptr := (^rawptr)(data_ptr)^
		if elem_ptr == nil {
			return .Invalid_Input
		}
		elem_data := any {
			data = elem_ptr,
			id	 = ptr_info.elem.id,
		}
		return marshal_value(elem_data, builder, key_prefix)
	}

	// Handle named types (resolve to base type)
	actual_type_info := data_info
	if named_info, is_named := data_info.variant.(reflect.Type_Info_Named); is_named {
		actual_type_info = named_info.base
	}

	// Check for time.Time specifically before general struct handling
	if named_info, is_named := data_info.variant.(reflect.Type_Info_Named); is_named {
		if named_info.name == "Time" {
			if key_prefix != "" {
				strings.write_string(builder, key_prefix)
				strings.write_string(builder, " = ")
			}
			time_val := (^time.Time)(data_ptr)^
			marshal_time(time_val, builder)
			if key_prefix != "" {
				strings.write_string(builder, "\n")
			}
			return .None
		}
	}

	#partial switch info in actual_type_info.variant {
	case reflect.Type_Info_Struct:
		return marshal_struct(data_ptr, info, builder, key_prefix)
	case reflect.Type_Info_String:
		if key_prefix != "" {
			strings.write_string(builder, key_prefix)
			strings.write_string(builder, " = ")
		}
		str_val := (^string)(data_ptr)^
		marshal_string(str_val, builder)
		if key_prefix != "" {
			strings.write_string(builder, "\n")
		}
	case reflect.Type_Info_Integer:
		if key_prefix != "" {
			strings.write_string(builder, key_prefix)
			strings.write_string(builder, " = ")
		}
		marshal_integer(data_ptr, actual_type_info, builder)
		if key_prefix != "" {
			strings.write_string(builder, "\n")
		}
	case reflect.Type_Info_Float:
		if key_prefix != "" {
			strings.write_string(builder, key_prefix)
			strings.write_string(builder, " = ")
		}
		marshal_float(data_ptr, actual_type_info, builder)
		if key_prefix != "" {
			strings.write_string(builder, "\n")
		}
	case reflect.Type_Info_Boolean:
		if key_prefix != "" {
			strings.write_string(builder, key_prefix)
			strings.write_string(builder, " = ")
		}
		bool_val := (^bool)(data_ptr)^
		strings.write_string(builder, bool_val ? "true" : "false")
		if key_prefix != "" {
			strings.write_string(builder, "\n")
		}
	case reflect.Type_Info_Slice:
		if key_prefix != "" {
			strings.write_string(builder, key_prefix)
			strings.write_string(builder, " = ")
		}
		marshal_slice(data_ptr, info, builder)
		if key_prefix != "" {
			strings.write_string(builder, "\n")
		}
	case reflect.Type_Info_Array:
		if key_prefix != "" {
			strings.write_string(builder, key_prefix)
			strings.write_string(builder, " = ")
		}
		marshal_array(data_ptr, info, builder)
		if key_prefix != "" {
			strings.write_string(builder, "\n")
		}
	case:
		// Check for time.Time specifically
		if named_info, is_named := data_info.variant.(reflect.Type_Info_Named); is_named {
			if named_info.name == "Time" {
				if key_prefix != "" {
					strings.write_string(builder, key_prefix)
					strings.write_string(builder, " = ")
				}
				time_val := (^time.Time)(data_ptr)^
				marshal_time(time_val, builder)
				if key_prefix != "" {
					strings.write_string(builder, "\n")
				}
				return .None
			}
		}
		return .Unsupported_Type
	}

	return .None
}

marshal_struct :: proc(
	data_ptr: rawptr,
	struct_info: reflect.Type_Info_Struct,
	builder: ^strings.Builder,
	key_prefix: string,
) -> Marshal_Error {
	field_count := int(struct_info.field_count)

	// First pass: marshal simple fields
	for idx := 0; idx < field_count; idx += 1 {
		field_name := struct_info.names[idx]
		field_type := struct_info.types[idx]
		field_offset := struct_info.offsets[idx]
		field_ptr := rawptr(uintptr(data_ptr) + field_offset)

		// When inside a table section, just use the field name
		full_key := field_name

		// Check for time.Time specifically before resolving named types
		if named_info, is_named := field_type.variant.(reflect.Type_Info_Named); is_named {
			if named_info.name == "Time" {
				field_data := any {
					data = field_ptr,
					id	 = field_type.id,
				}
				err := marshal_value(field_data, builder, full_key)
				if err != .None {
					return err
				}
				continue
			}
		}

		// Handle named types
		actual_field_type := field_type
		if named_info, is_named := field_type.variant.(reflect.Type_Info_Named); is_named {
			actual_field_type = named_info.base
		}

		// Skip nested structs for first pass
		if _, is_struct := actual_field_type.variant.(reflect.Type_Info_Struct); is_struct {
			continue
		}

		field_data := any {
			data = field_ptr,
			id	 = field_type.id,
		}
		err := marshal_value(field_data, builder, full_key)
		if err != .None {
			return err
		}
	}

	// Second pass: marshal nested structs as tables
	for idx := 0; idx < field_count; idx += 1 {
		field_name := struct_info.names[idx]
		field_type := struct_info.types[idx]
		field_offset := struct_info.offsets[idx]
		field_ptr := rawptr(uintptr(data_ptr) + field_offset)

		// Skip time.Time in second pass as it was handled in first pass
		if named_info, is_named := field_type.variant.(reflect.Type_Info_Named); is_named {
			if named_info.name == "Time" {
				continue
			}
		}

		// Handle named types
		actual_field_type := field_type
		if named_info, is_named := field_type.variant.(reflect.Type_Info_Named); is_named {
			actual_field_type = named_info.base
		}

		if nested_struct_info, is_struct := actual_field_type.variant.(reflect.Type_Info_Struct);
		   is_struct {
			table_name := field_name
			if key_prefix != "" {
				table_name = fmt.tprintf("%s.%s", key_prefix, field_name)
			}

			strings.write_string(builder, "\n[")
			strings.write_string(builder, table_name)
			strings.write_string(builder, "]\n")

			// For nested structures within nested structures, pass the table name to continue building the path
			err := marshal_struct(field_ptr, nested_struct_info, builder, table_name)
			if err != .None {
				return err
			}
		}
	}

	return .None
}

marshal_string :: proc(str: string, builder: ^strings.Builder) {
	// Check if string contains newlines - if so, use multiline string syntax
	has_newlines := false
	for ch in str {
		if ch == '\n' {
			has_newlines = true
			break
		}
	}

	if has_newlines {
		// Use multiline string syntax
		strings.write_string(builder, "\"\"\"\n")

		for ch in str {
			switch ch {
			case '\\':
				strings.write_string(builder, "\\\\")
			case '"':
				// In multiline strings, we only need to escape triple quotes
				strings.write_rune(builder, ch)
			case:
				strings.write_rune(builder, ch)
			}
		}

		strings.write_string(builder, "\"\"\"")
	} else {
		// Use regular string syntax
		strings.write_string(builder, "\"")

		for ch in str {
			switch ch {
			case '"':
				strings.write_string(builder, "\\\"")
			case '\\':
				strings.write_string(builder, "\\\\")
			case '\n':
				strings.write_string(builder, "\\n")
			case '\r':
				strings.write_string(builder, "\\r")
			case '\t':
				strings.write_string(builder, "\\t")
			case:
				strings.write_rune(builder, ch)
			}
		}

		strings.write_string(builder, "\"")
	}
}

marshal_integer :: proc(
	data_ptr: rawptr,
	type_info: ^reflect.Type_Info,
	builder: ^strings.Builder,
) {
	switch type_info.size {
	case 1:
		val := (^i8)(data_ptr)^
		str := fmt.tprintf("%d", val)
		strings.write_string(builder, str)
	case 2:
		val := (^i16)(data_ptr)^
		str := fmt.tprintf("%d", val)
		strings.write_string(builder, str)
	case 4:
		val := (^i32)(data_ptr)^
		str := fmt.tprintf("%d", val)
		strings.write_string(builder, str)
	case 8:
		val := (^i64)(data_ptr)^
		str := fmt.tprintf("%d", val)
		strings.write_string(builder, str)
	case:
		val := (^int)(data_ptr)^
		str := fmt.tprintf("%d", val)
		strings.write_string(builder, str)
	}
}

marshal_float :: proc(data_ptr: rawptr, type_info: ^reflect.Type_Info, builder: ^strings.Builder) {
	switch type_info.size {
	case 4:
		val := (^f32)(data_ptr)^
		str := fmt.tprintf("%g", val)
		strings.write_string(builder, str)
	case 8:
		val := (^f64)(data_ptr)^
		str := fmt.tprintf("%g", val)
		strings.write_string(builder, str)
	}
}

marshal_slice :: proc(data_ptr: rawptr, info: reflect.Type_Info_Slice, builder: ^strings.Builder) {
	slice_raw := (^mem.Raw_Slice)(data_ptr)
	elem_type := info.elem
	elem_size := elem_type.size

	strings.write_string(builder, "[")

	for i := 0; i < slice_raw.len; i += 1 {
		if i > 0 {
			strings.write_string(builder, ", ")
		}

		elem_ptr := rawptr(uintptr(slice_raw.data) + uintptr(i * elem_size))
		elem_data := any {
			data = elem_ptr,
			id	 = elem_type.id,
		}
		marshal_value(elem_data, builder, "")
	}

	strings.write_string(builder, "]")
}

marshal_array :: proc(data_ptr: rawptr, info: reflect.Type_Info_Array, builder: ^strings.Builder) {
	elem_type := info.elem
	elem_size := elem_type.size
	array_count := info.count

	strings.write_string(builder, "[")

	for i := 0; i < array_count; i += 1 {
		if i > 0 {
			strings.write_string(builder, ", ")
		}

		elem_ptr := rawptr(uintptr(data_ptr) + uintptr(i * elem_size))
		elem_data := any {
			data = elem_ptr,
			id	 = elem_type.id,
		}
		marshal_value(elem_data, builder, "")
	}

	strings.write_string(builder, "]")
}

marshal_time :: proc(t: time.Time, builder: ^strings.Builder) {
	year, month, day := time.date(t)
	hour, min, sec := time.clock(t)

	datetime_str := fmt.tprintf(
		"%04d-%02d-%02dT%02d:%02d:%02d",
		year,
		int(month),
		day,
		hour,
		min,
		sec,
	)
	strings.write_string(builder, datetime_str)
}
