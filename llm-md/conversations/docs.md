### context >>>
lang = "llm-md"
system = "You are an expert command line interface designer"
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
parameters = { temperature = 1, max_tokens = 64000, thinking = { type = "enabled", budget_tokens = 8000 } }
cli-guide = "llm-md/corpus/CLI-GUIDE.md"
dsl-guide = "llm-md/corpus/DSL-GUIDE.md"
llm-md-docs = "docs/llm-md.txt"
racket-guide = "llm-md/corpus/RACKET-GUIDE.md"
main = "main.rkt"
man-page = "man/llm-md.1.md"
readme = "README.md"
wizard = "src/llms/wizard.rkt"
user-docs = "pollen/user-docs.html.pm"
tech-docs =  "scribblings/index.scrbl"
interpreter-context-docs = "scribblings/context-doc.scrbl"
interpreter-context = "src/interpreter/context.rkt"

### user >>>

Lets update our documentation to reflect the new cli command;

```

```

This functionality is implemented in;

{{@interpreter-context}}

Here is the main file;

{{@main}}

Only update the relevant sections in;

1. Update our man page;

{{@man-page}}

2. Upadate our readme;

{{@readme}}

3. Update our pollen user-docs;

{{@user-docs}}

4. Update our scribble tech-docs;

{{@interpreter-context-docs}}
