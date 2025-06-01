### context >>>
lang = "llm-md"
system = "You are an expert racket lang developer."
model = "urn:llm:anthropic:claude-opus-4-20250514"
parameters = { temperature = 1, max_tokens = 64000, thinking = { type = "enabled", budget_tokens = 12000 } }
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
patch = "src/interpreter/patch.rkt"
example-py = "examples/example.py"
example-apply = "examples/patch-test.md"
root-dir = "../"
context = "llm-md/corpus/context.md"
patch = true

### user >>>

Fix this compile time error;

```

src/interpreter/agent-chain.rkt:568:20: current-send-prompt-proc: unbound identifier
  in: current-send-prompt-proc
  compilation context...:
   /Users/anuna-01/Code/llm-md/src/interpreter/agent-chain.rkt
   /Users/anuna-01/Code/llm-md/src/cli.rkt
  location...:
   src/interpreter/agent-chain.rkt:568:20
  context...:
   /Applications/Racket v8.11.1/collects/compiler/private/cm-minimal.rkt:696:0: compile-zo*
   /Applications/Racket v8.11.1/collects/compiler/private/cm-minimal.rkt:452:15
   /Applications/Racket v8.11.1/collects/compiler/private/cm-minimal.rkt:441:12: build
   /Applications/Racket v8.11.1/collects/compiler/private/cm-minimal.rkt:412:0: maybe-compile-zo
   /Applications/Racket v8.11.1/collects/compiler/private/cm-minimal.rkt:210:0: compile-root
   /Applications/Racket v8.11.1/collects/compiler/private/cm-minimal.rkt:145:4: compilation-manager-load-handler
   /Applications/Racket v8.11.1/collects/compiler/private/cm-minimal.rkt:696:0: compile-zo*
   /Applications/Racket v8.11.1/collects/compiler/private/cm-minimal.rkt:452:15
   /Applications/Racket v8.11.1/collects/compiler/private/cm-minimal.rkt:441:12: build
   /Applications/Racket v8.11.1/collects/compiler/private/cm-minimal.rkt:412:0: maybe-compile-zo
   /Applications/Racket v8.11.1/collects/compiler/private/cm-minimal.rkt:210:0: compile-root
   /Applications/Racket v8.11.1/collects/compiler/private/cm-minimal.rkt:105:4
   /Applications/Racket v8.11.1/share/pkgs/compiler-lib/compiler/commands/make.rkt:69:0
   body of "/Applications/Racket v8.11.1/share/pkgs/compiler-lib/compiler/commands/make.rkt"
   /Applications/Racket v8.11.1/collects/raco/raco.rkt:41:0
   body of "/Applications/Racket v8.11.1/collects/raco/raco.rkt"
   ...
```

in 

{{@src.interpreter.agent-chain}}

follow this code style;

{{@racket-guide}}
