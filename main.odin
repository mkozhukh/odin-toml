package toml

import "core:fmt"
import "core:os"
import "core:time"

main :: proc() {
    if len(os.args) < 2 {
        fmt.println("Usage: toml <file.toml>")
        return
    }
    
    filename := os.args[1]
    
    data, ok := os.read_entire_file(filename)
    if !ok {
        fmt.eprintln("Error reading file:", filename)
        return
    }
    defer delete(data)
    
    input := string(data)
    
    // Measure parsing time
    start_time := time.now()
    result := parse(input)
    parse_duration := time.since(start_time)
    
    // Output parsing time
    fmt.printf("Parsing time: %v\n", parse_duration)
    fmt.printf("File size: %d bytes\n", len(data))
    
    if result.success {
        fmt.println("Parse successful!")
        print_value(result.value, 0)
    } else {
        fmt.eprintln("Parse failed with errors:")
        for error in result.errors {
            fmt.eprintln("  -", error)
        }
    }
}

print_value :: proc(value: Value, indent: int) {
    spaces := ""
    for i in 0..<indent {
        spaces = fmt.tprintf("%s  ", spaces)
    }
    
    #partial switch v in value {
    case string:
        fmt.printf("\"%s\"", v)
    case i64:
        fmt.printf("%d", v)
    case f64:
        fmt.printf("%f", v)
    case bool:
        fmt.printf("%v", v)
    case time.Time:
        buf: [time.MIN_YY_DATE_LEN]u8
        fmt.printf("%s", time.to_string_dd_mm_yy(v, buf[:]))
    case []Value:
        fmt.println("[")
        for item, i in v {
            fmt.printf("%s", spaces)
            fmt.printf("  ")
            print_value(item, indent + 1)
            if i < len(v) - 1 {
                fmt.printf(",")
            }
            fmt.println()
        }
        fmt.printf("%s]", spaces)
    case ^map[string]Value:
        fmt.println("{")
        i := 0
        for key, val in v {
            fmt.printf("%s  %s = ", spaces, key)
            print_value(val, indent + 1)
            fmt.println()
            i += 1
        }
        fmt.printf("%s}", spaces)
    }
}