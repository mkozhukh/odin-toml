package toml

import "core:strings"
import "core:testing"
import "core:time"

@(test)
test_basic_types_round_trip :: proc(t: ^testing.T) {
	Basic_Types :: struct {
		str_field:	 string,
		int_field:	 i64,
		float_field: f64,
		bool_field:	 bool,
	}

	original := Basic_Types {
		str_field	= "Hello, World!",
		int_field	= 42,
		float_field = 3.14159,
		bool_field	= true,
	}

	// Marshal
	marshaled, m_err := marshal(original)
	testing.expect(t, m_err == .None, "Marshal should succeed")

	// Unmarshal
	restored: Basic_Types
	u_err := unmarshal(string(marshaled), &restored)
	testing.expect(t, u_err == .None, "Unmarshal should succeed")

	// Verify
	testing.expect_value(t, restored.str_field, original.str_field)
	testing.expect_value(t, restored.int_field, original.int_field)
	testing.expect_value(t, restored.float_field, original.float_field)
	testing.expect_value(t, restored.bool_field, original.bool_field)
}

@(test)
test_nested_structures_round_trip :: proc(t: ^testing.T) {
	Nested_Struct :: struct {
		title:	string,
		config: struct {
			host:	  string,
			port:	  i64,
			settings: struct {
				timeout: i64,
				retries: i64,
			},
		},
	}

	original := Nested_Struct {
		title = "Test App",
		config = {host = "localhost", port = 8080, settings = {timeout = 30, retries = 3}},
	}

	marshaled, m_err := marshal(original)
	testing.expect(t, m_err == .None, "Marshal should succeed")

	restored: Nested_Struct
	u_err := unmarshal(string(marshaled), &restored)
	testing.expect(t, u_err == .None, "Unmarshal should succeed")

	testing.expect_value(t, restored.title, original.title)
	testing.expect_value(t, restored.config.host, original.config.host)
	testing.expect_value(t, restored.config.port, original.config.port)
	testing.expect_value(t, restored.config.settings.timeout, original.config.settings.timeout)
	testing.expect_value(t, restored.config.settings.retries, original.config.settings.retries)
}

@(test)
test_arrays_slices_round_trip :: proc(t: ^testing.T) {
	Array_Struct :: struct {
		numbers: []i64,
		strings: []string,
	}

	original := Array_Struct {
		numbers = {1, 2, 3, 4, 5},
		strings = {"apple", "banana", "cherry"},
	}

	marshaled, m_err := marshal(original)
	testing.expect(t, m_err == .None, "Marshal should succeed")

	restored: Array_Struct
	u_err := unmarshal(string(marshaled), &restored)
	testing.expect(t, u_err == .None, "Unmarshal should succeed")

	// Verify arrays
	testing.expect_value(t, len(restored.numbers), len(original.numbers))
	for i := 0; i < len(original.numbers); i += 1 {
		testing.expectf(
			t,
			restored.numbers[i] == original.numbers[i],
			"numbers[%d]: expected %d, got %d",
			i,
			original.numbers[i],
			restored.numbers[i],
		)
	}

	testing.expect_value(t, len(restored.strings), len(original.strings))
	for i := 0; i < len(original.strings); i += 1 {
		testing.expectf(
			t,
			restored.strings[i] == original.strings[i],
			"strings[%d]: expected %s, got %s",
			i,
			original.strings[i],
			restored.strings[i],
		)
	}
}

@(test)
test_multiline_strings_round_trip :: proc(t: ^testing.T) {
	Multiline_Struct :: struct {
		single_line: string,
		multi_line:	 string,
		code:		 string,
	}

	original := Multiline_Struct {
		single_line = "This is a single line",
		multi_line	= "Line 1\nLine 2\nLine 3",
		code		= "def hello():\n	 print('Hello')\n	 return 42",
	}

	marshaled, m_err := marshal(original)
	testing.expect(t, m_err == .None, "Marshal should succeed")

	restored: Multiline_Struct
	u_err := unmarshal(string(marshaled), &restored)
	testing.expect(t, u_err == .None, "Unmarshal should succeed")

	testing.expect_value(t, restored.single_line, original.single_line)
	testing.expect_value(t, restored.multi_line, original.multi_line)
	testing.expect_value(t, restored.code, original.code)
}

@(test)
test_special_characters_round_trip :: proc(t: ^testing.T) {
	Special_Chars :: struct {
		quoted:	 string,
		escaped: string,
		unicode: string,
	}

	original := Special_Chars {
		quoted	= `He said "Hello"`,
		escaped = "Tab:\tNewline:\nBackslash:\\",
		unicode = "Café ☕",
	}

	marshaled, m_err := marshal(original)
	testing.expect(t, m_err == .None, "Marshal should succeed")

	restored: Special_Chars
	u_err := unmarshal(string(marshaled), &restored)
	testing.expect(t, u_err == .None, "Unmarshal should succeed")

	testing.expect_value(t, restored.quoted, original.quoted)
	testing.expect_value(t, restored.escaped, original.escaped)
	testing.expect_value(t, restored.unicode, original.unicode)
}

@(test)
test_number_type_conversions :: proc(t: ^testing.T) {
	Number_Conversion :: struct {
		int_to_float: f64, // Will receive integer from TOML
		float_to_int: i64, // Will receive float from TOML (if whole number)
	}

	toml_str := `
		int_to_float = 100
		float_to_int = 42.0
	`


	converted: Number_Conversion
	u_err := unmarshal(toml_str, &converted)
	testing.expect(t, u_err == .None, "Unmarshal should succeed")

	testing.expect_value(t, converted.int_to_float, 100.0)
	testing.expect_value(t, converted.float_to_int, i64(42))
}

