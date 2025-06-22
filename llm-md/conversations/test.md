### context >>>
lang = "llm-md"
system = "You are an expert command line interface designer and racket lang programmer"
model = "urn:llm:anthropic:claude-sonnet-4-20250514"
parameters = { temperature = 1, max_tokens = 64000, thinking = { type = "enabled", budget_tokens = 8000 } }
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
make-docs = "scripts/make-docs.sh"
parser = "src/parser/parser.rkt"
root-dir = "../"
hello = "echo 'hello world'"
list-files = "ls -la"
joker = "llm-md/conversations/test-agent.md"

### user >>>

Tell me a joke about vibe coding

### assistant >>>
Why did the Racket programmer code by moonlight?

Because they heard that's when the functional vibes are at their most pure! 

(λ (mood) (if (equal? mood 'chill) "Let the code flow, man..." "Time to debug with good vibes!"))
### user >>>

