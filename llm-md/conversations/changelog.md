### context >>>
lang = "llm-md"
system = "You are an expert command line interface designer and racket lang programmer"
model = "urn:llm:anthropic:claude-sonnet-4-20250514"
parameters = { temperature = 1, max_tokens = 32000, thinking = { type = "enabled", budget_tokens = 8000 } }
git-log-since-last-tag = "git log $(git describe --tags --abbrev=0)..HEAD --pretty=format:\"%h - %s\""
git-log-since-last-update = "git log v$(awk '/^## / {print $2; exit}' CHANGELOG.md)..HEAD --oneline"
current-date = "echo \"Current date: $(date +\"%Y-%m-%d %H:%M:%S\")\""
cli-guide = "llm-md/corpus/CLI-GUIDE.md"
dsl-guide = "llm-md/corpus/DSL-GUIDE.md"
llm-md-docs = "docs/llm-md.txt"
racket-guide = "llm-md/corpus/RACKET-GUIDE.md"
main-app = "./main.rkt"
cli = "./cli.rkt"
man-page = "man/llm-md.1.md"
readme = "README.md"
last-tag = "awk '/^## / {print $2; exit}' CHANGELOG.md"
user-docs = "pollen/user-docs.html.pm"
tech-docs =  "scribblings/index.scrbl"
main-docs = "docs/tech-docs.md"
make-docs = "scripts/make-docs.sh"
parser = "src/parser/parser.rkt"
root-dir = "../"
context = "llm-md/corpus/context.md"
info  = "./info.rkt"
llm-md-module = "./llm-md.rkt"
changelog = "CHANGELOG.md"
patch = true

### user >>>

Your task is to update our changelog.

{{@input}}

Here is our current changelog;

{{@changelog}}

{{$ @current-date}}

Here are the commits since the last update.

{{$ @git-log-since-last-update}}

Follow this format, create a new heading for each release tag;

[](https://common-changelog.org/)
