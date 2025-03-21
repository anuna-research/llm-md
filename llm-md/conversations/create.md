### context >>>
lang = "llm-md"
system = "You are an expert command line interface designer"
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

### user >>>

Fix this runtime error;

anuna-01@Anunas-Mac-mini llm-md % $ racket main.rkt  create --provider openai --model gpt-4 --template basic my-prompt.md
zsh: command not found: $
anuna-01@Anunas-Mac-mini llm-md % racket main.rkt create --provider openai --model gpt-4 --template basic my-prompt.md 
create-llm-md-file/params: broke its own contract
  promised: a procedure that optionally accepts the keyword #<procedure:create-llm-md-file/params> (this one is mandatory)
  produced: '#:provider
  create-llm-md-file/params accepts: 1 normal argument, the mandatory keyword #:provider, and the optional keywords #:model, #:parameters, #:system-message, and #:user-message
  in: (->*
       (path-string?)
       (#:model
        (or/c string? #f)
        #:parameters
        (or/c hash? #f)
        #:provider
        symbol?
        #:system-message
        string?
        #:user-message
        (or/c string? #f))
       void?)
  contract from: 
      <pkgs>/llm-md/src/llms/wizard.rkt
  blaming: <pkgs>/llm-md/src/llms/wizard.rkt
   (assuming the contract is correct)
  at: <pkgs>/llm-md/src/llms/wizard.rkt:23:11
  context...:
   /Applications/Racket v8.11.1/collects/racket/contract/private/blame.rkt:346:0: raise-blame-error
   /Applications/Racket v8.11.1/collects/racket/contract/private/provide.rkt:535:0: do-partial-app
   body of "/Users/anuna-01/Code/llm-md/src/llms/wizard.rkt"
anuna-01@Anunas-Mac-mini llm-md % git status

in src/llms/wizard.rkt.

Here is our main.rkt;

{{@main-app}}

Here is our src code;

{{$ code2prompt ./src --json}}
