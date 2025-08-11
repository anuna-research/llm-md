#lang racket

;; @title LLM-MD Interpreter
;; @description An interpreter for the LLM-MD language that processes abstract syntax trees
;; and executes commands, manages variables, and handles agent interactions.

(require "types.rkt"
         "environment.rkt"
         "context.rkt"
         "agents.rkt"
         "commands.rkt"
         "utils.rkt"
         "../logging.rkt"
         "../tools/sandbox.rkt"
         "../parser/ast.rkt"
         "../parser/parser.rkt"
         racket/contract
         racket/match
         racket/string
         racket/pretty
         racket/exn
         "../tools/web-fetch.rkt")

;; Custom exception types for better error handling
(struct exn:llm-md exn:fail () #:transparent)
(struct exn:llm-md:parse exn:llm-md () #:transparent)
(struct exn:llm-md:interpret exn:llm-md () #:transparent)
(struct exn:llm-md:command exn:llm-md () #:transparent)
(struct exn:llm-md:agent exn:llm-md () #:transparent)
(struct exn:llm-md:io exn:llm-md () #:transparent)

;; Create error-raising helpers
(define (raise-llm-md-error type message [srcloc #f])
  (raise (type (format "LLM-MD error: ~a" message) (current-continuation-marks))))

(define (raise-parse-error message [srcloc #f])
  (raise-llm-md-error exn:llm-md:parse message))

(define (raise-interpret-error message [srcloc #f])
  (raise-llm-md-error exn:llm-md:interpret message))

(define (raise-command-error message [srcloc #f])
  (raise-llm-md-error exn:llm-md:command message))

(define (raise-agent-error message [srcloc #f])
  (raise-llm-md-error exn:llm-md:agent message))

(define (raise-io-error message [srcloc #f])
  (raise-llm-md-error exn:llm-md:io message))

;; Track error context for better error messages
(define current-error-context (make-parameter '()))

(define-syntax-rule (with-error-context context body ...)
  (parameterize ([current-error-context (cons context (current-error-context))])
    body ...))

;; Enhanced error handling macro
(define-syntax-rule (with-error-handling body default-value)
  (with-handlers ([(λ (e) (exn:llm-md? e))
                   (λ (e)
                     (log-error "~a~nError context: ~a" (exn-message e) (current-error-context))
                     default-value)]
                  [(λ (e) #t) (λ (e)
                                (log-error "Unexpected error: ~a~nContext: ~a"
                                           (exn-message e)
                                           (current-error-context))
                                default-value)])
    body))

;; Context-aware logging helpers
(define (log-with-context level message . args)
  (let* ([formatted-msg (apply format message args)]
         [context-str (if (empty? (current-error-context))
                          ""
                          (format " [Context: ~a]" (reverse (current-error-context))))]
         [full-msg (string-append formatted-msg context-str)])
    (case level
      [(debug) (log-debug full-msg)]
      [(info) (log-info full-msg)]
      [(warning) (log-warning full-msg)]
      [(error) (log-error full-msg)]
      [else (log-error full-msg)])))

(define (log-debug/ctx message . args)
  (apply log-with-context 'debug message args))

(define (log-info/ctx message . args)
  (apply log-with-context 'info message args))

(define (log-warning/ctx message . args)
  (apply log-with-context 'warning message args))

(define (log-error/ctx message . args)
  (apply log-with-context 'error message args))

(provide (contract-out
          ;; Main interface functions
          [interpret-file (->* (path-string?) (#:debug? boolean? #:profile? boolean?) any/c)]
          [interpret-string (->* (string?) (#:debug? boolean? #:profile? boolean?) any/c)]
          [interpret-content-list->string (-> (listof any/c) environment? string?)]
          ;; Core interpreter functions
          [interpret-llm-md (-> llm-md-file? any/c)]
          [interpret-message (-> message? environment? any/c)]
          [interpret-content-item (-> any/c environment? any/c)]
          [get-agent-role-from-spec (-> any/c string?)]
          ;; Initialization and shutdown
          [initialize-interpreter! (-> void?)]
          [shutdown-interpreter! (-> void?)]))

;; @function{interpret-content-list->string}
;; @description{Interprets a list of content items into a single string for agent chain input}
;; @param[content-items-ast]{(listof any/c)} List of content items to interpret
;; @param[env]{environment?} The environment for variable lookup and interpretation
;; @returns{string?} A single string with content items joined by newlines
;; @note{Handles errors gracefully by logging and including error messages in output}
(define (interpret-content-list->string content-items-ast env)
  (with-handlers ([exn:fail? (lambda (e)
                               (let ([error-msg (exn->string e)])
                                 (log-error "Error interpreting content list: ~a" error-msg)
                                 (format "Error interpreting content: ~a" error-msg)))])
    (log-debug "Interpreting ~a content items for agent chain input" (length content-items-ast))
    (string-join
     (map (lambda (item)
            (with-handlers ([exn:fail? (lambda (e)
                                         (let ([error-msg (exn->string e)])
                                           (log-warning "Error interpreting content item: ~a"
                                                        error-msg)
                                           (format "[Error: ~a]" error-msg)))])
              (let ([res (interpret-content-item item env)])
                ;; Ensure the result is a string, format if not (e.g., if a command returns a number)
                (if (string? res)
                    res
                    (format "~s" res)))))
          content-items-ast)
     "\n")))

;; Agent role from its AST specification
(define (get-agent-role-from-spec agent-spec)
  (match agent-spec
    [(agent-chain elements)
     (if (pair? (flatten elements))
         (get-agent-role-from-spec (agent-element-agent (car (flatten elements))))
         "user")]
    [(agent-loop-chain head body constraints) (get-agent-role-from-spec (agent-element-agent head))]
    [(agent id-struct) (agent-id-name (agent-identifier agent-spec))]
    [(node-reference id-struct)
     (string-append "@" (agent-id-name (node-reference-identifier agent-spec)))]
    ;; If the agent-spec is a string itself (e.g. "PlannerAgent" or "urn:...")
    [(? string? s) s]
    [else "assistant"]))

;; @function interpret-llm-md
;; @description Main interpreter function for LLM-MD files
;; @param ast The AST of the LLM-MD file
;; @return The result of interpretation
(define (interpret-llm-md ast)
  (with-error-context
   "interpret-llm-md"
   (log-debug/ctx "Starting interpretation of LLM-MD file")
   (unless (llm-md-file? ast)
     (raise-interpret-error (format "Invalid AST structure: expected llm-md-file, got: ~a" ast)))
   (define global-env (make-environment))
   (with-new-context "global"
                     (λ ()
                       (for/fold ([results '()])
                                 ([msg (llm-md-file-messages ast)]
                                  [index (in-naturals)])
                         (with-error-context (format "message[~a]" index)
                                             (with-error-handling
                                              (let ([result (interpret-message msg global-env)])
                                                (cons result results))
                                              (begin
                                                (log-warning/ctx "Skipping message due to error")
                                                results))))))))

;; @function interpret-message
;; @description Interprets a single message in the LLM-MD file
;; @param msg The message to interpret
;; @param env The current environment
;; @return The result of message interpretation
(define (interpret-message msg env)
  (log-debug "Starting message interpretation")
  (match msg
    [(agent-message chain content)
     (log-debug "Interpreting agent message with ~a content items" (length content))
     (let ([content-result (for/fold ([results '()])
                                     ([item content]
                                      [index (in-naturals)])
                             (let ([result (interpret-content-item item env)])
                               (cons result results)))])
       (log-info "Successfully interpreted agent message with ~a results" (length content-result))
       (list chain (reverse content-result)))]

    [(context-message data)
     (log-debug "Interpreting context message with TOML data")
     (unless (hash? data)
       (raise-interpret-error (format "Invalid context data: expected hash, got ~a"
                                      (if (struct? data)
                                          (object-name data)
                                          data))))
     (log-info "Processing ~a variables from TOML data" (hash-count data))
     (let ([successful-vars 0]
           [failed-vars 0])
       (for ([(key value) (in-hash data)])
         (format "variable:~a" key)
         (begin
           (let ([key-str (if (symbol? key)
                              (symbol->string key)
                              key)])
             (log-debug "Setting variable ~a = ~a" key-str value)
             (set-variable! key-str value env)
             (set! successful-vars (add1 successful-vars))))
         (begin
           (log-error "Failed to set variable ~a with value ~a" key value)
           (set! failed-vars (add1 failed-vars))))
       (log-info "Context processing complete: ~a successful, ~a failed" successful-vars failed-vars)
       (when (> failed-vars 0)
         (log-warning "Some variables failed to set"))
       data)]

    [_
     (let ([msg-type (cond
                       [(struct? msg) (object-name msg)]
                       [(list? msg) "list"]
                       [(string? msg) "string"]
                       [else (format "~a" msg)])])
       (log-error "Invalid message structure: type=~a, value=~a" msg-type msg)
       (raise-interpret-error
        (format "Invalid message structure: expected agent-message or context-message, got ~a"
                msg-type)))]))

;; @function interpret-content-item
;; @description Interprets a content item in a message
;; @param item The content item to interpret
;; @param env The current environment
;; @return The interpreted content
(define (interpret-content-item item env)
  (log-debug "interpret item")
  (match item
    [(text-content text) text]
    [(string-text text) text]

    [(link text
           url
           title)
     (with-error-context (format "link:~a" url)
                         (with-error-handling
                          (process-link text url title env)
                          (begin
                            (log-warning/ctx "Error processing link - using simplified version")
                            `(link (@ (text ,text)
                                      (url ,url)
                                      ,@(if title
                                            `((title ,title))
                                            '()))))))]

    [(image alt url title)
     (with-error-context
      "image"
      ;; Ensure URL is properly resolved
      (define resolved-url
        (with-error-handling
         (cond
           [(string? url) url]
           [(variable? url)
            (with-error-context (format "variable:~a" (variable-id url))
                                (define var-value
                                  (with-error-handling (lookup-variable (variable-id url) env)
                                                       (begin
                                                         (log-warning/ctx "Variable lookup failed: ~a"
                                                                          (variable-id url))
                                                         "unknown-variable")))
                                (if (string? var-value)
                                    var-value
                                    (format "~a" var-value)))]
           [(llm-md-command? url)
            (with-error-context
             "command-in-url"
             (define cmd-result
               (with-error-handling (interpret-command (llm-md-command-content url)
                                                       (llm-md-command-force-modifier? url)
                                                       env)
                                    (begin
                                      (log-warning/ctx "Command execution failed in URL")
                                      "command-failed")))
             (if (string? cmd-result)
                 cmd-result
                 (format "~a" cmd-result)))]
           [else (format "~a" url)])
         (begin
           (log-warning/ctx "URL resolution failed - using placeholder")
           "url-resolution-failed")))
      `(image ((alt ,alt) (url ,resolved-url)
                          ,@(if title
                                `((title ,title))
                                '()))))]

    [(llm-md-command force? content)
     (with-error-context (format "command:~a" content)
                         (log-debug/ctx "Interpreting command: ~a (force: ~a)" content force?)
                         (with-error-handling
                          (let ([result (interpret-command content force? env)])
                            (log-debug/ctx "Command result: ~a"
                                           (if (string? result)
                                               (if (> (string-length result) 100)
                                                   (format "~a... (truncated, ~a chars)"
                                                           (substring result 0 100)
                                                           (string-length result))
                                                   result)
                                               result))
                            result)
                          (begin
                            (log-error/ctx "Command execution failed")
                            "command-execution-failed")))]

    [(comment text) (void)] ; Comments are ignored
    [(escaped-text text) text]
    [(newline-content) "\n"]

    [(variable var-id)
     (with-error-context (format "variable:~a" var-id)
                         (with-error-handling (lookup-variable var-id env)
                                              (begin
                                                (log-warning/ctx "Variable lookup failed: ~a" var-id)
                                                "unknown-variable")))]

    [(? pair?)
     (for/list ([x item])
       (with-error-handling (interpret-content-item x env)
                            (begin
                              (log-warning/ctx "Failed to interpret list item - skipping")
                              #f)))]

    [_ (raise-interpret-error (format "Invalid content item: ~a" item))]))

;; @function interpret-file
;; @description Interprets an LLM-MD file from disk
;; @param path The path to the file
;; @param debug? Optional flag to enable debug output
;; @param profile? Optional flag to enable profiling
;; @return The result of interpretation
(define (interpret-file path #:debug? [debug? #f] #:profile? [profile? #f])
  (with-error-context
   (format "file:~a" path)
   (unless (path-string? path)
     (raise-io-error (format "Invalid path: ~a" path)))
   (unless (sandboxed-file-exists? path)
     (raise-io-error (format "File does not exist: ~a" path)))
   (parameterize ([enable-debug-output? debug?]
                  [enable-profiling? profile?])
     (with-profiling
      'total-interpretation
      (with-error-handling
       (λ ()
         (let-values ([(ast start end)
                       (with-handlers ([(λ (e) #t) (λ (e)
                                                     (raise-parse-error
                                                      (format "Failed to parse file ~a: ~a"
                                                              path
                                                              (exn-message e))))])
                         (with-input-from-file path (λ () (parse-llm-md (current-input-port)))))])
           (log-debug/ctx "Parsed AST from file: ~a" path)
           (when debug?
             (pretty-print-ast ast))

           (define result (interpret-llm-md ast))

           (when profile?
             (print-profile-report))

           result))
       (begin
         (log-error/ctx "Fatal error during file interpretation")
         #f))))))

;; @function interpret-string
;; @description Interprets an LLM-MD string
;; @param str The input string to interpret
;; @param debug? Optional flag to enable debug output
;; @param profile? Optional flag to enable profiling
;; @return The result of interpretation
(define (interpret-string str #:debug? [debug? #f] #:profile? [profile? #f])
  (with-error-context
   "string-input"
   (unless (string? str)
     (raise-io-error "Input must be a string"))
   (parameterize ([enable-debug-output? debug?]
                  [enable-profiling? profile?])
     (with-profiling
      'total-interpretation
      (with-error-handling
       (λ ()
         (let-values ([(ast start-pos end-pos)
                       (with-handlers ([(λ (e) #t) (λ (e)
                                                     (raise-parse-error
                                                      (format "Failed to parse input string: ~a"
                                                              (exn-message e))))])
                         (with-input-from-string str (λ () (parse-llm-md (current-input-port)))))])
           (log-debug/ctx "Parsed AST from string")
           (when debug?
             (pretty-print-ast ast))

           (define result (interpret-llm-md ast))

           (when profile?
             (print-profile-report))

           result))
       (begin
         (log-error/ctx "Fatal error during string interpretation")
         #f))))))


;; @function process-link
;; @description Processes a link and optionally fetches its content
;; @param text Link text
;; @param url Link URL
;; @param title Optional link title
;; @param env Current environment
;; @return Processed link structure
(define (process-link text url title env)
  (with-error-context
   (format "process-link:~a" url)
   ;; Simplify the fetch-urls lookup to avoid potential error handling loops
   (define fetch-urls-value (lookup-variable/default "fetch-urls" env #f))
   (log-debug/ctx "fetch-urls value: ~a" fetch-urls-value)
   ;; Only include URL content if fetching is explicitly enabled
   (if (and fetch-urls-value
            (not (equal? fetch-urls-value #f))
            (not (equal? fetch-urls-value "false"))
            (not (equal? fetch-urls-value 0))
            (string? url)
            (or (string-prefix? url "http://") (string-prefix? url "https://")))

       ;; Fetching is enabled - try to get content
       (let ([url-content (with-error-handling (fetch-url-content url)
                                               (begin
                                                 (log-warning/ctx "Failed to fetch URL content")
                                                 #f))])
         (log-debug/ctx "URL content fetched: ~a bytes"
                        (if (string? url-content)
                            (string-length url-content)
                            "N/A"))
         `(link (@ (text ,text)
                   (url ,url)
                   ,@(if title
                         `((title ,title))
                         '())
                   ,@(if url-content
                         `((content ,url-content))
                         '()))))

       ;; Fetching is disabled - skip content entirely
       (begin
         (log-debug/ctx "URL fetching disabled or invalid URL")
         `(link (@ (text ,text)
                   (url ,url)
                   ,@(if title
                         `((title ,title))
                         '())))))))

;; @function initialize-interpreter!
;; @description Initializes the interpreter
(define (initialize-interpreter!)
  (with-error-context "initialization"
                      (log-info/ctx "Initializing interpreter")
                      (with-error-handling
                       (begin
                         (clear-caches!)
                         (cleanup-agent-states!))
                       (log-warning/ctx "Failed to initialize interpreter properly"))))

;; @function shutdown-interpreter!
;; @description Performs cleanup when shutting down the interpreter
(define (shutdown-interpreter!)
  (with-error-context "shutdown"
                      (log-info/ctx "Shutting down interpreter")
                      (with-error-handling
                       (begin
                         (clear-caches!)
                         (cleanup-agent-states!))
                       (log-warning/ctx "Failed to shutdown interpreter properly"))))

;; Register cleanup with plumber
(define interpreter-plumber (make-plumber))
(define plumber-f (plumber-add-flush! interpreter-plumber (λ (p) (shutdown-interpreter!))))

(module+ test
  (require rackunit)

  (test-case "Basic String Interpretation"
    (define input "### User >>> Assistant\nHello, world!")
    (check-not-exn (λ () (interpret-string input)))

    (check-exn exn:fail? (λ () (interpret-string 42))))

  (test-case "Content Item Interpretation"
    (define env (make-environment))

    (set-variable! "fetch-urls" #f env)

    (check-equal? (interpret-content-item (text-content "hello") env) "hello")

    (check-equal? (interpret-content-item (link "text"
                                                "url"
                                                "title")
                                          env)
                  '(link (@ (text "text") (url "url") (title "title"))))

    (check-equal? (interpret-content-item (image "alt" "url" "title") env)
                  '(image ((alt "alt") (url "url") (title "title"))))

    (check-equal? (interpret-content-item (newline-content) env) "\n"))

  (test-case "Message Interpretation"
    (define env (make-environment))
    (define msg
      (agent-message (agent-chain (list (agent-element (agent (agent-id "User")) #f #f)))
                     (list (text-content "Hello"))))

    (check-not-exn (λ () (interpret-message msg env))))

  (test-case "Custom Error Types"
    (check-exn exn:llm-md:interpret? (λ () (raise-interpret-error "Test interpret error")))

    (check-exn exn:llm-md:parse? (λ () (raise-parse-error "Test parse error")))

    (check-exn exn:llm-md:io? (λ () (raise-io-error "Test IO error"))))

  (test-case "Debug and Profile Options"
    (define input "### User >>> Assistant\nTest message")

    (check-not-exn (λ () (interpret-string input #:debug? #t)))

    (check-not-exn (λ () (interpret-string input #:profile? #t))))

  (test-case "Initialization and Shutdown"
    (check-not-exn (λ ()
                     (initialize-interpreter!)
                     (shutdown-interpreter!))))

  ;; Additional comprehensive tests for interpreter functionality

  (test-case "Error Context Management"
    ;; Test error context tracking
    (parameterize ([current-error-context '()])
      (check-equal? (current-error-context) '())

      (with-error-context "test-context"
                          (check-equal? (current-error-context) '("test-context"))
                          (with-error-context "nested-context"
                                              (check-equal? (current-error-context)
                                                            '("nested-context" "test-context"))))

      (check-equal? (current-error-context) '())))

  (test-case "Error Handling Macro"
    ;; Test with-error-handling macro
    (define result1
      (with-error-handling (begin
                             (raise-interpret-error "test error")
                             "should not reach this")
                           "default value"))
    (check-equal? result1 "default value")

    ;; Test successful execution
    (define result2 (with-error-handling "success value" "default value"))
    (check-equal? result2 "success value"))

  (test-case "Context-aware Logging"
    ;; Test logging functions don't throw exceptions
    (parameterize ([current-error-context '("test-context")])
      (check-not-exn (λ () (log-debug/ctx "Debug message")))
      (check-not-exn (λ () (log-info/ctx "Info message")))
      (check-not-exn (λ () (log-warning/ctx "Warning message")))
      (check-not-exn (λ () (log-error/ctx "Error message")))))

  (test-case "Custom Exception Types"
    ;; Test all custom exception types
    (check-exn exn:llm-md? (λ () (raise-interpret-error "test")))
    (check-exn exn:llm-md:interpret? (λ () (raise-interpret-error "test")))

    (check-exn exn:llm-md? (λ () (raise-parse-error "test")))
    (check-exn exn:llm-md:parse? (λ () (raise-parse-error "test")))

    (check-exn exn:llm-md? (λ () (raise-command-error "test")))
    (check-exn exn:llm-md:command? (λ () (raise-command-error "test")))

    (check-exn exn:llm-md? (λ () (raise-agent-error "test")))
    (check-exn exn:llm-md:agent? (λ () (raise-agent-error "test")))

    (check-exn exn:llm-md? (λ () (raise-io-error "test")))
    (check-exn exn:llm-md:io? (λ () (raise-io-error "test"))))

  (test-case "Content Item Interpretation - Extended"
    (define env (make-environment))
    (set-variable! "fetch-urls" #f env)

    ;; Test escaped text
    (define escaped (escaped-text "escaped content"))
    (check-equal? (interpret-content-item escaped env) "escaped content")

    ;; Test variable reference
    (set-variable! "test-var" "test value" env)
    (define var-ref (variable "test-var"))
    (check-equal? (interpret-content-item var-ref env) "test value")

    ;; Test image without title
    (define img-no-title (image "alt text" "image.jpg" #f))
    (define img-result (interpret-content-item img-no-title env))
    (check-true (list? img-result))
    (check-equal? (car img-result) 'image))

  (test-case "Link Processing"
    (define env (make-environment))
    (set-variable! "fetch-urls" #f env)

    ;; Test link without title
    (define link-no-title
      (link "text"
            "http://example.com"
            #f))
    (define link-result (interpret-content-item link-no-title env))
    (check-true (list? link-result))
    (check-equal? (car link-result) 'link)

    ;; Test that result contains expected attributes
    (define attrs (cdr (cadr link-result))) ; Skip the '@ symbol
    (check-true (if (assoc 'text attrs) #t #f))
    (check-true (if (assoc 'url attrs) #t #f)))

  (test-case "String Interpretation - Error Cases"
    ;; Test invalid input types
    (check-exn exn:fail? (λ () (interpret-string #f)))
    (check-exn exn:fail? (λ () (interpret-string '())))
    (check-exn exn:fail? (λ () (interpret-string 123)))

    ;; Test empty string
    (check-not-exn (λ () (interpret-string ""))))

  (test-case "Environment Integration"
    (define env (make-environment))

    ;; Test basic variable operations
    (check-not-exn (λ () (set-variable! "test" "value" env)))
    (check-equal? (lookup-variable "test" env) "value")

    ;; Test variable in content interpretation
    (set-variable! "greeting" "Hello World" env)
    (define var-content (variable "greeting"))
    (check-equal? (interpret-content-item var-content env) "Hello World"))

  (test-case "Message Processing with Different Agent Types"
    (define env (make-environment))

    ;; Test context message with TOML data
    (define ctx-msg (context-message (make-hash '((test . "value")))))
    (check-not-exn (λ () (interpret-message ctx-msg env))))

  (test-case "Complex Content Processing"
    (define env (make-environment))
    (set-variable! "fetch-urls" #f env)

    ;; Test mixed content list
    (define mixed-content (list (text-content "Hello ") (variable "name") (text-content "!")))

    (set-variable! "name" "World" env)

    ;; Process each item
    (define results (map (λ (item) (interpret-content-item item env)) mixed-content))

    (check-equal? results '("Hello " "World" "!")))

  (test-case "File Interpretation - Error Handling"
    ;; Test with non-existent file
    (check-exn exn:fail? (λ () (interpret-file "/nonexistent/file.md")))

    ;; Test with invalid file type
    (check-exn exn:fail? (λ () (interpret-file 42))))

  (test-case "Profiling and Debug Options"
    ;; Test that debug and profile options don't break normal operation
    (define test-input "### user >>>\nTest message")

    (check-not-exn (λ () (interpret-string test-input #:debug? #t #:profile? #f)))

    (check-not-exn (λ () (interpret-string test-input #:debug? #f #:profile? #t)))

    (check-not-exn (λ () (interpret-string test-input #:debug? #t #:profile? #t))))

  (test-case "Plumber Integration"
    ;; Test that plumber is properly set up
    (check-true (plumber? interpreter-plumber))
    (check-not-exn (λ () (plumber-flush-all interpreter-plumber))))

  ;; Additional comprehensive tests for better coverage

  (test-case "Agent Role Extraction - Complex Cases"
    ;; Test agent-chain with empty elements
    (define empty-chain (agent-chain '()))
    (check-equal? (get-agent-role-from-spec empty-chain) "user")

    ;; Test agent-loop-chain
    (define head-agent (agent-element (agent (agent-id "TestAgent")) #f #f))
    (define loop-chain (agent-loop-chain head-agent '() (hash)))
    (check-equal? (get-agent-role-from-spec loop-chain) "TestAgent")

    ;; Test node-reference
    (define node-ref (node-reference (agent-id "NodeAgent")))
    (check-equal? (get-agent-role-from-spec node-ref) "@NodeAgent")

    ;; Test string input
    (check-equal? (get-agent-role-from-spec "PlannerAgent") "PlannerAgent")
    (check-equal? (get-agent-role-from-spec "urn:example:agent") "urn:example:agent")

    ;; Test fallback case
    (check-equal? (get-agent-role-from-spec 42) "assistant"))

  (test-case "Content List Processing - Error Handling"
    (define env (make-environment))

    ;; Test with items that cause errors during interpretation
    (define problematic-content
      (list (text-content "Hello")
            (variable "nonexistent-var")
            (text-content "World")))

    ;; Should handle errors gracefully and include error messages
    (define result (interpret-content-list->string problematic-content env))
    (check-true (string? result))
    (check-true (string-contains? result "Hello"))
    (check-true (string-contains? result "World")))

  (test-case "Image Content - Advanced Scenarios"
    (define env (make-environment))
    (set-variable! "image-url" "https://example.com/image.png" env)
    (set-variable! "non-string-value" 42 env)

    ;; Test image with variable URL
    (define img-with-var (image "alt text" (variable "image-url") "title"))
    (define img-result (interpret-content-item img-with-var env))
    (check-true (list? img-result))
    (check-equal? (car img-result) 'image)

    ;; Test image with non-string variable value
    (define img-with-num-var (image "alt" (variable "non-string-value") #f))
    (define img-num-result (interpret-content-item img-with-num-var env))
    (check-true (list? img-num-result))

    ;; Test image with command in URL
    (define cmd-url (llm-md-command #f (shell-command #f "echo test-url")))
    (define img-with-cmd (image "alt" cmd-url #f))
    (check-not-exn (λ () (interpret-content-item img-with-cmd env))))

  (test-case "Link Processing - URL Fetching"
    (define env (make-environment))

    ;; Test with fetch-urls disabled (safer, avoids network calls)
    (set-variable! "fetch-urls" #f env)
    (define link-no-fetch (link "Example" "https://example.com" "Test Link"))
    (check-not-exn (λ () (interpret-content-item link-no-fetch env)))

    ;; Test with various fetch-urls values (all disabled to avoid network hangs)
    (set-variable! "fetch-urls" "false" env)
    (check-not-exn (λ () (interpret-content-item link-no-fetch env)))

    (set-variable! "fetch-urls" 0 env)
    (check-not-exn (λ () (interpret-content-item link-no-fetch env)))

    ;; Test with non-HTTP URL when fetching is disabled
    (define local-link (link "Local" "file:///path/to/file" #f))
    (check-not-exn (λ () (interpret-content-item local-link env))))

  (test-case "Command Processing in Content"
    (define env (make-environment))

    ;; Test successful command
    (define cmd-content (llm-md-command #f (shell-command #f "echo hello")))
    (check-not-exn (λ () (interpret-content-item cmd-content env)))

    ;; Test forced command
    (define forced-cmd (llm-md-command #t (shell-command #f "echo forced")))
    (check-not-exn (λ () (interpret-content-item forced-cmd env)))

    ;; Test command that might fail
    (define failing-cmd (llm-md-command #f (shell-command #f "nonexistent-command-xyz")))
    (check-not-exn (λ () (interpret-content-item failing-cmd env))))

  (test-case "Comment and Special Content"
    (define env (make-environment))

    ;; Test comment (should return void)
    (define comment-content (comment "This is a comment"))
    (check-equal? (interpret-content-item comment-content env) (void))

    ;; Test string-text vs text-content
    (define str-text (string-text "string text"))
    (check-equal? (interpret-content-item str-text env) "string text")

    ;; Test newline content
    (define nl (newline-content))
    (check-equal? (interpret-content-item nl env) "\n"))

  (test-case "Context Message - Advanced Scenarios"
    (define env (make-environment))

    ;; Test context message with various data types
    (define complex-hash (make-hash))
    (hash-set! complex-hash 'string-key "string-value")
    (hash-set! complex-hash 'number-key 42)
    (hash-set! complex-hash 'boolean-key #t)
    (hash-set! complex-hash 'list-key '(1 2 3))

    (define complex-ctx (context-message complex-hash))
    (check-not-exn (λ () (interpret-message complex-ctx env)))

    ;; Verify variables were set
    (check-equal? (lookup-variable "string-key" env) "string-value")
    (check-equal? (lookup-variable "number-key" env) 42)

    ;; Test with symbol keys
    (define symbol-hash (make-hash))
    (hash-set! symbol-hash 'sym-key "symbol-value")
    (define symbol-ctx (context-message symbol-hash))
    (check-not-exn (λ () (interpret-message symbol-ctx env)))
    (check-equal? (lookup-variable "sym-key" env) "symbol-value"))

  (test-case "Invalid Message Types"
    (define env (make-environment))

    ;; Test invalid message types
    (check-exn exn:fail? (λ () (interpret-message "invalid" env)))
    (check-exn exn:fail? (λ () (interpret-message '(invalid message) env)))
    (check-exn exn:fail? (λ () (interpret-message 42 env)))
    (check-exn exn:fail? (λ () (interpret-message #f env))))

  (test-case "Context Message - Invalid Data"
    (define env (make-environment))

    ;; Test context message with non-hash data
    (check-exn exn:fail? (λ () (interpret-message (context-message "not-a-hash") env)))
    (check-exn exn:fail? (λ () (interpret-message (context-message '()) env)))
    (check-exn exn:fail? (λ () (interpret-message (context-message 42) env))))

  (test-case "Error Recovery - Partial Failures"
    ;; Test that partial failures don't crash the entire interpretation
    (define input "### User >>> Assistant\nValid content\n$nonexistent_var\nMore valid content")
    (check-not-exn (λ () (interpret-string input)))))

(module+ main
  (initialize-interpreter!)
  (command-line
   #:program "llm-md-interpreter"
   #:once-each [("-d" "--debug") "Enable debug output" (enable-debug-output? #t)]
   [("-p" "--profile") "Enable profiling" (enable-profiling? #t)]
   #:args (filename)
   (interpret-file filename #:debug? (enable-debug-output?) #:profile? (enable-profiling?))
   (shutdown-interpreter!)))
