### context >>>
test-file = "llm-md/corpus/test.txt"
hugo = "llm-md/corpus/hugo.md"
log-1 = "agent-chain-1.log"
changelog-agent = "llm-md/conversations/changelog.md"
agent-loop-log-1 = "llm-md/corpus/agent-loop-log-1.md"
haiku-agent-correct = "llm-md/corpus/haiku-agent-correct.md"
openai-updates = "llm-md/corpus/openai-updates.md"
openai-updates-2 = "llm-md/corpus/openai-updates-2.md"
dockerfile = "Dockerfile"

[fix]
provider-fix-1 = "llm-md/corpus/provider-fix-1.md"
fix3 = "llm-md/corpus/agent-chain-fix.md"
fix4 = "llm-md/corpus/fix4.md"
fix5 = "agent-loop-fix.md"
fix-7 = "llm-md/corpus/agent-loop-fix-1.md"
agent-loop-fix-2 = "llm-md/corpus/agent-loop-fix-2.md"
agent-loop-fix-3 = "llm-md/corpus/agent-loop-fix-3.md"
dep-fix-1 = "llm-md/corpus/dep-fix-1.md"

[src]

readme = "src/README.md"
logger = "src/logging.rkt"
cli = "src/cli.rkt"

[src.parser]

lexer = "src/parser/lexer.rkt"
parser = "src/parser/parser.rkt"
ast = "src/parser/ast.rkt"

[src.interpreter-agent]

environment = "src/interpreter/environment.rkt"
agent-definitions = "src/interpreter/agent-definitions.rkt"
types = "src/interpreter/types.rkt"
contracts = "src/interpreter/contracts.rkt"
agent-chain = "src/interpreter/agent-chain.rkt"
agent-registry = "src/interpreter/agent-registry.rkt"
utils = "src/interpreter/utils.rkt"
interpreter = "src/interpreter/interpreter.rkt"
agent-loop = "src/interpreter/agent-loop.rkt"

[src.interpreter]

patch = "src/interpreter/patch.rkt"
environment = "src/interpreter/environment.rkt"
fix-diff = "src/interpreter/fix-diff.rkt"
constants = "src/interpreter/constants.rkt"
agent-definitions = "src/interpreter/agent-definitions.rkt"
commands = "src/interpreter/commands.rkt"
types = "src/interpreter/types.rkt"
agent-chain = "src/interpreter/agent-chain.rkt"
agent-loop = "src/interpreter/agent-loop.rkt"
agent-registry = "src/interpreter/agent-registry.rkt"
evaluation = "src/interpreter/evaluation.rkt"
context = "src/interpreter/context.rkt"
contracts = "src/interpreter/contracts.rkt"
utils = "src/interpreter/utils.rkt"
fuzzy-match = "src/interpreter/fuzzy-match.rkt"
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

[spec]

agent-network = "spec/agent-network.md"
cbcl = "spec/cbcl.md"
cbcl2 = "spec/cbcl2.md"
agent-chain-plan = "spec/agent-chain-plan.md"
mcp = "spec/mcp.md"
local-agent = "spec/local-agent.md"
agent-definition = "spec/agent-definition.md"
mcarthy-cbcl = "spec/mcarthy-cbcl.md"

[docs]

racket = "docs/racket.css"
autobib = "docs/autobib.css"
tech-docs-md = "docs/tech-docs.md"
manual-fonts = "docs/manual-fonts.css"
scribble = "docs/scribble.css"
manual-racket = "docs/manual-racket.css"
tech-docs-pdf = "docs/tech-docs.pdf"
manual-racket-js = "docs/manual-racket.js"
tech-docs-txt = "docs/tech-docs.txt"
version = "docs/version.json"
install = "docs/install.sh"
index = "docs/index.html"
tech-docs = "docs/tech-docs.html"
manual-style = "docs/manual-style.css"
scribble-common = "docs/scribble-common.js"
racket-guide = "llm-md/corpus/RACKET-GUIDE.md"
cli-guide = "llm-md/corpus/CLI-GUIDE.md"
dsl-guide = "llm-md/corpus/DSL-GUIDE.md"
openai-openapi = "llm-md/corpus/openai.documented.yml"

[docs.man]

