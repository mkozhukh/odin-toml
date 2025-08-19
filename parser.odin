package toml

import "core:strings"
import "core:strconv"
import "core:unicode/utf8"
import "core:time"
import "core:fmt"
import "core:mem"
import vmem "core:mem/virtual"

Null :: struct {}

Value :: union {
        Null,
        string,
        i64,
        f64,
        bool,
        time.Time,
        []Value,
        ^map[string]Value,
}

Line_Type :: enum {
    Empty,
    Comment,
    Table_Header,
    Array_Table_Header,
    Key_Value,
    Array_Element,
    Invalid,
}

Parser_State :: struct {
    input:          string,
    pos:            int,
    line:           int,
    current_table:  ^map[string]Value,
    root:           ^map[string]Value,
    errors:         [dynamic]string,
}

Parser_Result :: struct {
    success: bool,
    value:   Value,
    errors:  []string,
    allocator: mem.Allocator,
}

parse :: proc(input: string) -> Parser_Result {
	arena: vmem.Arena
	arena_err := vmem.arena_init_growing(&arena)
	ensure(arena_err == nil)

    old_allocator := context.allocator
    context.allocator = vmem.arena_allocator(&arena)
    defer context.allocator = old_allocator

    state := Parser_State{
        input = input,
        pos = 0,
        line = 1,
        root = new(map[string]Value),
    }
    state.current_table = state.root
    
    for state.pos < len(state.input) {
        skip_whitespace(&state)
        
        if state.pos >= len(state.input) {
            break
        }
        
        line_type := detect_line_type(&state)
        
        #partial switch line_type {
        case .Empty:
            skip_to_next_line(&state)
            
        case .Comment:
            skip_to_next_line(&state)
            
        case .Table_Header:
            parse_table_header(&state)
            
        case .Array_Table_Header:
            parse_array_table_header(&state)
            
        case .Key_Value:
            parse_key_value(&state)
            
        // case .Invalid:
        //     append(&state.errors, fmt.tprintf("Invalid line at line %d", state.line))
        //     skip_to_next_line(&state)
        }
    }
    
    return Parser_Result{
        success = len(state.errors) == 0,
        value = state.root,
        errors = state.errors[:],
        allocator = context.allocator,
    }
}

detect_line_type :: proc(state: ^Parser_State) -> Line_Type {
    if state.pos >= len(state.input) {
        return .Empty
    }
    
    ch := state.input[state.pos]
    
    if ch == '\n' || ch == '\r' {
        return .Empty
    }
    
    if ch == '#' {
        return .Comment
    }
    
    if ch == '[' {
        next_pos := state.pos + 1
        if next_pos < len(state.input) && state.input[next_pos] == '[' {
            return .Array_Table_Header
        }
        return .Table_Header
    }
    
    return .Key_Value
}

skip_whitespace :: proc(state: ^Parser_State) {
    for state.pos < len(state.input) {
        ch := state.input[state.pos]
        if ch != ' ' && ch != '\t' {
            break
        }
        state.pos += 1
    }
}

skip_to_next_line :: proc(state: ^Parser_State) {
    for state.pos < len(state.input) {
        ch := state.input[state.pos]
        state.pos += 1
        if ch == '\n' {
            state.line += 1
            break
        } else if ch == '\r' {
            if state.pos < len(state.input) && state.input[state.pos] == '\n' {
                state.pos += 1
            }
            state.line += 1
            break
        } else {
        }
    }
}

parse_table_header :: proc(state: ^Parser_State) {
    state.pos += 1
    
    skip_whitespace(state)
    
    path := parse_table_path(state)
    if len(path) == 0 {
        append(&state.errors, fmt.tprintf("Invalid table header at line %d", state.line))
        skip_to_next_line(state)
        return
    }
    
    skip_whitespace(state)
    
    if state.pos >= len(state.input) || state.input[state.pos] != ']' {
        append(&state.errors, fmt.tprintf("Expected ']' at line %d", state.line))
        skip_to_next_line(state)
        return
    }
    
    state.pos += 1
    
    current := state.root
    for idx := 0; idx < len(path); idx += 1 {
        key := path[idx]

        value, ok := current[key]
        if !ok {
            value = new(map[string]Value)
            current[key] = value
        }

        table, is_table := value.(^map[string]Value)
        if !is_table {
            append(&state.errors, fmt.tprintf("Path element '%s' is not a table", key))
            return
        }

        current = table
        if idx == len(path) - 1 {
            state.current_table = table
        }     
    }
    
    skip_to_next_line(state)
}

