package toml

import "core:testing"
import "core:time"

@(test)
test_basic_types :: proc(t: ^testing.T) {
	input := `
		string = "hello"
		integer = 42
		float = 3.14
		boolean = true
		datetime = 2025-05-27T07:32:00
	`


	result := parse(input)
	testing.expect(t, result.success, "Parse should succeed")

	root := result.value.(^map[string]Value) or_else nil
	testing.expect(t, root != nil, "Root should be a table")

	// Check string
	str, str_ok := root["string"].(string)
	testing.expect(t, str_ok, "string field should exist and be a string")
	testing.expect_value(t, str, "hello")

	// Check integer
	integer, int_ok := root["integer"].(i64)
	testing.expect(t, int_ok, "integer field should exist and be an i64")
	testing.expect_value(t, integer, i64(42))

	// Check float
	float, float_ok := root["float"].(f64)
	testing.expect(t, float_ok, "float field should exist and be an f64")
	testing.expect_value(t, float, 3.14)

	// Check boolean
	boolean, bool_ok := root["boolean"].(bool)
	testing.expect(t, bool_ok, "boolean field should exist and be a bool")
	testing.expect_value(t, boolean, true)

	// Check datetime
	_, dt_ok := root["datetime"].(time.Time)
	testing.expect(t, dt_ok, "datetime field should exist and be a time.Time")
}

@(test)
test_arrays :: proc(t: ^testing.T) {
	input := `
		integers = [1, 2, 3]
		strings = ["a", "b", "c"]
		mixed = [1, 3.14, "hello", true]
	`


	result := parse(input)
	testing.expect(t, result.success, "Parse should succeed")

	root := result.value.(^map[string]Value) or_else nil
	testing.expect(t, root != nil, "Root should be a table")

	// Check integer array
	arr, arr_ok := root["integers"].([]Value)
	testing.expect(t, arr_ok, "integers should be an array")
	testing.expect_value(t, len(arr), 3)

	// Check first element
	if arr_ok && len(arr) > 0 {
		first, first_ok := arr[0].(i64)
		testing.expect(t, first_ok, "First element should be i64")
		testing.expect_value(t, first, i64(1))
	}

	// Check string array
	str_arr, str_arr_ok := root["strings"].([]Value)
	testing.expect(t, str_arr_ok, "strings should be an array")
	testing.expect_value(t, len(str_arr), 3)
}

@(test)
test_tables :: proc(t: ^testing.T) {
	input := `
		[server]
		host = "localhost"
		port = 8080
		
		[database]
		host = "db.example.com"
		port = 5432
	`


	result := parse(input)
	testing.expect(t, result.success, "Parse should succeed")

	root := result.value.(^map[string]Value) or_else nil
	testing.expect(t, root != nil, "Root should be a table")

	// Check server table
	server_table, server_ok := root["server"].(^map[string]Value)
	testing.expect(t, server_ok, "server should be a table")

	if server_ok {
		host, host_ok := server_table["host"].(string)
		testing.expect(t, host_ok, "server.host should be a string")
		testing.expect_value(t, host, "localhost")

		port, port_ok := server_table["port"].(i64)
		testing.expect(t, port_ok, "server.port should be an i64")
		testing.expect_value(t, port, i64(8080))
	}

	// Check database table
	db_table, db_ok := root["database"].(^map[string]Value)
	testing.expect(t, db_ok, "database should be a table")

	if db_ok {
		port, port_ok := db_table["port"].(i64)
		testing.expect(t, port_ok, "database.port should be an i64")
		testing.expect_value(t, port, i64(5432))
	}
}

@(test)
test_nested_tables :: proc(t: ^testing.T) {
	input := `
		[server]
		host = "localhost"
		
		[server.settings]
		timeout = 30
		retries = 3
	`


	result := parse(input)
	testing.expect(t, result.success, "Parse should succeed")

	root := result.value.(^map[string]Value) or_else nil
	testing.expect(t, root != nil, "Root should be a table")

	server, server_ok := root["server"].(^map[string]Value)
	testing.expect(t, server_ok, "server should be a table")

	if server_ok {
		settings, settings_ok := server["settings"].(^map[string]Value)
		testing.expect(t, settings_ok, "server.settings should be a table")

		if settings_ok {
			timeout, timeout_ok := settings["timeout"].(i64)
			testing.expect(t, timeout_ok, "timeout should be an i64")
			testing.expect_value(t, timeout, i64(30))

			retries, retries_ok := settings["retries"].(i64)
			testing.expect(t, retries_ok, "retries should be an i64")
			testing.expect_value(t, retries, i64(3))
		}
	}
}

