### context >>>
lang = "llm-md"
system = "You are an expert racket lang developer."
model = "urn:llm:anthropic:claude-3-5-haiku-20241022"
parameters = { temperature = 0.8, max_tokens = 8192 }
cli-guide = "llm-md/corpus/CLI-GUIDE.md"
dsl-guide = "llm-md/corpus/DSL-GUIDE.md"
llm-md-docs = "docs/llm-md.txt"
racket-guide = "llm-md/corpus/RACKET-GUIDE.md"
main-app = "./main.rkt"
cli = "./cli.rkt"
man-page = "man/llm-md.1.md"
readme = "README.md"
user-docs = "pollen/user-docs.html.pm"
tech-docs =  "scribblings/index.scrbl"
main-docs = "docs/llm-md.md"
parser = "src/parser/parser.rkt"
ast = "src/parser/ast.rkt"
parser-tools-docs = "llm-md/corpus/parser-tools.md"
lexer = "src/parser/lexer.rkt"
release-script = "src/scripts/release.sh"
wizard = "src/llms/wizard.rkt"
commands = "src/interpreter/commands.rkt"
root-dir = "../"
context = "llm-md/corpus/context.md"
context-command = "src/interpreter/context.rkt"
local-agent = "spec/local-agent.md"
haiku-agent = "spec/haiku-agent.md"

### user >>> @haiku-agent

Create a funny joke about dogs.


### error >>>

Error: hash-ref: no value found for key
  key: 'provider

### user >>>

