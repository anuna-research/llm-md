#lang racket

;; @title LLM-MD Command-Line Interface
;; @description Parser and evaluator for LLM-MD files
;; @author Anuna Research
;; @version 0.1.0-alpha

(define current-version "0.1.0-alpha.45")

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
         "./src/llms/wizard.rkt"
         "./src/llms/custom-providers.rkt"
         "./src/interpreter/utils.rkt"
         "./src/interpreter/evaluation.rkt"
         "./src/interpreter/context.rkt"
         "./src/interpreter/environment.rkt"
         "./src/interpreter/patch.rkt")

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
         #t)))))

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
  (define version-check-url "https://llm.md/version.json")

  (with-handlers ([exn:fail? (λ (e)
                               (unless silent?
                                 (printf "Failed to check for updates: ~a\n" (exn-message e)))
                               #f)])
    (define version-json
      (string->jsexpr (port->string (get-pure-port (string->url version-check-url)))))

    (define latest-version (hash-ref version-json 'version #f))

    (if (and latest-version (version<? current-version latest-version))
        (begin
          (unless silent?
            (printf "Update available: v~a (you have v~a)\n" latest-version current-version)
            (printf "Run: llm-md update\n"))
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

;; @function perform-update
;; @description Updates llm-md by running the official install script
;; @return [void?] Exits the program after update attempt
(define (perform-update)
  (displayln "Checking for updates...")
  (define update-available (check-for-updates #f)) ; Display version messages

  (unless update-available
    (exit 0)) ; No update needed, already informed by check-for-updates

  (displayln "Do you want to proceed with the update? (y/n)")
  (define proceed (read-line))
  (unless (or (string=? proceed "y") (string=? proceed "Y"))
    (displayln "Update cancelled.")
    (exit 0))

  (displayln "Proceeding with update...")
  (with-handlers ([exn:fail? (lambda (e)
                               (displayln (format "Update failed: ~a" (exn-message e)))
                               (displayln "You can manually update using:")
                               (displayln "   curl -fsSL https://llm.md/install.sh | bash")
                               (exit 1))])
    (define update-command "curl -fsSL https://llm.md/install.sh | bash")
    (displayln (format "Running: ~a" update-command))

    ;; Run the update command
    (define success (system update-command))

    (if success
        (displayln "Update completed successfully!")
        (begin
          (displayln "Update command failed. This might be due to permissions.")
          (displayln "Do you want to try again with sudo? (y/n)")
          (let ([response (read-line)])
            (when (or (string=? response "y") (string=? response "Y"))
              (displayln "Running: curl -fsSL https://llm.md/install.sh | sudo bash")
              (let ([sudo-success (system "curl -fsSL https://llm.md/install.sh | sudo bash")])
                (if sudo-success
                    (displayln "Update with sudo completed successfully!")
                    (displayln
                     "Update command with sudo also failed. You may need to update manually.")))))))
    (exit 0)))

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
                 ;; Handle content which might be a list with images
                 (define content (hash-ref msg 'content))
                 (define formatted-content (format-mixed-content content))
                 (format "\n\n### Assistant >>>\n\n~a\n\n### user >>>\n\n" formatted-content))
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
         (define env (make-environment))

         (printf "splice-content ~a \n\n\n" splice-content)

         ; Set the splice content in the environment if provided
         (when splice-content
           (printf "Setting input variable for {{@input}} replacement: ~a\n" splice-content)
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
  (displayln "  create    Wizard to generate a new llm-md file")
  (displayln "  create context   Generate context from directory structure")
  (displayln "  apply     Apply code changes from an assistant's response")
  (displayln "  revert    Revert code changes previously applied with 'apply'")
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
  (displayln "  echo 'hello world' | llm-md input.md   Splice 'hello world' into {{@input}}")
  (displayln "  llm-md input.md --splice hello-world.txt   Splice 'hello world' into {{@input}}")
  (displayln "  llm-md apply file.md              Apply changes from the conversation")
  (displayln "  llm-md revert file.md             Revert all changes from the conversation")
  (displayln "  llm-md revert file.md file.txt    Revert changes to a specific file")
  (displayln "  llm-md create context ./src/files   Generate context from directory structure")
  (displayln "")
  (displayln "For backward compatibility, flags like -p/--parse are still supported:")
  (displayln "  llm-md -p file.md                Same as 'parse file.md'"))

(module+ main
  (define command #f)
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
  (define use-fuzzy-patch? #f)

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
   [("--fuzzy-patch") "Use fuzzy patch matching for better line handling" (set! use-fuzzy-patch? #t)]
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
   [("--template")
    template-name
    "Template to use (basic, chat, coding, creative)"
    (set! template template-name)]
   [("--splice")
    splice-content
    "Content to splice into {{@input}} tags"
    (set! splice-content-value splice-content)]
   #:args args
   ;; Show help if requested
   (when help-requested?
     (show-usage)
     (exit 0))
   ;; Only check for piped stdin if no splice content provided
   (when (and (not splice-content-value))
     ;; Try to peek at stdin with a very short timeout
     (define has-input?
       (with-handlers ([exn:fail? (λ (e) #f)])
         (define result
           (sync/timeout 0.01
                         (thread (λ ()
                                   (define b (peek-byte (current-input-port)))
                                   (and b (not (eof-object? b)))))))
         (and result #t)))

     ;; If stdin has content, read it all
     (when has-input?
       (set! splice-content-value (port->string (current-input-port)))))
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
     [(and (pair? args)
           (member (car args)
                   '("parse" "evaluate" "run" "validate" "help" "create" "apply" "revert")))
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
        [(evaluate run)
         (process-llm-md input-file
                         output-file
                         (not no-append?)
                         provider
                         model
                         #:splice-content splice-content-value)]
        [(create)
         ;; Check if it's "create context" subcommand
         (if (and (>= (length args) 2) (equal? (cadr args) "context"))
             (if (>= (length args) 3)
                 ;; We have a directory path
                 (handle-create-context-command (caddr args))
                 ;; No directory path provided
                 (begin
                   (displayln "Error: Directory path required for 'create context' command")
                   (exit 1)))
             ;; Regular create command
             (begin
               (when model
                 (printf "Using model: ~a\n" model))
               (when template
                 (printf "Using template: ~a\n" template))
               (create-llm-md-file/interactive input-file #:template template)))]

        [(apply)
         (when use-fuzzy-patch?
           (fuzzy-patch? #t))
         (when input-file
           (apply-changes-from-conversation input-file))]
        [(revert)
         (when use-fuzzy-patch?
           (fuzzy-patch? #t))
         (if (and (> (length args) 1) (file-exists? (cadr args)))
             (revert-changes-from-conversation input-file (cadr args))
             (revert-changes-from-conversation input-file))]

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