parse_array_table_header :: proc(state: ^Parser_State) {
    state.pos += 2
    
    skip_whitespace(state)
    
    path := parse_table_path(state)
    if len(path) == 0 {
        append(&state.errors, fmt.tprintf("Invalid array table header at line %d", state.line))
        skip_to_next_line(state)
        return
    }
    
    skip_whitespace(state)
    
    if state.pos + 1 >= len(state.input) || 
       state.input[state.pos] != ']' || 
       state.input[state.pos + 1] != ']' {
        append(&state.errors, fmt.tprintf("Expected ']]' at line %d", state.line))
        skip_to_next_line(state)
        return
    }
    
    state.pos += 2
    
    current := state.root
    for key in path[:len(path)-1] {
        _, exists := current[key]
        if !exists {
            current[key] = new(map[string]Value)
        }
        
        value, ok := current[key]
        if ok {
            table, is_table := value.(^map[string]Value)
            if is_table {
                current = table
            } else {
                append(&state.errors, fmt.tprintf("Path element '%s' is not a table", key))
                return
            }
        }
    }
    
    last_key := path[len(path)-1]
    
    _, exists := current[last_key]
    if !exists {
        array := make([dynamic]Value)
        current[last_key] = array[:]
    }
    
    if array_val, ok := current[last_key]; ok {
        if array, is_array := array_val.([]Value); is_array {
            new_table := new(map[string]Value)
            new_array := make([dynamic]Value)
            for v in array {
                append(&new_array, v)
            }
            append(&new_array, new_table)
            current[last_key] = new_array[:]
            state.current_table = new_table
        } else {
            append(&state.errors, fmt.tprintf("'%s' is not an array", last_key))
        }
    }
    
    skip_to_next_line(state)
}

parse_table_path :: proc(state: ^Parser_State) -> []string {
    path := make([dynamic]string)
    
    for state.pos < len(state.input) {
        skip_whitespace(state)
        
        if state.input[state.pos] == ']' {
            break
        }
        
        key := parse_key(state)
        if len(key) == 0 {
            break
        }
        
        append(&path, key)
        
        skip_whitespace(state)
        
        if state.pos < len(state.input) && state.input[state.pos] == '.' {
            state.pos += 1
        } else {
            break
        }
    }
    
    return path[:]
}

parse_key_value :: proc(state: ^Parser_State) {
    key := parse_key(state)
    if len(key) == 0 {
        append(&state.errors, fmt.tprintf("Invalid key at line %d", state.line))
        skip_to_next_line(state)
        return
    }
    
    skip_whitespace(state)
    
    if state.pos >= len(state.input) || state.input[state.pos] != '=' {
        append(&state.errors, fmt.tprintf("Expected '=' after key at line %d", state.line))
        skip_to_next_line(state)
        return
    }
    
    state.pos += 1
    
    skip_whitespace(state)
    
    value := parse_value(state)
    
    if state.current_table != nil {
        state.current_table[key] = value
    }
    
    skip_to_next_line(state)
}

parse_key :: proc(state: ^Parser_State) -> string {
    start := state.pos
    
    if state.pos < len(state.input) && state.input[state.pos] == '"' {
        return parse_quoted_key(state)
    }
    
    if state.pos < len(state.input) && state.input[state.pos] == '\'' {
        return parse_literal_key(state)
    }
    
    for state.pos < len(state.input) {
        ch := state.input[state.pos]
        if ch == '=' || ch == '.' || ch == '[' || ch == ']' || 
           ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' {
            break
        }
        state.pos += 1
    }
    
    return state.input[start:state.pos]
}

parse_quoted_key :: proc(state: ^Parser_State) -> string {
    return parse_string(state)
}

parse_literal_key :: proc(state: ^Parser_State) -> string {
    return parse_literal_string(state)
}

parse_value :: proc(state: ^Parser_State) -> Value {
    skip_whitespace(state)
    
    if state.pos >= len(state.input) {
        return Null{}
    }
    
    ch := state.input[state.pos]
    
    if ch == '"' {
        if state.pos + 2 < len(state.input) && 
           state.input[state.pos:state.pos+3] == "\"\"\"" {
            return parse_multiline_string(state)
        }
        return parse_string(state)
    }
    
    if ch == '\'' {
        if state.pos + 2 < len(state.input) && 
           state.input[state.pos:state.pos+3] == "'''" {
            return parse_multiline_literal_string(state)
        }
        return parse_literal_string(state)
    }
    
    if ch == '[' {
        return parse_array(state)
    }
    
    if ch == '{' {
        return parse_inline_table(state)
    }
    
    if ch == 't' || ch == 'f' {
        return parse_boolean(state)
    }
    
    if ch == '-' || ch == '+' || (ch >= '0' && ch <= '9') {
        return parse_number_or_datetime(state)
    }
    
    append(&state.errors, fmt.tprintf("Invalid value at line %d", state.line))
    return Null{}
}

