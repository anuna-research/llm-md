### context >>>
some-file = "llm-md/corpus/test.txt"
local-agent = "spec/local-agent.md"

[src]

readme = "src/README.md"
logger = "src/logging.rkt"

[src.parser]
lexer = "src/parser/lexer.rkt"
parser = "src/parser/parser.rkt"
ast = "src/parser/ast.rkt"

[src.interpreter]
patch = "src/interpreter/patch.rkt"
environment = "src/interpreter/environment.rkt"
content = "src/interpreter/content.rkt"
types = "src/interpreter/types.rkt"
evaluation = "src/interpreter/evaluation.rkt"
context = "src/interpreter/context.rkt"
utils = "src/interpreter/utils.rkt"
commands = "src/interpreter/commands.rkt"
interpreter = "src/interpreter/interpreter.rkt"
agents = "src/interpreter/agents.rkt"


[src.llms]
wizard = "src/llms/wizard.rkt"
models = "src/llms/models.rkt"
types = "src/llms/types.rkt"
enhanced-providers = "src/llms/enhanced-providers.rkt"
utils = "src/llms/utils.rkt"
providers = "src/llms/providers.rkt"
api = "src/llms/api.rkt"
custom-providers = "src/llms/custom-providers.rkt"

[bash]

hello = "echo 'hello'"

[scripts]

install = "scripts/install.sh"
pre-commit = "scripts/pre-commit.sh"
make-docs = "scripts/make-docs.sh"
release = "scripts/release.sh"


