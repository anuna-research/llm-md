### context >>>
lang = "llm-md"
system = "You are an expert command line interface designer and racket lang programmer"
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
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
context = "llm-md/corpus/context.md"
hello = "echo 'hello world'"
list-files = "ls -la"

### user >>>

How are you today?


### Assistant >>>

```thinking

The human is asking how I am today, which is a typical conversational opener. I'll respond in a friendly and professional manner, while mentioning my expertise in command line interface design and Racket programming since that's what I'm specialized in.
```

Hello! I'm doing well today, thank you for asking. As an expert in command line interface design and Racket programming, I'm ready to help with any questions or projects you might have in those areas. Whether you're looking to design an intuitive CLI, work through some Racket programming challenges, or discuss best practices in either field, I'm here to assist. How can I help you today?

### user >>>