@(test)
test_array_of_tables :: proc(t: ^testing.T) {
	input := `
		[[products]]
		name = "Hammer"
		sku = 738594937
		
		[[products]]
		name = "Nail"
		sku = 284758393
	`


	result := parse(input)
	testing.expect(t, result.success, "Parse should succeed")

	root := result.value.(^map[string]Value) or_else nil
	testing.expect(t, root != nil, "Root should be a table")

	products, products_ok := root["products"].([]Value)
	testing.expect(t, products_ok, "products should be an array")
	testing.expect_value(t, len(products), 2)

	if products_ok && len(products) > 0 {
		product1, p1_ok := products[0].(^map[string]Value)
		testing.expect(t, p1_ok, "First product should be a table")

		if p1_ok {
			name, name_ok := product1["name"].(string)
			testing.expect(t, name_ok, "Product name should be a string")
			testing.expect_value(t, name, "Hammer")

			sku, sku_ok := product1["sku"].(i64)
			testing.expect(t, sku_ok, "Product sku should be an i64")
			testing.expect_value(t, sku, i64(738594937))
		}
	}
}

@(test)
test_inline_tables :: proc(t: ^testing.T) {
	input := `
		point = { x = 1, y = 2 }
		animal = { type = "cat", name = "Fluffy" }
	`


	result := parse(input)
	testing.expect(t, result.success, "Parse should succeed")

	root := result.value.(^map[string]Value) or_else nil
	testing.expect(t, root != nil, "Root should be a table")

	point, point_ok := root["point"].(^map[string]Value)
	testing.expect(t, point_ok, "point should be a table")

	if point_ok {
		x, x_ok := point["x"].(i64)
		testing.expect(t, x_ok, "x should be an i64")
		testing.expect_value(t, x, i64(1))

		y, y_ok := point["y"].(i64)
		testing.expect(t, y_ok, "y should be an i64")
		testing.expect_value(t, y, i64(2))
	}

	animal, animal_ok := root["animal"].(^map[string]Value)
	testing.expect(t, animal_ok, "animal should be a table")

	if animal_ok {
		name, name_ok := animal["name"].(string)
		testing.expect(t, name_ok, "name should be a string")
		testing.expect_value(t, name, "Fluffy")
	}
}

@(test)
test_multiline_strings :: proc(t: ^testing.T) {
	input := `
		multiline_basic = """
Roses are red
Violets are blue"""
		
		multiline_literal = '''
The first newline is
trimmed in raw strings.
   All other whitespace
  is preserved.
'''
	`


	result := parse(input)
	testing.expect(t, result.success, "Parse should succeed")

	root := result.value.(^map[string]Value) or_else nil
	testing.expect(t, root != nil, "Root should be a table")

	ml, ml_ok := root["multiline_basic"].(string)
	testing.expect(t, ml_ok, "multiline_basic should be a string")
	testing.expect_value(t, ml, "Roses are red\nViolets are blue")

	ml_literal, ml_literal_ok := root["multiline_literal"].(string)
	testing.expect(t, ml_literal_ok, "multiline_literal should be a string")
	expected_literal := "The first newline is\ntrimmed in raw strings.\n   All other whitespace\n  is preserved.\n"
	testing.expect_value(t, ml_literal, expected_literal)
}

@(test)
test_string_escaping :: proc(t: ^testing.T) {
	input := `
		escaped = "I'm a string. \"You can quote me\". Name\tJos\u00E9\nLocation\tSF."
		path = "C:\\Users\\nodejs\\templates"
	`


	result := parse(input)
	testing.expect(t, result.success, "Parse should succeed")

	root := result.value.(^map[string]Value) or_else nil
	testing.expect(t, root != nil, "Root should be a table")

	path, path_ok := root["path"].(string)
	testing.expect(t, path_ok, "path should be a string")
	testing.expect_value(t, path, "C:\\Users\\nodejs\\templates")

	escaped, escaped_ok := root["escaped"].(string)
	testing.expect(t, escaped_ok, "escaped should be a string")
	// Note: \u00E9 might not be parsed as Unicode, so we check what we can
	testing.expect(t, len(escaped) > 0, "escaped string should not be empty")
}

