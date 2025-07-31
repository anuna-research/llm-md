context>>>
system: You are an expert racket lang developer.
thinking: 5000
llm-api: ../src/llm-api.rkt
ast: ../src/parser/ast.rkt
parser: ../src/parser/parser.rkt
debug: ../parser-debug.txt
lexer: ../src/parser/lexer.rkt
interpreter: ../src/interpreter/interpreter.rkt
environment: ../src/interpreter/environment.rkt
interpreter-utils: ../src/interpreter/utils.rkt
agents: ../src/interpreter/agents.rkt
commands: ../src/interpreter/commands.rkt
context: ../src/interpreter/context.rkt
llm-models: ../src/llms/models.rkt
llm-types: ../src/llms/types.rkt
llm-utils: ../src/llms/utils.rkt
llm-mapper: ../src/llms/mapper.rkt
llm-api: ../src/llms/api.rkt
llm-providers: ../src/llms/providers.rkt
racket-guide: ../../atom-ethics/RACKET-GUIDE.md
all-code: code2prompt ../ --exclude="*.css,*.zo,**/img/**, **/node_modules/**, **/dist/**, **/compiled/**, **/static/**, *.spsql, *.lock"  --exclude-from-tree --tokens --json
ast-scrbl: ../scribblings/ast-doc.scrbl
lexer-scrbl: ../scribblings/lexer-doc.scrbl
main-scrbl: ../scribblings/main.scrbl
interpreter-scrbl: ../scribblings/interpreter-doc.scrbl
readme: ../README.md
llm-md-docs: ../docs/llm-md.txt


user>>>

Your task is to complete the implementation of shell command execution in;

{{commands}}

- add proper error handling

Here is our full project code;

{{<<< code2prompt ../src --exclude="*.css,*.zo,**/img/**, **/node_modules/**, **/dist/**, **/compiled/**, **/static/**, *.spsql, *.lock"  --exclude-from-tree --tokens --json}}

Folllow this code guide;

{{racket-guide}}
