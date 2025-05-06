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

I want to refactor process-llm-md and break it into two functions,

the existing function

and a new function called

process-llm-md-ast

which takes an ast llm-md-file? and an optional #:splice-content

and returns a conversation?

these two functions should, for the most part, share an implementation to keep our code DRY.

Here is our cli.rkt;

{{@cli}}

follow this racket-guide;

{{@racket-guide}}


### Assistant >>>

```thinking

I'm being asked to refactor the `process-llm-md` function from the cli.rkt file, and extract a new function called `process-llm-md-ast`. The new function should:

1. Take an AST (`llm-md-file?`) instead of a file path
2. Accept an optional `#:splice-content` parameter
3. Return a `conversation?` instead of producing side effects
4. Share most of the implementation with the original function to keep the code DRY

Let me analyze the existing code carefully to design this refactoring:

Current `process-llm-md` function:
- Takes file path, output path, append flag, provider, model, and splice content
- Reads file, parses it to get AST
- Creates environment
- Sets variables in environment
- Evaluates AST to get conversation
- Extracts provider and model info from context data
- Sends conversation to LLM provider
- Updates conversation with response
- Outputs JSON
- Optionally saves to output file
- Optionally appends to input file

The new `process-llm-md-ast` function should:
- Take an AST directly (skipping file reading and parsing)
- Take an optional splice content
- Set up environment
- Set variables in environment
- Evaluate AST to get conversation
- Extract provider and model info
- Send conversation to LLM provider
- Update conversation with response
- Return the updated conversation

To refactor this properly, I should:
1. Extract the core logic from `process-llm-md` into a helper function that both will use
2. Keep all the file I/O operations in `process-llm-md`
3. Create the new `process-llm-md-ast` that works directly with ASTs
4. Ensure both functions use the shared implementation correctly

Let me design the refactoring:

```racket
;; New function to process an LLM-MD AST
(define/contract (process-llm-md-ast ast [provider 'anthropic] [model #f] #:splice-content [splice-content #f])
  (->* (llm-md-file?) (symbol? (or/c #f string?) #:splice-content (or/c #f string?)) conversation?)
  ;; Common implementation would go here
  )

;; Modified existing function
(define/contract (process-llm-md file-path [output-path #f] [append-to-input? #t] [provider 'anthropic] [model #f] #:splice-content [splice-content #f])
  (->* (path-string?) ((or/c #f path-string?) boolean? symbol? (or/c #f string?) #:splice-content (or/c #f string?)) void?)
  ;; Parse file to get AST
  ;; Call common implementation
  ;; Handle output and file operations
  )
```

The common implementation should handle:
- Setting up environment
- Processing the AST with evaluation
- Getting the conversation from LLM
- Updating the conversation with the response