[docs.man.man1]
llm-md.1 = "docs/man/man1/llm-md.1.gz"

[tests]

parser-tests = "tests/parser-tests.rkt"
test-agent-loop = "tests/test-agent-loop.rkt"

[tests.examples]
basic-messages = "tests/examples/basic-messages.md"
shell-commands = "tests/examples/shell-commands.md"
variables = "tests/examples/variables.md"
links-and-images = "tests/examples/links-and-images.md"
basic-interpreter = "tests/examples/basic-interpreter.md"
complex-chains = "tests/examples/complex-chains.md"
control-flow = "tests/examples/control-flow.md"
escaped-text = "tests/examples/escaped-text.md"

[tests.llms]
test-context-parameters = "tests/llms/test-context-parameters.rkt"
test-agent-chain-custom-provider = "tests/llms/test-agent-chain-custom-provider.rkt"
test-provider-integration = "tests/llms/test-provider-integration.rkt"

[tests.agents]
joker = "spec/joker.md"
critic = "spec/critic.md"
haiku-agent = "spec/haiku-agent.md"

[agents]

agent-arch-3 = "llm-md/corpus/agent-arch-3.md"
agent-arch-2 = "llm-md/corpus/agent-arch-2.md"
mcts-agent-3 = "llm-md/corpus/mcts-agent-3.md"
agent-arch-4 = "llm-md/corpus/agent-arch-4.md"
agent-arch-5 = "llm-md/corpus/agent-arch-5.md"
agent-loop-semantics = "llm-md/corpus/agent-loop-semantics.md"
agent-loop-implementation = "llm-md/corpus/agent-loop-implementation.md"
agent-loop-graph = "llm-md/corpus/agent-loop-graph.md"
agent-contracts = "llm-md/corpus/agent-contracts.md"
writer-agent = "agents/writer-agent.md"

[scribblings]

llms-enhanced-providers-doc = "scribblings/llms-enhanced-providers-doc.scrbl"
interpreter-utils-doc = "scribblings/interpreter-utils-doc.scrbl"
commands-doc = "scribblings/commands-doc.scrbl"
llms-custom-providers-doc = "scribblings/llms-custom-providers-doc.scrbl"
llms-models-doc = "scribblings/llms-models-doc.scrbl"
llms-wizard-doc = "scribblings/llms-wizard-doc.scrbl"
lexer-doc = "scribblings/lexer-doc.scrbl"
parser-module = "scribblings/parser-module.scrbl"
llms-module = "scribblings/llms-module.scrbl"
parser-doc = "scribblings/parser-doc.scrbl"
ast-doc = "scribblings/ast-doc.scrbl"
llms-providers-doc = "scribblings/llms-providers-doc.scrbl"
context-doc = "scribblings/context-doc.scrbl"
llms-types-doc = "scribblings/llms-types-doc.scrbl"
agents-doc = "scribblings/agents-doc.scrbl"
llms-api-doc = "scribblings/llms-api-doc.scrbl"
interpreter-evaluation-doc = "scribblings/interpreter-evaluation-doc.scrbl"
interpreter-doc = "scribblings/interpreter-doc.scrbl"
interpreter-module = "scribblings/interpreter-module.scrbl"
index = "scribblings/index.scrbl"
environment-doc = "scribblings/environment-doc.scrbl"
llm-md-bnf = "scribblings/llm-md-bnf.scrbl"
interpreter-types-doc = "scribblings/interpreter-types-doc.scrbl"
llms-utils-doc = "scribblings/llms-utils-doc.scrbl"

[tools]

patch = "src/tools/patch.rkt"
pipe-engine = "src/tools/pipe-engine.rkt"
introspection = "src/tools/introspection.rkt"
file-utils = "src/tools/file-utils.rkt"
variables = "src/tools/variables.rkt"
fix-diff = "src/tools/fix-diff.rkt"
shell-session = "src/tools/shell-session.rkt"
init = "src/tools/init.rkt"
fuzzy-match = "src/tools/fuzzy-match.rkt"
web-fetch = "src/tools/web-fetch.rkt"
sandbox = "src/tools/sandbox.rkt"
builtin = "src/tools/builtin.rkt"
registry = "src/tools/registry.rkt"