parse_string :: proc(state: ^Parser_State) -> string {
    state.pos += 1
    
    builder := strings.builder_make()
    defer strings.builder_destroy(&builder)
    
    for state.pos < len(state.input) {
        ch := state.input[state.pos]
        
        if ch == '"' {
            state.pos += 1
            return strings.clone(strings.to_string(builder))
        }
        
        if ch == '\\' {
            state.pos += 1
            if state.pos < len(state.input) {
                escaped := state.input[state.pos]
                switch escaped {
                case 'n': strings.write_byte(&builder, '\n')
                case 't': strings.write_byte(&builder, '\t')
                case 'r': strings.write_byte(&builder, '\r')
                case '\\': strings.write_byte(&builder, '\\')
                case '"': strings.write_byte(&builder, '"')
                case: strings.write_byte(&builder, escaped)
                }
                state.pos += 1
            }
        } else {
            strings.write_byte(&builder, ch)
            state.pos += 1
        }
    }
    
    append(&state.errors, fmt.tprintf("Unterminated string at line %d", state.line))
    return strings.clone(strings.to_string(builder))
}

parse_literal_string :: proc(state: ^Parser_State) -> string {
    state.pos += 1
    
    start := state.pos
    
    for state.pos < len(state.input) {
        if state.input[state.pos] == '\'' {
            result := state.input[start:state.pos]
            state.pos += 1
            return result
        }
        state.pos += 1
    }
    
    append(&state.errors, fmt.tprintf("Unterminated literal string at line %d", state.line))
    return state.input[start:]
}

parse_multiline_string :: proc(state: ^Parser_State) -> string {
    state.pos += 3
    
    if state.pos < len(state.input) && state.input[state.pos] == '\n' {
        state.pos += 1
        state.line += 1
    }
    
    builder := strings.builder_make()
    defer strings.builder_destroy(&builder)
    
    for state.pos < len(state.input) {
        if state.pos + 2 < len(state.input) && 
           state.input[state.pos:state.pos+3] == "\"\"\"" {
            state.pos += 3
            return strings.clone(strings.to_string(builder))
        }
        
        ch := state.input[state.pos]
        if ch == '\\' {
            state.pos += 1
            if state.pos < len(state.input) {
                escaped := state.input[state.pos]
                switch escaped {
                case 'n': strings.write_byte(&builder, '\n')
                case 't': strings.write_byte(&builder, '\t')
                case 'r': strings.write_byte(&builder, '\r')
                case '\\': strings.write_byte(&builder, '\\')
                case '"': strings.write_byte(&builder, '"')
                case: strings.write_byte(&builder, escaped)
                }
                state.pos += 1
            }
        } else {
            strings.write_byte(&builder, ch)
            state.pos += 1
            if ch == '\n' {
                state.line += 1
            } else {
            }
        }
    }
    
    append(&state.errors, fmt.tprintf("Unterminated multiline string at line %d", state.line))
    return strings.clone(strings.to_string(builder))
}

parse_multiline_literal_string :: proc(state: ^Parser_State) -> string {
    state.pos += 3
    
    if state.pos < len(state.input) && state.input[state.pos] == '\n' {
        state.pos += 1
        state.line += 1
    }
    
    start := state.pos
    
    for state.pos < len(state.input) {
        if state.pos + 2 < len(state.input) && 
           state.input[state.pos:state.pos+3] == "'''" {
            result := state.input[start:state.pos]
            state.pos += 3
            return result
        }
        
        if state.input[state.pos] == '\n' {
            state.line += 1
        } else {
        }
        state.pos += 1
    }
    
    append(&state.errors, fmt.tprintf("Unterminated multiline literal string at line %d", state.line))
    return state.input[start:]
}

parse_boolean :: proc(state: ^Parser_State) -> Value {
    if state.pos + 3 < len(state.input) && state.input[state.pos:state.pos+4] == "true" {
        state.pos += 4
        return true
    }
    
    if state.pos + 4 < len(state.input) && state.input[state.pos:state.pos+5] == "false" {
        state.pos += 5
        return false
    }
    
    append(&state.errors, fmt.tprintf("Invalid boolean at line %d", state.line))
    return Null{}
}