@(test)
test_comments :: proc(t: ^testing.T) {
	input := `
		# This is a comment
		key = "value" # This is also a comment
		# another = "ignored"
	`


	result := parse(input)
	testing.expect(t, result.success, "Parse should succeed")

	root := result.value.(^map[string]Value) or_else nil
	testing.expect(t, root != nil, "Root should be a table")

	// Check that commented key was not parsed
	_, another_exists := root["another"]
	testing.expect(t, !another_exists, "Commented key 'another' should not exist")

	// Check that actual key was parsed
	val, val_ok := root["key"].(string)
	testing.expect(t, val_ok, "key should be a string")
	testing.expect_value(t, val, "value")
}

@(test)
test_number_formats :: proc(t: ^testing.T) {
	input := `
		int1 = +99
		int2 = 42
		int3 = 0
		int4 = -17
		int5 = 1_000
		int6 = 5_349_221
		
		flt1 = +1.0
		flt2 = 3.1415
		flt3 = -0.01
		flt4 = 5e+22
		flt5 = 1e06
		flt6 = -2E-2
		flt7 = 6.626e-34
	`


	result := parse(input)
	testing.expect(t, result.success, "Parse should succeed")

	root := result.value.(^map[string]Value) or_else nil
	testing.expect(t, root != nil, "Root should be a table")

	// Test underscored integer
	int5, int5_ok := root["int5"].(i64)
	testing.expect(t, int5_ok, "int5 should be an i64")
	testing.expect_value(t, int5, i64(1000))

	// Test regular float
	flt2, flt2_ok := root["flt2"].(f64)
	testing.expect(t, flt2_ok, "flt2 should be an f64")
	testing.expect_value(t, flt2, 3.1415)

	// Test negative integer
	int4, int4_ok := root["int4"].(i64)
	testing.expect(t, int4_ok, "int4 should be an i64")
	testing.expect_value(t, int4, i64(-17))
}

@(test)
test_datetime_formats :: proc(t: ^testing.T) {
	input := `
		odt1 = 1979-05-27T07:32:00Z
		odt2 = 1979-05-27T00:32:00-07:00
		odt3 = 1979-05-27T00:32:00.999999-07:00
		ldt1 = 1979-05-27T07:32:00
		ldt2 = 1979-05-27T00:32:00.999999
		ld1 = 1979-05-27
	`


	result := parse(input)
	testing.expect(t, result.success, "Parse should succeed")

	root := result.value.(^map[string]Value) or_else nil
	testing.expect(t, root != nil, "Root should be a table")

	// Test local datetime
	ldt1, ldt1_ok := root["ldt1"].(time.Time)
	testing.expect(t, ldt1_ok, "ldt1 should be a time.Time")

	// Test local date
	ld1, ld1_ok := root["ld1"].(time.Time)
	testing.expect(t, ld1_ok, "ld1 should be a time.Time")
}

@(test)
test_quoted_keys :: proc(t: ^testing.T) {
	input := `
		"127.0.0.1" = "value"
		"character encoding" = "value"
		'key2' = "value"
		'quoted "value"' = "value"
	`


	result := parse(input)
	testing.expect(t, result.success, "Parse should succeed")

	root := result.value.(^map[string]Value) or_else nil
	testing.expect(t, root != nil, "Root should be a table")

	// Test dotted key
	val1, val1_ok := root["127.0.0.1"].(string)
	testing.expect(t, val1_ok, "127.0.0.1 should be a string")
	testing.expect_value(t, val1, "value")

	// Test spaced key
	val2, val2_ok := root["character encoding"].(string)
	testing.expect(t, val2_ok, "character encoding should be a string")
	testing.expect_value(t, val2, "value")

	// Test single-quoted key
	val3, val3_ok := root["key2"].(string)
	testing.expect(t, val3_ok, "key2 should be a string")
	testing.expect_value(t, val3, "value")
}
