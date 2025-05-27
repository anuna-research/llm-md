### context >>>
lang = "llm-md"
system = "You are an expert racket lang developer."
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
parameters = { temperature = 1, max_tokens = 64000, thinking = { type = "enabled", budget_tokens = 12000 } }
cli-guide = "llm-md/corpus/CLI-GUIDE.md"
dsl-guide = "llm-md/corpus/DSL-GUIDE.md"
llm-md-docs = "docs/llm-md.txt"
racket-guide = "llm-md/corpus/RACKET-GUIDE.md"
main-app = "./main.rkt"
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
patch = "src/interpreter/patch.rkt"
root-dir = "../"

### user >>>

Consider our cli tool, llm-md

{{@llm-md-docs}}

We have our new feature;

llm-md apply <file>
llm-md revert <file>

llm-md revert <file> -- <file-to-revert>

The apply subcommnad takes each code output from the last assistant response, then creates a patch file, and applies that patch.

The issue with this implementation is that the non-deterministic output of the llms make it tricky to match the diffs between the suggested code output and the files.

See our current implementation;

{{@patch}}

YOUR TASK is to develop an alternative approach to our current implementation. Consider that these files are contained in the context of the llm-md-file.

see git apply docs;

[](https://git-scm.com/docs/git-apply)

[](https://github.com/google/diff-match-patch)

Here is our main.rkt;

{{@main-app}}

our src code;

{{$ code2prompt src --json}}

Follow our code style;

{{@racket-guide}}
