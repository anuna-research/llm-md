#lang racket

;; @title LLM-MD Command-Line Interface
;; @description Parser and evaluator for LLM-MD files
;; @author Anuna Research
;; @version 0.1.0-alpha

(require racket/cmdline
         racket/pretty
         racket/port
         racket/file
         racket/string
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
                       [format-assistant-response (-> conversation? string?)]))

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

(module+ main
  (define parse-only? #f)
  (define input-file #f)
  (define output-file #f)
  (define no-append? #f)
  (define debug-mode? #f)
  (define provider 'anthropic) ;; Default provider
  (define model #f)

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
   [("--model")
    model-name
    "Model to use (defaults to provider's default model)"
    (set! model model-name)]
   #:args ([file-arg #f])
   ;; If input file wasn't set with -i, use the positional argument
   (when (and (not input-file) file-arg)
     (set! input-file file-arg))
   ;; Ensure we have an input file
   (unless input-file
     (raise-user-error 'llm-md "Input file is required (-i/--input or as positional argument)"))
   ;; Process the file based on the specified mode
   (with-error-handling ;; Use our enhanced error handler
    (λ ()
      (if parse-only?
          (parse-and-print-llm-md input-file)
          (process-llm-md input-file output-file (not no-append?) provider model)))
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

  ;; Tests for process-llm-md
  (test-case "process-llm-md fails on non-existent file"
    (check-exn exn:fail? (λ () (process-llm-md "nonexistent-file.md")))))

;; @section Examples of usage
;;
;; Example 1: Parse an LLM-MD file and print the AST
;;   llm-md -p input.md
;;
;; Example 2: Process an LLM-MD file, print response, and append to input (default)
;;   llm-md -i input.md
;;   # or simply
;;   llm-md input.md
;;
;; Example 3: Process a file without appending the response
;;   llm-md input.md --no-append
;;
;; Example 4: Process a file, save output to JSON, and append to input (default)
;;   llm-md input.md -o output.json
