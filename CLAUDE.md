TOML parser/serializer

### ENV

- project uses Odin language

### Tools

- run tests `odin test . -define:ODIN_TEST_TRACK_MEMORY=false -define:ODIN_TEST_SHORT_LOGS=true`
- build the project `odin build .`
- code formatting `odinfmt -w .`
- whitespace correction `find . -name "*.odin" -exec sh -c 'unexpand -t 4 "$1" > "$1.tmp" && mv "$1.tmp" "$1"' _ {} \;`

### Workflow

- when task is done 
  - run tests
  - run code formatting and whitespace correction

### Rules

- if test fails, check the code and try to fix the error instead of silencing the tests