parse_number_or_datetime :: proc(state: ^Parser_State) -> Value {
    start := state.pos
    
    has_colon := false
    has_dot := false
    has_e := false
    has_t := false
    dash_count := 0
    
    for state.pos < len(state.input) {
        ch := state.input[state.pos]
        
        if ch >= '0' && ch <= '9' {
            state.pos += 1
        } else if ch == '-' {
            dash_count += 1
            state.pos += 1
        } else if ch == '+' || ch == '_' || ch == 'Z'  {
            state.pos += 1
        } else if ch == ':' {
            has_colon = true
            state.pos += 1
        } else if ch == '.' {
            has_dot = true
            state.pos += 1
        } else if ch == 'e' || ch == 'E' {
            has_e = true
            state.pos += 1
        } else if ch == 'T' {
            has_t = true
            state.pos += 1
        } else {
            break
        }
    }
    
    value_str := state.input[start:state.pos]
    
    // Check if it's a datetime (YYYY-MM-DD or with time component)
    if dash_count >= 2 || has_colon || has_t {
        return parse_datetime_string(value_str)
    }
    
    if has_dot || has_e {
        clean_str, _ := strings.replace_all(value_str, "_", "")
        if f, ok := strconv.parse_f64(clean_str); ok {
            return f
        }
    }
    
    clean_str, _ := strings.replace_all(value_str, "_", "")
    if i, ok := strconv.parse_i64(clean_str); ok {
        return i
    }
    
    append(&state.errors, fmt.tprintf("Invalid number at line %d", state.line))
    return Null{}
}

parse_datetime_string :: proc(datetime_str: string) -> Value {
    // Parse TOML datetime formats
    // Supported formats:
    // - 2025-05-27T07:32:00-08:00 (offset datetime)
    // - 2025-05-27T07:32:00Z (UTC datetime)
    // - 2025-05-27T07:32:00 (local datetime)
    // - 2025-05-27 (local date)
    
    year, month, day: int
    hour, minute, second: int
    
    // Try to parse the date part (YYYY-MM-DD)
    if len(datetime_str) >= 10 {
        year_str := datetime_str[0:4]
        month_str := datetime_str[5:7]
        day_str := datetime_str[8:10]
        
        if y, ok := strconv.parse_int(year_str); ok {
            year = y
        }
        if m, ok := strconv.parse_int(month_str); ok {
            month = m
        }
        if d, ok := strconv.parse_int(day_str); ok {
            day = d
        }
    }
    
    // Check if there's a time component
    if len(datetime_str) > 11 && (datetime_str[10] == 'T' || datetime_str[10] == ' ') {
        // Parse time part (HH:MM:SS)
        if len(datetime_str) >= 19 {
            hour_str := datetime_str[11:13]
            minute_str := datetime_str[14:16]
            second_str := datetime_str[17:19]
            
            if h, ok := strconv.parse_int(hour_str); ok {
                hour = h
            }
            if m, ok := strconv.parse_int(minute_str); ok {
                minute = m
            }
            if s, ok := strconv.parse_int(second_str); ok {
                second = s
            }
        }
    }
    
    // Create time.Time from parsed components
    t, _ := time.datetime_to_time(year, month, day, hour, minute, second, 0)
    return t
}

parse_array :: proc(state: ^Parser_State) -> Value {
    state.pos += 1
    
    array := make([dynamic]Value)
    
    for state.pos < len(state.input) {
        skip_whitespace(state)
        
        if state.pos < len(state.input) && state.input[state.pos] == ']' {
            state.pos += 1
            return array[:]
        }
        
        if state.pos < len(state.input) && state.input[state.pos] == '\n' {
            state.pos += 1
            state.line += 1
            continue
        }
        
        if state.pos < len(state.input) && state.input[state.pos] == '#' {
            skip_to_next_line(state)
            continue
        }
        
        value := parse_value(state)
        append(&array, value)
        
        skip_whitespace(state)
        
        if state.pos < len(state.input) && state.input[state.pos] == ',' {
            state.pos += 1
        }
        
        skip_whitespace(state)
    }
    
    append(&state.errors, fmt.tprintf("Unterminated array at line %d", state.line))
    return array[:]
}

parse_inline_table :: proc(state: ^Parser_State) -> Value {
    state.pos += 1
    
    table := new(map[string]Value)
    
    for state.pos < len(state.input) {
        skip_whitespace(state)
        
        if state.pos < len(state.input) && state.input[state.pos] == '}' {
            state.pos += 1
            return table
        }
        
        key := parse_key(state)
        if len(key) == 0 {
            append(&state.errors, fmt.tprintf("Invalid key in inline table at line %d", state.line))
            break
        }
        
        skip_whitespace(state)
        
        if state.pos >= len(state.input) || state.input[state.pos] != '=' {
            append(&state.errors, fmt.tprintf("Expected '=' in inline table at line %d", state.line))
            break
        }
        
        state.pos += 1
        
        skip_whitespace(state)
        
        value := parse_value(state)
        table[key] = value
        
        skip_whitespace(state)
        
        if state.pos < len(state.input) && state.input[state.pos] == ',' {
            state.pos += 1
        }
        
        skip_whitespace(state)
    }
    
    append(&state.errors, fmt.tprintf("Unterminated inline table at line %d", state.line))
    return table
}