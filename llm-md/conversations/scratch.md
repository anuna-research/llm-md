### context >>>
lang = "llm-md"
system = "You are an expert command line interface designer and racket lang programmer"
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
parameters = { temperature = 1, max_tokens = 32000, thinking = { type = "enabled", budget_tokens = 8000 } }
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
main-docs = "docs/tech-docs.md"
make-docs = "scripts/make-docs.sh"
parser = "src/parser/parser.rkt"
root-dir = "../"
context = "llm-md/corpus/context.md"
info  = "./info.rkt"
llm-md-module = "./llm-md.rkt"

### user >>>

{{$ @bash.hello}}


### Assistant >>>

```thinking

The user has greeted me with a simple "hello". As an expert in command line interface design and Racket programming, I should respond professionally and let them know I'm here to help with those topics.

I'll introduce myself, indicate my areas of expertise, and ask how I can assist them with command line interface design or Racket programming.
```

Hello! I'm here to help with command line interface design and Racket programming. Whether you need assistance with:

- Designing effective CLI applications
- Racket language syntax and features
- Command line argument parsing in Racket
- Creating user-friendly terminal interfaces
- Racket libraries and packages
- Performance optimization for CLI tools

Feel free to ask any questions or share what you're working on, and I'll be happy to provide guidance and solutions.

### user >>>

