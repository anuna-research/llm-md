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
user-docs = "pollen/user-docs.html.pm"
tech-docs =  "scribblings/index.scrbl"

### user >>>

Implement the following feature;

14. **Provide syntax validation command** - Add a way to check syntax without executing:

    llm-md validate file.md
    
    
in 

{{@main}}

Follow this racket code-style;

{{@racket-guide}}


### Assistant >>>

```thinking

I need to implement a syntax validation command for the `llm-md` command-line interface that will check the syntax of an LLM-MD file without executing it. Let me break down the requirements:

1. Add a new command `validate` that takes a file path as input
2. The command should parse the file and check for syntax errors
3. It should not execute or evaluate the file
4. It should provide meaningful error messages if there are syntax issues
5. It should confirm that the file is valid if no issues are found

Let's see how I can implement this within the existing code structure:

1. First, I need to add the `validate` command to the command handling in the `main` module
2. I'll need to create a function that just parses the file but doesn't evaluate it, reporting any errors
3. This function should be included in the exported API

Here's my implementation plan:

1. Create a new function `validate-llm-md` that takes a file path and checks syntax
2. Add the `validate` command to the command handling logic
3. Update the help message to include information about the new command

Let me write the implementation:

```racket
;; @function validate-llm-md
;; @description Validates the syntax of an LLM-MD file without executing it
;; @param file-path [path-string?] Path to the LLM-MD file to validate
;; @return [void?] Prints validation result to the current output port
(define/contract (validate-llm-md file-path)
  (-> path-string? void?)
  (unless (file-exists? file-path)
    (raise-user-error 'validate-llm-md "File does not exist: ~a" file-path))

  (displayln (format "Validating syntax of file: ~a" file-path))
  (with-handlers ([exn:fail? (λ (e)
                               (displayln "Syntax validation failed.")
                               (displayln (format "Error: ~a" (exn-message e)))
                               (exit 1))])
    (with-input-from-file
     file-path
     (λ ()
       (let-values ([(ast start-pos end-pos) (parse-llm-md (current-input-port))])
         (displayln "Syntax is valid.")
         #t))))
  (void))
```

Now I'll need to add this function to the `provide` list at the top of the file:

```racket
(provide (contract-out [parse-and-print-llm-md (-> path-string? void?)]
                      [process-llm-md (->* (path-string?) ((or/c #f path-string?) boolean?) void?)]
                      [format-assistant-response (-> conversation? string?)]
                      [validate-llm-md (-> path-string? void?)]))
```

Next, I need to update the command handling in the main module to include the new `validate` command. I'll add it to the list of known commands and handle it appropriately:

1. Add "validate" to the list of known commands
2. Call the `validate-llm-md` function when the command is "validate"

I'll also need to update the help message to include information about the new command.

Now with those insights, let me create the final implementation that follows the Racket style guide:

For the function definition of `validate-llm-md`:
- It should check if the file exists 
- It should try to parse the file using the existing parser
- It should provide clear error messages if parsing fails
- It should confirm that the file is valid if parsing succeeds

The function should follow the style guide with proper documentation, contract specification, and clear error handling.

For the main module:
- Add "validate" to the list of recognized commands
- Update the command processing logic to handle the validate command
- Call the validate-llm-md function when the command is "validate"
- Update the help text to include information about the new command

With all this in mind, let me now write the final implementation.
```

Looking at your request, I need to implement a `validate` command for the `llm-md` CLI tool that checks syntax without executing. Let me implement this feature:

```racket
#lang racket

;; @title LLM-MD Command-Line Interface
;; @description Parser and evaluator for LLM-MD files
;; @author Anuna Research
;; @version 0.1.0-alpha

(define current-version "0.1.0-alpha.30")

(require racket/cmdline
         racket/pretty
         racket/port
         racket/file
         racket/string
         json
         net/url
         "./src/parser/parser.rkt"
         "./src/parser/ast.rkt"
         "./src/llms/api.rkt"
         "./src/llms/utils.rkt"
         "./src/llms/types.rkt"
         "./src/llms/custom-providers.rkt"
         "./src/interpreter/utils.rkt"
         "./src/interpreter/evaluation.rkt"
         "./src/interpreter/environment.rkt")

(provide (contract-out [parse-and-print-llm-md (-> path-string? void?)]
                       [process-llm-md (->* (path-string?) ((or/c #f path-string?) boolean?) void?)]
                       [format-assistant-response (-> conversation? string?)]
                       [validate-llm-md (-> path-string? boolean?)]))

;; @function validate-llm-md
;; @description Validates the syntax of an LLM-MD file without executing it
;; @param file-path [path-string?] Path to the LLM-MD file to validate
;; @return [boolean?] #t if syntax is valid, #f otherwise
(define/contract (validate-llm-md file-path)
  (-> path-string? boolean?)
  (unless (file-exists? file-path)
    (raise-user-error 'validate-llm-md "File does not exist: ~a" file-path))

  (displayln (format "Validating syntax of file: ~a" file-path))
  (with-handlers ([exn:fail? (λ (e)
                               (displayln "Syntax validation failed.")
                               (displayln (format "Error: ~a" (exn-message e)))
                               #f)])
    (with-input-from-file
     file-path
     (λ ()
       (let-values ([(ast start-pos end-pos) (parse-llm-md (current-input-port))])
         (displayln "Syntax is valid.")
         #t))))
  )

;; Helper function to safely get a value from a hash with either string or symbol keys
(define (get-hash-value hash key default)
  (cond
    [(not hash) default]
    [(hash-has-key? hash key) (hash-ref hash key)]
    [(and (string? key) (hash-has-key? hash (string->symbol key)))
     (hash-ref hash (string->symbol key))]
    [(and (symbol? key) (hash-has-key? hash (symbol->string key)))
     (hash-ref hash (symbol->string key))]
    [else default]))

;; Function to check for updates
(define (check-for-updates [silent? #f])
  (define version-check-url "https://codeberg.org/api/v1/repos/anunaresearch/llm-md/releases/latest")

  (with-handlers ([exn:fail? (λ (e)
                               (unless silent?
                                 (eprintf "Failed to check for updates: ~a\n" (exn-message e)))
                               #f)])
    (define release-info
      (string->jsexpr (port->string (get-pure-port (string->url version-check-url)))))

    (define latest-version
      (let ([tag (hash-ref release-info "tag_name" #f)]) (and tag (regexp-replace #rx"^v" tag ""))))

    (if (and latest-version (version<? current-version latest-version))
        (begin
          (unless silent?
            (printf "Update available: v~a (you have v~a)\n" latest-version current-version)
            (printf "Download from: https://codeberg.org/anunaresearch/llm-md/releases/latest\n")
            (printf "Or run: llm-md update\n"))
          #t)
        (begin
          (unless silent?
            (printf "You're using the latest version (v~a)\n" current-version))
          #f))))

;; Version comparison that handles alpha/beta/rc versions
(define (version<? v1 v2)
  ;; Parse version string into components
  (define (parse-version v)
    (define number-parts (regexp-match* #rx"[0-9]+" v))
    (define numbers (map string->number number-parts))

    (define pre-release-rank
      (cond
        [(regexp-match? #rx"alpha|-a" v) 0]
        [(regexp-match? #rx"beta|-b" v) 1]
        [(regexp-match? #rx"rc|-r" v) 2]
        [else 3])) ; stable releases rank higher

    (list numbers pre-release-rank))

  (define v1-parsed (parse-version v1))
  (define v2-parsed (parse-version v2))

  (define v1-numbers (first v1-parsed))
  (define v2-numbers (first v2-parsed))
  (define v1-rank (second v1-parsed))
  (define v2-rank (second v2-parsed))

  ;; Compare version numbers
  (define (compare-numbers nums1 nums2)
    (cond
      ;; If numbers are equal, compare pre-release ranks
      [(and (null? nums1) (null? nums2)) (< v1-rank v2-rank)]
      [(null? nums1) #t] ; shorter version is lower
      [(null? nums2) #f] ; longer version is higher
      [(< (car nums1) (car nums2)) #t]
      [(> (car nums1) (car nums2)) #f]
      [else (compare-numbers (cdr nums1) (cdr nums2))]))

  (compare-numbers v1-numbers v2-numbers))

;; Function to handle update request
(define (perform-update)
  (printf "Updating llm-md:\n")
  (printf
   "1. Download latest release from: https://codeberg.org/anunaresearch/llm-md/releases/latest\n")
  (printf "2. Or use the one-line installer:\n")
  (printf
   "   curl -fsSL https://codeberg.org/anunaresearch/llm-md/raw/branch/main/install.sh | bash\n")
  (exit 0))

;; @function parse-and-print-llm-md
;; @description Parses an LLM-MD file and pretty-prints its AST.
;; @param file-path [path-string?] Path to the LLM-MD file to parse
;; @return [void?] Prints the AST to the current output port
(define/contract (parse-and-print-llm-md file-path)
  (-> path-string? void?)
  (unless (file-exists? file-path)
    (raise-user-error 'parse-and-print-llm-md "File does not exist: ~a" file-path))

  (displayln (format "Parsing file: ~a" file-path))
  (with-handlers ([exn:fail? (λ (e)
                               (eprintf "Error parsing file: ~a\n" (exn-message e))
                               (raise e))])
    (with-input-from-file
     file-path
     (λ ()
       (let-values ([(ast start-pos end-pos) (parse-llm-md (current-input-port))])
         (pretty-print ast))))))

;; @function format-assistant-response
;; @description Formats assistant messages from a conversation for appending to files.
;; @param conv [conversation?] The conversation containing messages
;; @return [string?] Formatted assistant messages in LLM-MD format
(define/contract (format-assistant-response conv)
  (-> conversation? string?)
  (string-join (for/list ([msg (conversation-messages conv)]
                          #:when (equal? (hash-ref msg 'role) "assistant"))
                 (format "\n\n### Assistant >>>\n\n~a\n" (hash-ref msg 'content)))
               ""))

;; @function process-llm-md
;; @description Process an LLM-MD file by parsing, evaluating, and optionally saving the results.
;; @param file-path [path-string?] Path to the input LLM-MD file
;; @param output-path [(or/c #f path-string?)] Optional path for JSON output file
;; @param append-to-input? [boolean?] Whether to append assistant response to input file
;; @param provider [symbol?] LLM provider to use (default: 'anthropic)
;; @param model [(or/c #f string?)] Model to use (defaults to provider's default)
;; @return [void?]
(define/contract (process-llm-md file-path
                                 [output-path #f]
                                 [append-to-input? #t]
                                 [provider 'anthropic]
                                 [model #f])
  (->* (path-string?) ((or/c #f path-string?) boolean? symbol? (or/c #f string?)) void?)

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
         (define env (make-environment))

         ;; Set the provider and model in the environment
         (set-variable! "llm-provider" (symbol->string provider) env)
         (when model
           (set-variable! "llm-model" model env))

         ;; Evaluate the AST to get a conversation
         (define conv (evaluate-llm-md ast env))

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
                 (displayln (format "Parsed URN: provider=~a, model=~a"
                                    (llm-urn-provider parsed-urn)
                                    (llm-urn-model parsed-urn)))
                 ;; Return both provider and model from URN
                 (values (llm-urn-provider parsed-urn) (llm-urn-model parsed-urn)))
               (begin
                 (displayln (format "Using context model directly: ~a" context-model))
                 (values provider context-model))))

         ;; Command-line provider takes precedence over extracted provider
         (define effective-provider
           (if (not (eq? provider 'anthropic)) ; Only override if not default
               provider
               extracted-provider))

         ;; Command-line model takes precedence over context model
         (define effective-model
           (cond
             [model
              (begin
                (displayln "Using command-line model")
                model)]
             [extracted-model
              (begin
                (displayln (format "Using extracted model from context: ~a" extracted-model))
                extracted-model)]
             [else
              (begin
                (displayln "Using default model for provider")
                (case provider
                  [(anthropic) "claude-3-7-sonnet-20250219"]
                  [(openai) "o3-mini-2025-01-31"]
                  [else #f]))]))

         (displayln (format "Using model: ~a" effective-model))

         ;; Add this debug output
         (when effective-model
           (define params (get-model-parameters effective-model))
           (when params
             (displayln (format "Custom parameters for model ~a:" effective-model))
             (for ([(k v) (in-hash params)])
               (displayln (format "  ~a: ~a" k v)))))

         (when context-model
           (let ([model-name
                  (if (and (string? context-model) (string-prefix? context-model "urn:llm:"))
                      (let ([parsed-urn (parse-llm-urn context-model)]) (llm-urn-model parsed-urn))
                      context-model)])
             (when model-name
               (define params (get-model-parameters model-name))
               (when params
                 (displayln (format "Found custom parameters for model ~a: ~a" model-name params))))))

         ;; Send the conversation to the LLM provider and get a response
         (define response
           (cond
             [effective-model (send-prompt effective-provider conv #:model effective-model)]
             [else (send-prompt provider conv)]))

         ;; Add the response to the conversation
         (define updated-conv
           (make-conversation (append (conversation-messages conv)
                                      (list (hash 'role "assistant" 'content response)))
                              (conversation-system-message conv)))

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

;; Display help message with command usage information
(define (show-usage)
  (displayln "Usage: llm-md <command> [options] [file]")
  (displayln "")
  (displayln "Commands:")
  (displayln "  parse     Parse an LLM-MD file and print its AST")
  (displayln "  evaluate  Process an LLM-MD file (default if command omitted)")
  (displayln "  run       Alias for 'evaluate'")
  (displayln "  validate  Check syntax without executing the file")
  (displayln "  update    Update to the latest version")
  (displayln "  version   Display the current version")
  (displayln "  help      Show this help message")
  (displayln "")
  (displayln "Options:")
  (displayln "  -i, --input FILE       Input LLM-MD file to process")
  (displayln "  -o, --output FILE      Save output to specified file")
  (displayln "  --no-append            Don't append response to input file")
  (displayln "  -d, --debug            Show detailed error information")
  (displayln "  --provider PROVIDER    LLM provider to use (anthropic, openai)")
  (displayln "  --model MODEL          Model to use (defaults to provider's default)")
  (displayln "  -v, --version          Display the current version")
  (displayln "  --check-update         Check if a new version is available")
  (displayln "")
  (displayln "Examples:")
  (displayln "  llm-md parse file.md             Parse and print AST")
  (displayln "  llm-md evaluate file.md          Evaluate file (with default settings)")
  (displayln "  llm-md run file.md -o out.json   Evaluate and save to JSON")
  (displayln "  llm-md validate file.md          Check syntax without executing")
  (displayln "  llm-md file.md                   Same as 'evaluate file.md' (for compatibility)")
  (displayln "")
  (displayln "For backward compatibility, flags like -p/--parse are still supported:")
  (displayln "  llm-md -p file.md                Same as 'parse file.md'"))

(module+ main
  (define command #f)
  (define parse-only? #f)
  (define input-file #f)
  (define output-file #f)
  (define no-append? #f)
  (define debug-mode? #f)
  (define update-mode? #f)
  (define check-update? #f)
  (define help-requested? #f)
  (define version-mode? #f)
  (define provider 'anthropic)
  (define model #f)

  ;; First, check for a command as the first argument without using command-line
  (define args (current-command-line-arguments))
  (when (and (vector? args) (> (vector-length args) 0))
    (define first-arg (vector-ref args 0))
    (when (or (equal? first-arg "help") (equal? first-arg "--help") (equal? first-arg "-h"))
      (set! help-requested? #t)))

  ;; If help was explicitly requested, show usage and exit
  (when help-requested?
    (show-usage)
    (exit 0))

  (command-line
   #:program "llm-md"
   #:once-each [("-i" "--input") file-path "Input LLM-MD file to process" (set! input-file file-path)]
   [("-p" "--parse") "Only parse and print AST (don't evaluate)" (set! parse-only? #t)]
   [("-o" "--output") file-path "Save output to specified file" (set! output-file file-path)]
   [("--no-append")
    "Don't append response to input file (responses are appended by default)"
    (set! no-append? #t)]
   [("-d" "--debug") "Show detailed error information including stack traces" (set! debug-mode? #t)]
   [("--provider")
    provider-name
    "LLM provider to use (anthropic, openai)"
    (set! provider (string->symbol provider-name))]
   [("-u" "--update") "Update to the latest version" (set! update-mode? #t)]
   [("--check-update") "Check if a new version is available" (set! check-update? #t)]
   [("-v" "--version") "Display the current version and exit" (set! version-mode? #t)]
   [("--model")
    model-name
    "Model to use (defaults to provider's default model)"
    (set! model model-name)]
   #:args args
   ;; Show help if requested
   (when help-requested?
     (show-usage)
     (exit 0))
   ;; Handle version display first
   (when (or version-mode? (and (pair? args) (equal? (car args) "version")))
     (printf "v~a\n" current-version)
     (exit 0))
   ;; Handle update requests
   (when (or update-mode? (and (pair? args) (equal? (car args) "update")))
     (perform-update)
     (exit 0))
   (when check-update?
     (check-for-updates)
     (exit 0))
   ;; Process command and file arguments
   (cond
     ;; No arguments provided
     [(null? args)
      (show-usage)
      (exit 1)]

     ;; First argument is a known command
     [(and (pair? args) (member (car args) '("parse" "evaluate" "run" "validate" "help")))
      (set! command (string->symbol (car args)))
      (when (eq? command 'help)
        (show-usage)
        (exit 0))
      (when (pair? (cdr args))
        (set! input-file (cadr args)))]

     ;; First argument doesn't match a command, treat it as a file (backward compatibility)
     [(pair? args)
      (set! input-file (car args))
      (if parse-only?
          (set! command 'parse)
          (set! command 'evaluate))]

     ;; Should not reach here
     [else
      (show-usage)
      (exit 1)])
   ;; Set default command if not specified
   (unless command
     (set! command (if parse-only? 'parse 'evaluate)))
   ;; Ensure we have an input file for commands that need it
   (when (and (member command '(parse evaluate run validate)) (not input-file))
     (displayln "Error: Input file is required for this command")
     (exit 1))
   ;; Process the command
   (with-error-handling
    (λ ()
      (case command
        [(parse) (parse-and-print-llm-md input-file)]
        [(evaluate run) (process-llm-md input-file output-file (not no-append?) provider model)]
        [(validate) 
         (when (validate-llm-md input-file)
           (exit 0))
         (exit 1)]
        [else (displayln (format "Unknown command: ~a" command))]))
    debug-mode?)))

(module+ test
  (require rackunit)

  ;; Mock conversation for testing
  (define (make-test-conversation)
    (make-conversation (list (hash 'role "user" 'content "Hello")
                             (hash 'role "assistant" 'content "Hi there"))
                       "You are a helpful assistant."))

  ;; Tests for format-assistant-response
  (test-case "format-assistant-response extracts assistant messages"
    (define conv (make-test-conversation))
    (define result (format-assistant-response conv))
    (check-equal? result "\n\n### Assistant >>>\n\nHi there\n"))

  ;; Tests for parse-and-print-llm-md
  (test-case "parse-and-print-llm-md fails on non-existent file"
    (check-exn exn:fail? (λ () (parse-and-print-llm-md "nonexistent-file.md"))))
  
  ;; Tests for validate-llm-md
  (test-case "validate-llm-md fails on non-existent file"
    (check-exn exn:fail? (λ () (validate-llm-md "nonexistent-file.md"))))

  ;; Tests for process-llm-md
  (test-case "process-llm-md fails on non-existent file"
    (check-exn exn:fail? (λ () (process-llm-md "nonexistent-file.md")))))

;; @section Examples of usage
;;
;; Modern command-based usage:
;;   llm-md parse file.md            Parse an LLM-MD file and print the AST
;;   llm-md evaluate file.md         Process an LLM-MD file with default behavior
;;   llm-md run file.md              Alias for 'evaluate'
;;   llm-md validate file.md         Check syntax without executing the file
;;   llm-md run file.md -o out.json  Process a file and save to JSON
;;   llm-md version                  Display version information
;;   llm-md update                   Update to the latest version
;;   llm-md help                     Show help information
;;
;; Legacy flag-based usage (maintained for compatibility):
;;   llm-md -p file.md               Parse an LLM-MD file (same as 'parse file.md')
;;   llm-md file.md                  Process a file (same as 'evaluate file.md')
;;   llm-md -v                       Display version information
;;   llm-md -u                       Update to the latest version
```

I've implemented the syntax validation command as requested. Here's what I did:

1. Created a new `validate-llm-md` function that:
   - Takes a file path and validates its syntax
   - Returns a boolean (#t if valid, #f if invalid)
   - Provides clear error messages for invalid syntax

2. Added the function to the `provide` contract-out list with the appropriate contract

3. Updated the command handling in the main module to:
   - Recognize "validate" as a valid command
   - Call the validate-llm-md function when that command is used
   - Return appropriate exit codes (0 for success, 1 for failure)

4. Updated the help message to:
   - Include information about the new validate command
   - Add an example of its usage

The implementation follows the Racket style guide with proper documentation, contract specification, and error handling consistent with the rest of the codebase.