@(test)
test_case_insensitive_field_matching :: proc(t: ^testing.T) {
	Case_Test :: struct {
		FirstName:	  string,
		LastName:	  string,
		EmailAddress: string,
	}

	toml_str := `
		firstname = "John"
		lastname = "Doe"
		emailaddress = "john@example.com"
	`


	case_result: Case_Test
	u_err := unmarshal(toml_str, &case_result)
	testing.expect(t, u_err == .None, "Unmarshal should succeed")

	testing.expect_value(t, case_result.FirstName, "John")
	testing.expect_value(t, case_result.LastName, "Doe")
	testing.expect_value(t, case_result.EmailAddress, "john@example.com")
}

@(test)
test_time_handling :: proc(t: ^testing.T) {
	Time_Struct :: struct {
		created: time.Time,
		updated: time.Time,
	}

	now := time.now()
	original := Time_Struct {
		created = now,
		updated = now,
	}

	marshaled, m_err := marshal(original)
	testing.expect(t, m_err == .None, "Marshal should succeed")

	// Check that it marshals to a datetime string
	marshaled_str := string(marshaled)
	testing.expect(
		t,
		strings.contains(marshaled_str, "created = 20"),
		"Should contain created datetime",
	)
	testing.expect(
		t,
		strings.contains(marshaled_str, "updated = 20"),
		"Should contain updated datetime",
	)
}

@(test)
test_empty_values_round_trip :: proc(t: ^testing.T) {
	Empty_Values :: struct {
		empty_string: string,
		zero_int:	  i64,
		zero_float:	  f64,
		false_bool:	  bool,
	}

	original := Empty_Values {
		empty_string = "",
		zero_int	 = 0,
		zero_float	 = 0.0,
		false_bool	 = false,
	}

	marshaled, m_err := marshal(original)
	testing.expect(t, m_err == .None, "Marshal should succeed")

	restored: Empty_Values
	u_err := unmarshal(string(marshaled), &restored)
	testing.expect(t, u_err == .None, "Unmarshal should succeed")

	testing.expect_value(t, restored.empty_string, original.empty_string)
	testing.expect_value(t, restored.zero_int, original.zero_int)
	testing.expect_value(t, restored.zero_float, original.zero_float)
	testing.expect_value(t, restored.false_bool, original.false_bool)
}

@(test)
test_array_of_tables_unmarshal :: proc(t: ^testing.T) {
	Product :: struct {
		name:  string,
		price: f64,
		tags:  []string,
	}

	Products_List :: struct {
		title:	  string,
		products: []Product,
	}

	toml_str := `
		title = "Product Catalog"
		
		[[products]]
		name = "Widget"
		price = 19.99
		tags = ["tool", "metal"]
		
		[[products]]
		name = "Gadget"
		price = 29.99
		tags = ["electronic", "plastic"]
	`


	products_result: Products_List
	u_err := unmarshal(toml_str, &products_result)
	testing.expect(t, u_err == .None, "Unmarshal should succeed")

	testing.expect_value(t, products_result.title, "Product Catalog")
	testing.expect_value(t, len(products_result.products), 2)

	if len(products_result.products) >= 2 {
		testing.expect_value(t, products_result.products[0].name, "Widget")
		testing.expect_value(t, products_result.products[0].price, 19.99)
		testing.expect_value(t, len(products_result.products[0].tags), 2)

		testing.expect_value(t, products_result.products[1].name, "Gadget")
		testing.expect_value(t, products_result.products[1].price, 29.99)
		testing.expect_value(t, len(products_result.products[1].tags), 2)
	}
}

@(test)
test_edge_cases :: proc(t: ^testing.T) {
	// Test parsing empty TOML
	empty_result := parse("")
	testing.expect(t, empty_result.success, "Empty TOML should parse successfully")

	// Test unmarshaling to nil pointer
	nil_ptr: ^int = nil
	err := unmarshal("value = 42", nil_ptr)
	testing.expect(t, err == .Invalid_Target, "Should fail with Invalid_Target for nil pointer")

	// Test marshaling nil pointer
	nil_data, m_err := marshal(nil_ptr)
	testing.expect(
		t,
		m_err == .Invalid_Input || len(nil_data) == 0,
		"Marshaling nil should fail or return empty",
	)
}

@(test)
test_complex_nested_example :: proc(t: ^testing.T) {
	Config :: struct {
		title:	  string,
		owner:	  struct {
			name: string,
			dob:  string, // Using string for simplicity in test
		},
		database: struct {
			server:			string,
			ports:			[]i64,
			connection_max: i64,
			enabled:		bool,
		},
	}

	toml_str := `
		title = "TOML Example"
		
		[owner]
		name = "Tom Preston-Werner"
		dob = "1979-05-27T07:32:00Z"
		
		[database]
		server = "192.168.1.1"
		ports = [8001, 8001, 8002]
		connection_max = 5000
		enabled = true
	`


	config: Config
	u_err := unmarshal(toml_str, &config)
	testing.expect(t, u_err == .None, "Unmarshal should succeed")

	testing.expect_value(t, config.title, "TOML Example")
	testing.expect_value(t, config.owner.name, "Tom Preston-Werner")
	testing.expect_value(t, config.database.server, "192.168.1.1")
	testing.expect_value(t, config.database.connection_max, i64(5000))
	testing.expect_value(t, config.database.enabled, true)
	testing.expect_value(t, len(config.database.ports), 3)
}