Let me now implement this:
```

# Refactoring `process-llm-md` Function

I'll refactor the code by extracting the core functionality into a new `process-llm-md-ast` function while maintaining DRY principles.

Here's my implementation:

```racket
;; @function process-llm-md-ast
;; @description Process an LLM-MD AST by evaluating and generating a response
;; @param ast [llm-md-file?] The parsed LLM-MD AST 
;; @param provider [symbol?] LLM provider to use (default: 'anthropic)
;; @param model [(or/c #f string?)] Model to use (defaults to provider's default)
;; @param splice-content [(or/c #f string?)] Content to splice into {{@input}} tags
;; @return [conversation?] The updated conversation with the response
(define/contract (process-llm-md-ast ast
                                    [provider 'anthropic]
                                    [model #f]
                                    #:splice-content [splice-content #f])
  (->* (llm-md-file?)
       (symbol? (or/c #f string?) #:splice-content (or/c #f string?))
       conversation?)
  
  ;; Create environment and evaluate the AST
  (define env (make-environment))
  
  ;; Set the splice content in the environment if provided
  (when splice-content
    (set-variable! "input" splice-content env))
  
  ;; Set the provider and model in the environment
  (set-variable! "llm-provider" (symbol->string provider) env)
  (when model
    (set-variable! "llm-model" model env))
  
  ;; Evaluate the AST to get a conversation
  (define conv (evaluate-llm-md ast env #:input-content splice-content))
  
  ;; Try to extract model from TOML context data
  (define context-msg
    (let ([contexts (filter context-message? (llm-md-file-messages ast))])
      (and (pair? contexts) (first contexts))))
  
  (define context-model
    (if context-msg
        (get-hash-value (context-message-toml-data context-msg) "model" #f)
        #f))
  
  ;; Parse URN if present and extract both provider and model
  (define-values (extracted-provider extracted-model)
    (if (and context-model (string? context-model) (string-prefix? context-model "urn:llm:"))
        (let ([parsed-urn (parse-llm-urn context-model)])
          ;; Return both provider and model from URN
          (values (llm-urn-provider parsed-urn) (llm-urn-model parsed-urn)))
        (values provider context-model)))
  
  ;; Command-line provider takes precedence over extracted provider
  (define effective-provider
    (if (not (eq? provider 'anthropic)) ; Only override if not default
        provider
        extracted-provider))
  
  ;; Command-line model takes precedence over context model
  (define effective-model
    (cond
      [model model]
      [extracted-model extracted-model]
      [else (case provider
              [(anthropic) "claude-3-7-sonnet-20250219"]
              [(openai) "o3-mini-2025-01-31"]
              [else #f])]))
  
  ;; Send the conversation to the LLM provider and get a response
  (define response
    (cond
      [effective-model (send-prompt effective-provider conv #:model effective-model)]
      [else (send-prompt provider conv)]))
  
  ;; Add the response to the conversation and return it
  (make-conversation (append (conversation-messages conv)
                            (list (hash 'role "assistant" 'content response)))
                     (conversation-system-message conv)))

;; @function process-llm-md
;; @description Process an LLM-MD file by parsing, evaluating, and optionally saving the results.
;; @param file-path [path-string?] Path to the input LLM-MD file
;; @param output-path [(or/c #f path-string?)] Optional path for JSON output file
;; @param append-to-input? [boolean?] Whether to append assistant response to input file
;; @param provider [symbol?] LLM provider to use (default: 'anthropic)
;; @param model [(or/c #f string?)] Model to use (defaults to provider's default)
;; @param splice-content [(or/c #f string?)] Content to splice into {{@input}} tags
;; @return [void?]
(define/contract (process-llm-md file-path
                                [output-path #f]
                                [append-to-input? #t]
                                [provider 'anthropic]
                                [model #f]
                                #:splice-content [splice-content #f])
  (->* (path-string?)
       ((or/c #f path-string?) boolean? symbol? (or/c #f string?) #:splice-content (or/c #f string?))
       void?)

  (unless (file-exists? file-path)
    (raise-user-error 'process-llm-md "File does not exist: ~a" file-path))

  (displayln (format "Processing file: ~a" file-path))
  (displayln (format "Using provider: ~a~a"
                     provider
                     (if model
                         (format ", model: ~a" model)
                         "")))

  (with-handlers ([exn:fail? (λ (e)
                               (eprintf "Error processing file: ~a\n" (exn-message e))
                               (raise e))])
    (with-input-from-file
     file-path
     (λ ()
       (let-values ([(ast start-pos end-pos) (parse-llm-md (current-input-port))])
         ;; Create environment and evaluate the AST
         (when splice-content
           (printf "Setting input variable for {{@input}} replacement: ~a\n" splice-content))
         
         ;; Use process-llm-md-ast to get the updated conversation
         (define updated-conv 
           (process-llm-md-ast ast provider model #:splice-content splice-content))

         ;; Convert the updated conversation to JSON
         (define json-response (conversation->json updated-conv))

         ;; Print to stdout
         (displayln json-response)

         ;; Save to specified output file
         (when output-path
           (displayln (format "Saving response to: ~a" output-path))
           (with-output-to-file output-path #:exists 'replace (λ () (displayln json-response))))

         ;; Append to input file by default unless disabled
         (when append-to-input?
           (displayln (format "Appending assistant response to: ~a" file-path))
           (with-output-to-file file-path
                               #:exists 'append
                               (λ () (display (format-assistant-response updated-conv))))))))))
```

## Key Changes:

1. Created a new `process-llm-md-ast` function that:
   - Takes an AST directly (instead of a file path)
   - Performs the core LLM processing logic
   - Returns a `conversation?` with the response

2. Refactored `process-llm-md` to:
   - Handle file I/O and parsing
   - Call `process-llm-md-ast` with the parsed AST
   - Handle the output operations (printing, saving to files)

3. Added proper documentation for both functions following the Racket style guide.

4. Made sure the contract for `process-llm-md-ast` properly specifies that it takes an `llm-md-file?` (the AST) and returns a `conversation?`.

This refactoring maintains DRY principles by moving the core logic to `process-llm-md-ast` while keeping the file I/O operations in `process-llm-md`.
