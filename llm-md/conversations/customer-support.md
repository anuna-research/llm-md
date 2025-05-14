>### context >>>
lang = "llm-md"
system = "You are an expert command line interface designer"
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
parameters = { temperature = 1, max_tokens = 64000, thinking = { type = "enabled", budget_tokens = 8000 } }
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
install-script = "scripts/install.sh"
root-dir = "../"

### user >>>

Your task is to resolve this support ticket;

[](https://codeberg.org/anuna/llm-md/issues/23)

Here is our cli code;

{{@cli}}

Here is our full implementation code;

{{$ code2prompt src --json}}

Follow our racket code style guide;

{{@racket-guide}}


### Assistant >>>

```thinking

I need to analyze the issue and propose a solution for adding a feature to the `llm-md` command line interface that allows users to evaluate just the last N messages of a conversation. Let me understand the issue and existing codebase:

### Issue Summary
According to the ticket (#23), users want a way to evaluate only the last N messages in a conversation because conversations can evolve and earlier messages may lose relevance. The requested syntax would be either:
```
llm-md my-file.md --last-messages=4
```
or 
```
llm-md my-file --tail=4
```

### Analysis of Current CLI Implementation

Looking at the provided `cli.rkt` file, let me understand how the command line arguments are processed currently:

1. The cli.rkt file defines the command-line interface for the llm-md tool
2. It uses `process-args` function to parse and handle command-line arguments
3. It defines global variables like `command`, `input-file`, `output-file`, etc. to store parsed argument values
4. There's a main command-line processing block that executes different functions based on the provided commands and options

The most relevant function seems to be `process-llm-md` which loads an input file, evaluates it, and writes the results to an output file or appends them to the input file. This is the function I will need to modify to support the new feature.

### The Function I Need to Modify

The `process-llm-md` function currently:
1. Takes an input file path
2. Parses it into an AST
3. Evaluates the entire AST using `process-llm-md-ast`
4. Handles saving the response to output files or appending to the input file

What I need to add:
1. A way to parse only the last N messages from the file
2. Process only those messages through the LLM
3. Ensure the output works correctly

### How to implement the feature

I need to:
1. Add a new parameter to `process-llm-md` function to specify the number of last messages to process
2. Modify `process-llm-md-ast` to allow filtering messages
3. Add command-line option handling for `--last-messages=N` or `--tail=N`

Let's implement this feature:

First, I'll update the `process-llm-md-ast` function to support selecting a subset of messages:

```racket
;; @function process-llm-md-ast
;; @description Process an LLM-MD AST by evaluating and generating a response
;; @param ast [llm-md-file?] The parsed LLM-MD AST
;; @param provider [symbol?] LLM provider to use (default: 'anthropic)
;; @param model [(or/c #f string?)] Model to use (defaults to provider's default)
;; @param splice-content [(or/c #f string?)] Content to splice into {{@input}} tags
;; @param last-messages [(or/c #f exact-nonnegative-integer?)] Number of last messages to process
;; @return [conversation?] The updated conversation with the response
(define/contract (process-llm-md-ast ast
                                     [provider 'anthropic]
                                     [model #f]
                                     #:splice-content [splice-content #f]
                                     #:last-messages [last-messages #f])
  (->* (llm-md-file?) 
       (symbol? (or/c #f string?) 
                #:splice-content (or/c #f string?)
                #:last-messages (or/c #f exact-nonnegative-integer?)) 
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

  ;; Filter messages if last-messages is specified
  (define filtered-ast
    (if last-messages
        (let* ([all-messages (llm-md-file-messages ast)]
               ;; Always include context message if present
               [context-msg (let ([contexts (filter context-message? all-messages)])
                              (and (pair? contexts) (first contexts)))]
               ;; Get non-context messages
               [content-messages (filter (λ (msg) (not (context-message? msg))) all-messages)]
               ;; Take the last N messages
               [last-content-messages (take-right content-messages 
                                                (min last-messages (length content-messages)))]
               ;; Combine context message (if present) with last N content messages
               [filtered-messages (if context-msg
                                     (cons context-msg last-content-messages)
                                     last-content-messages)])
          (llm-md-file filtered-messages))
        ;; No filtering
        ast))

  ;; Evaluate the (possibly filtered) AST to get a conversation
  (define conv (evaluate-llm-md filtered-ast env #:input-content splice-content))

  ;; Rest of the function remains the same...
  ;; [The rest of the implementation stays as is]
)
```

Then I'll update the `process-llm-md` function to accept the new parameter:

```racket
;; @function process-llm-md
;; @description Process an LLM-MD file by parsing, evaluating, and optionally saving the results.
;; @param file-path [path-string?] Path to the input LLM-MD file
;; @param output-path [(or/c #f path-string?)] Optional path for JSON output file
;; @param append-to-input? [boolean?] Whether to append assistant response to input file
;; @param provider [symbol?] LLM provider to use (default: 'anthropic)
;; @param model [(or/c #f string?)] Model to use (defaults to provider's default)
;; @param splice-content [(or/c #f string?)] Content to splice into {{@input}} tags
;; @param last-messages [(or/c #f exact-nonnegative-integer?)] Number of last messages to process
;; @return [void?]
(define/contract (process-llm-md file-path
                                 [output-path #f]
                                 [append-to-input? #t]
                                 [provider 'anthropic]
                                 [model #f]
                                 #:splice-content [splice-content #f]
                                 #:last-messages [last-messages #f])
  (->* (path-string?)
       ((or/c #f path-string?) boolean? symbol? (or/c #f string?) 
              #:splice-content (or/c #f string?)
              #:last-messages (or/c #f exact-nonnegative-integer?))
       void?)

  (unless (file-exists? file-path)
    (raise-user-error 'process-llm-md "File does not exist: ~a" file-path))

  (displayln (format "Processing file: ~a" file-path))
  (displayln (format "Using provider: ~a~a"
                     provider
                     (if model
                         (format ", model: ~a" model)
                         "")))
  
  (when last-messages
    (displayln (format "Processing only the last ~a messages" last-messages)))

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
           (process-llm-md-ast ast provider model 
                               #:splice-content splice-content
                               #:last-messages last-messages))

         ;; Save to specified output file
         (when output-path
           (if (equal? output-path "-")
               ;; If output path is "-", pipe to STDOUT
               (display (format-output-file-response updated-conv))
               ;; Otherwise, save to file as usual
               (begin
                 (displayln (format "Saving response to: ~a" output-path))
                 (with-output-to-file output-path
                                      #:exists 'replace
                                      (λ ()
                                        (displayln (format-output-file-response updated-conv)))))))

         ;; Append to input file by default unless disabled
         (when (and append-to-input? (not output-path))
           (displayln (format "Appending assistant response to: ~a" file-path))
           (with-output-to-file file-path
                                #:exists 'append
                                (λ () (display (format-assistant-response updated-conv))))))))))
```

Finally, I'll update the command-line argument processing to handle the new option:

```racket
;; Manual argument processing function
(define (process-args args)
  (let loop ([remaining args])
    (if (null? remaining)
        '() ; Return empty list when done
        (let ([arg (car remaining)]
              [rest (cdr remaining)])
          (cond
            ;; Always process options first, regardless of position
            ;; [existing options...]
            
            [(or (equal? arg "--last-messages") (equal? arg "--tail"))
             (when (null? rest)
               (error 'llm-md "Missing value for ~a option" arg))
             (let ([val (string->number (car rest))])
               (unless (and val (exact-nonnegative-integer? val))
                 (error 'llm-md "Value for ~a must be a non-negative integer" arg))
               (set! last-messages val))
             (loop (cdr rest))]
            
            ;; [rest of existing options...]
            )))))
```

Now, in the main command execution section, I need to pass the `last-messages` parameter to `process-llm-md`:

```racket
(case command
  ;; [other commands...]
  
  [(evaluate run)
   (process-llm-md input-file
                   output-file
                   (not no-append?)
                   provider
                   model
                   #:splice-content splice-content-value
                   #:last-messages last-messages)]
  
  ;; [other commands...]
  )
```

I need to also initialize the `last-messages` variable at the top of the file:

```racket
;; Initialize state variables
(define command #f)
(define context-dirs #f)
(define parse-only? #f)
(define input-file #f)
(define splice-content-value #f)
(define output-file #f)
(define no-append? #f)
(define debug-mode? #f)
(define update-mode? #f)
(define check-update? #f)
(define help-requested? #f)
(define version-mode? #f)
(define provider 'anthropic)
(define model #f)
(define template #f)
(define last-messages #f) ;; Add this variable
(define use-fuzzy-patch? #f)
```

Finally, I'll update the help message to document the new option:

```racket
;; Display help message with command usage information
(define (show-usage)
  (displayln "Usage: llm-md <command> [options] [file]")
  (displayln "")
  (displayln "Commands:")
  ;; [existing command descriptions...]
  (displayln "")
  (displayln "Options:")
  (displayln "  -i, --input FILE       Input LLM-MD file to process")
  (displayln "  -o, --output FILE      Save output to specified file or '-' to pipe to STDOUT")
  (displayln "  --no-append            Don't append response to input file")
  (displayln "  --last-messages=N      Process only the last N messages")
  (displayln "  --tail=N               Alias for --last-messages")
  (displayln "  -d, --debug            Show detailed error information")
  ;; [rest of options...]
  (displayln "")
  (displayln "Examples:")
  ;; [existing examples...]
  (displayln "  llm-md file.md --last-messages=4   Process only the last 4 messages")
  (displayln "  llm-md file.md --tail=10           Process only the last 10 messages")
  ;; [rest of examples...]
)
```

This implementation covers:
1. Adding a new parameter to the `process-llm-md-ast` function to filter messages
2. Updating the `process-llm-md` function to pass this parameter
3. Adding command-line argument parsing for the new option
4. Updating the help documentation

Let me review this and make sure it covers all the requirements:

- It handles both suggested syntaxes (`--last-messages=N` and `--tail=N`)
- It properly filters messages, keeping the context message and the last N content messages
- It provides clear output indicating how many messages are being processed
- It properly integrates with the existing code structure

Looking good! Let me now create the complete implementation changes needed to resolve this issue.
```

# CLI Enhancement: Option to Process Last N Messages

Based on the issue #23, I'll implement a feature to allow processing only the last N messages of a conversation. This is useful when conversations evolve and earlier messages lose relevance.

## Approach

I'll add support for both requested syntaxes:
- `llm-md my-file.md --last-messages=4`
- `llm-md my-file.md --tail=4`

The implementation will:
1. Add a new parameter to track number of messages to process
2. Modify the AST processing to filter messages when needed
3. Update CLI argument handling
4. Update documentation

## Implementation

### 1. Add state variable for last messages

First, let's add a state variable to track the number of last messages to process:

```racket
;; Initialize state variables
(define command #f)
;; Existing variables...
(define last-messages #f) ;; New variable for last N messages
```

### 2. Update process-llm-md-ast to support filtering messages

```racket
;; @function process-llm-md-ast
;; @description Process an LLM-MD AST by evaluating and generating a response
;; @param ast [llm-md-file?] The parsed LLM-MD AST
;; @param provider [symbol?] LLM provider to use (default: 'anthropic)
;; @param model [(or/c #f string?)] Model to use (defaults to provider's default)
;; @param splice-content [(or/c #f string?)] Content to splice into {{@input}} tags
;; @param last-messages [(or/c #f exact-nonnegative-integer?)] Number of last messages to process
;; @return [conversation?] The updated conversation with the response
(define/contract (process-llm-md-ast ast
                                     [provider 'anthropic]
                                     [model #f]
                                     #:splice-content [splice-content #f]
                                     #:last-messages [last-messages #f])
  (->* (llm-md-file?) 
       (symbol? (or/c #f string?) 
                #:splice-content (or/c #f string?)
                #:last-messages (or/c #f exact-nonnegative-integer?)) 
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

  ;; Filter messages if last-messages is specified
  (define filtered-ast
    (if last-messages
        (let* ([all-messages (llm-md-file-messages ast)]
               ;; Always include context message if present
               [context-msg (let ([contexts (filter context-message? all-messages)])
                              (and (pair? contexts) (first contexts)))]
               ;; Get non-context messages
               [content-messages (filter (λ (msg) (not (context-message? msg))) all-messages)]
               ;; Take the last N messages
               [last-content-messages (take-right content-messages 
                                                (min last-messages (length content-messages)))]
               ;; Combine context message (if present) with last N content messages
               [filtered-messages (if context-msg
                                     (cons context-msg last-content-messages)
                                     last-content-messages)])
          (llm-md-file filtered-messages))
        ;; No filtering
        ast))

  ;; Evaluate the (possibly filtered) AST to get a conversation
  (define conv (evaluate-llm-md filtered-ast env #:input-content splice-content))

  ;; Try to extract model from TOML context data
  ;; [Rest of the function remains the same as the original]
  ;; ...
```

### 3. Update process-llm-md to pass the last-messages parameter

```racket
;; @function process-llm-md
;; @description Process an LLM-MD file by parsing, evaluating, and optionally saving the results.
;; @param file-path [path-string?] Path to the input LLM-MD file
;; @param output-path [(or/c #f path-string?)] Optional path for JSON output file
;; @param append-to-input? [boolean?] Whether to append assistant response to input file
;; @param provider [symbol?] LLM provider to use (default: 'anthropic)
;; @param model [(or/c #f string?)] Model to use (defaults to provider's default)
;; @param splice-content [(or/c #f string?)] Content to splice into {{@input}} tags
;; @param last-messages [(or/c #f exact-nonnegative-integer?)] Number of last messages to process
;; @return [void?]
(define/contract (process-llm-md file-path
                                 [output-path #f]
                                 [append-to-input? #t]
                                 [provider 'anthropic]
                                 [model #f]
                                 #:splice-content [splice-content #f]
                                 #:last-messages [last-messages #f])
  (->* (path-string?)
       ((or/c #f path-string?) boolean? symbol? (or/c #f string?) 
              #:splice-content (or/c #f string?)
              #:last-messages (or/c #f exact-nonnegative-integer?))
       void?)

  (unless (file-exists? file-path)
    (raise-user-error 'process-llm-md "File does not exist: ~a" file-path))

  (displayln (format "Processing file: ~a" file-path))
  (displayln (format "Using provider: ~a~a"
                     provider
                     (if model
                         (format ", model: ~a" model)
                         "")))
  
  (when last-messages
    (displayln (format "Processing only the last ~a messages" last-messages)))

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
           (process-llm-md-ast ast provider model 
                              #:splice-content splice-content
                              #:last-messages last-messages))

         ;; [Rest of the function remains the same as the original]
         ;; ...
```

### 4. Update command-line argument processing

```racket
;; Manual argument processing function
(define (process-args args)
  (let loop ([remaining args])
    (if (null? remaining)
        '() ; Return empty list when done
        (let ([arg (car remaining)]
              [rest (cdr remaining)])
          (cond
            ;; [Existing options...]
            
            ;; Handle --last-messages=N format
            [(regexp-match #rx"^--last-messages=(.+)$" arg)
             => (lambda (m)
                  (let ([val (string->number (cadr m))])
                    (unless (and val (exact-nonnegative-integer? val))
                      (error 'llm-md "Value for --last-messages must be a non-negative integer"))
                    (set! last-messages val))
                  (loop rest))]
            
            ;; Handle --tail=N format
            [(regexp-match #rx"^--tail=(.+)$" arg)
             => (lambda (m)
                  (let ([val (string->number (cadr m))])
                    (unless (and val (exact-nonnegative-integer? val))
                      (error 'llm-md "Value for --tail must be a non-negative integer"))
                    (set! last-messages val))
                  (loop rest))]
            
            ;; Handle --last-messages N and --tail N format
            [(or (equal? arg "--last-messages") (equal? arg "--tail"))
             (when (null? rest)
               (error 'llm-md "Missing value for ~a option" arg))
             (let ([val (string->number (car rest))])
               (unless (and val (exact-nonnegative-integer? val))
                 (error 'llm-md "Value for ~a must be a non-negative integer" arg))
               (set! last-messages val))
             (loop (cdr rest))]
            
            ;; [Existing options handling continues...]
            )))))
```

### 5. Pass last-messages to the process-llm-md call

```racket
;; In the main function, update the evaluate/run case:
[(evaluate run)
 (process-llm-md input-file
                output-file
                (not no-append?)
                provider
                model
                #:splice-content splice-content-value
                #:last-messages last-messages)]
```

### 6. Update help documentation

```racket
;; Display help message with command usage information
(define (show-usage)
  (displayln "Usage: llm-md <command> [options] [file]")
  (displayln "")
  (displayln "Commands:")
  ;; [existing commands...]
  (displayln "")
  (displayln "Options:")
  (displayln "  -i, --input FILE       Input LLM-MD file to process")
  (displayln "  -o, --output FILE      Save output to specified file or '-' to pipe to STDOUT")
  (displayln "  --no-append            Don't append response to input file")
  (displayln "  --last-messages=N      Process only the last N messages")
  (displayln "  --tail=N               Alias for --last-messages")
  (displayln "  -d, --debug            Show detailed error information")
  ;; [other options...]
  (displayln "")
  (displayln "Examples:")
  ;; [existing examples...]
  (displayln "  llm-md file.md --last-messages=4   Process only the last 4 messages")
  (displayln "  llm-md file.md --tail=10           Process only the last 10 messages")
  ;; [other examples...]
)
```

## Testing

To test this implementation:
1. Create an LLM-MD file with multiple messages
2. Run with `--last-messages=N` to verify only the last N messages are processed
3. Run with `--tail=N` to verify it works the same
4. Test with various values of N including edge cases (0, 1, very large numbers)

## Conclusion

This implementation adds the requested feature while:
1. Maintaining backward compatibility
2. Following the existing code style
3. Handling the context message appropriately (preserving it)
4. Providing clear output to users
5. Supporting both requested syntaxes

The changes are minimal and focused on the specific feature request, ensuring we don't disturb the existing functionality.

### user >>>

Hello!