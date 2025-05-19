### context >>>
lang = "llm-md"
system = "You are an expert racket lang developer."
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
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
context = "llm-md/corpus/context.md"
root-dir = "../"

### user >>>

Follow our racket guide;

{{@racket-guide}}

improve the error handling and logging in;

{{@src.interpreter.interpreter}}


### Assistant >>>

```thinking

I need to improve the error handling and logging in the interpreter.rkt file. Let's examine what's currently present and identify opportunities for improvement:

Current Error Handling Approach:
1. Some functions have basic error handling using `error` calls
2. There's a `with-error-handling` procedure used in `interpret-file` and `interpret-string`
3. Some functions like `interpret-content-item` use `with-handlers` to catch exceptions

Opportunities for Improvement:

1. **Structured Error Types**: Create specialized exception types for different categories of errors
2. **Consistent Error Handling**: Implement a more consistent approach across all functions
3. **Better Error Messages**: Include more context in error messages
4. **Error Recovery**: Where possible, provide graceful recovery from errors
5. **Comprehensive Logging**: Enhance logging to include more context, severity levels, and error details
6. **Error Aggregation**: Track multiple errors in a single run
7. **Context-Aware Errors**: Include information about where in the file/string the error occurred
8. **Debugging Support**: Add more diagnostic information for debugging

Let's implement these improvements:

1. First, I'll define structured exception types
2. Then enhance the error handling in key functions
3. Improve the logging throughout the code
4. Add a global error tracking mechanism
5. Enhance the `with-error-handling` macro

Let's start:

```racket
;; Define specialized exception types
(struct exn:llm-md:base exn () #:transparent)
(struct exn:llm-md:parse exn:llm-md:base () #:transparent)
(struct exn:llm-md:interpret exn:llm-md:base () #:transparent)
(struct exn:llm-md:command exn:llm-md:base () #:transparent)
(struct exn:llm-md:agent exn:llm-md:base () #:transparent)
(struct exn:llm-md:environment exn:llm-md:base () #:transparent)
(struct exn:llm-md:io exn:llm-md:base () #:transparent)

;; Create error raising functions for each type
(define (raise-llm-md-error type message #:continuation [cont #f])
  (raise
   (type (format "LLM-MD error: ~a" message)
         (current-continuation-marks)
         cont)))

(define (raise-parse-error message #:continuation [cont #f])
  (raise-llm-md-error exn:llm-md:parse message #:continuation cont))

(define (raise-interpret-error message #:continuation [cont #f])
  (raise-llm-md-error exn:llm-md:interpret message #:continuation cont))

(define (raise-command-error message #:continuation [cont #f])
  (raise-llm-md-error exn:llm-md:command message #:continuation cont))

(define (raise-agent-error message #:continuation [cont #f])
  (raise-llm-md-error exn:llm-md:agent message #:continuation cont))

(define (raise-environment-error message #:continuation [cont #f])
  (raise-llm-md-error exn:llm-md:environment message #:continuation cont))

(define (raise-io-error message #:continuation [cont #f])
  (raise-llm-md-error exn:llm-md:io message #:continuation cont))

;; Enhanced error context tracking
(define current-error-context (make-parameter '()))

(define-syntax-rule (with-error-context context body ...)
  (parameterize ([current-error-context 
                  (cons context (current-error-context))])
    body ...))

;; Improved error handling macro
(define-syntax-rule (with-error-handling body default-value)
  (with-handlers 
      ([(λ (e) (exn:llm-md:base? e))
        (λ (e)
          (log-error "~a~nContext: ~a" 
                     (exn-message e)
                     (current-error-context))
          default-value)]
       [(λ (e) #t)
        (λ (e)
          (log-error "Unexpected error: ~a~nContext: ~a" 
                     (exn-message e)
                     (current-error-context))
          default-value)])
    body))

;; Enhanced logging
(define (log-with-context level message . args)
  (let* ([formatted-msg (apply format message args)]
         [context-str (if (empty? (current-error-context))
                        ""
                        (format " [Context: ~a]" (current-error-context)))]
         [full-msg (string-append formatted-msg context-str)])
    (case level
      [(debug) (log-debug full-msg)]
      [(info) (log-info full-msg)]
      [(warning) (log-warning full-msg)]
      [(error) (log-error full-msg)]
      [(fatal) (log-fatal full-msg)])))

(define (log-debug/ctx message . args)
  (apply log-with-context 'debug message args))

(define (log-info/ctx message . args)
  (apply log-with-context 'info message args))

(define (log-warning/ctx message . args)
  (apply log-with-context 'warning message args))

(define (log-error/ctx message . args)
  (apply log-with-context 'error message args))

(define (log-fatal/ctx message . args)
  (apply log-with-context 'fatal message args))

;; Error collection for aggregating multiple errors
(define-values (error-collector-ctx error-collector-handler)
  (let ([errors null])
    (values 
      (λ () errors)
      (λ (e) (set! errors (cons e errors))))))

(define-syntax-rule (with-error-collection body)
  (let ([original-errors (error-collector-ctx)])
    (set! errors null)
    (let ([result (with-handlers ([(λ (e) #t) 
                                  (λ (e) 
                                    (error-collector-handler e)
                                    (void))])
                   body)])
      (values result (reverse (error-collector-ctx))))))
```

Now, let's update the key functions in the interpreter.rkt file:

1. First, update the `interpret-llm-md` function:

```racket
(define (interpret-llm-md ast)
  (with-error-context "interpret-llm-md"
    (log-debug/ctx "Starting interpretation of LLM-MD file")
    (unless (llm-md-file? ast)
      (raise-interpret-error 
       (format "Invalid AST structure: ~a" ast)))

    (define global-env (make-environment))
    (with-new-context "global"
      (λ ()
        (for/list ([msg (llm-md-file-messages ast)])
          (with-error-handling
           (interpret-message msg global-env)
           (begin
             (log-warning/ctx "Skipping message due to error")
             null)))))))
```

2. Update the `interpret-message` function:

```racket
(define (interpret-message msg env)
  (with-error-context (format "message: ~a" 
                             (cond
                               [(agent-message? msg) "agent-message"]
                               [(context-message? msg) "context-message"]
                               [else (format "unknown:~a" msg)]))
    (match msg
      [(agent-message chain content)
       (log-debug/ctx "Interpreting agent message")
       (log-debug/ctx "Agent chain: ~a" chain)
       (log-debug/ctx "Content: ~a" content)

       (define agent-result
         (with-error-handling
          (begin
            (log-debug/ctx "Interpreting agent chain...")
            (let ([result (interpret-agent-chain chain env)])
              (log-debug/ctx "Agent chain result: ~a" result)
              result))
          (begin
            (log-error/ctx "Failed to interpret agent chain")
            #f)))

       (define content-result
         (begin
           (log-debug/ctx "Interpreting content items...")
           (for/list ([item content])
             (log-debug/ctx "Interpreting item: ~a" item)
             (with-error-handling
              (let ([result (interpret-content-item item env)])
                (log-debug/ctx "Item result: ~a" result)
                result)
              (begin
                (log-warning/ctx "Failed to interpret content item - skipping")
                #f)))))

       (log-debug/ctx "Completed message interpretation")
       (list agent-result content-result)]

      [(context-message data)
       (log-debug/ctx "Interpreting context message with TOML data")
       (log-debug/ctx "Setting variables from TOML data: ~a" data)
       (for ([(key value) (in-hash data)])
         (with-error-handling
          (begin
            (log-debug/ctx "Setting ~a = ~a" key value)
            (set-variable! (if (symbol? key)
                             (symbol->string key)
                             key)
                         value
                         env))
          (log-warning/ctx "Failed to set variable ~a" key)))
       data]

      [_ (raise-interpret-error 
          (format "Invalid message structure: ~a" msg))])))
```

3. Update the `interpret-content-item` function:

```racket
(define (interpret-content-item item env)
  (with-error-context (format "content-item: ~a" 
                             (cond
                               [(text-content? item) "text"]
                               [(link? item) "link"]
                               [(image? item) "image"]
                               [(llm-md-command? item) "command"]
                               [(comment? item) "comment"]
                               [(newline-content? item) "newline"]
                               [else (format "unknown:~a" item)]))
    (with-handlers ([exn:fail? (λ (e)
                               (log-error/ctx "Error interpreting content item: ~a"
                                           (exn-message e))
                               (raise-interpret-error 
                                (format "Failed to interpret content item: ~a"
                                        (exn-message e))))])
      (match item
        [(text-content text) text]
        [(string-text text) text]
        
        [(link text
               url
               title)
         (with-error-handling
          (process-link text url title env)
          (begin
            (log-warning/ctx "Error processing link - using simplified version")
            `(link (@ (text ,text) (url ,url) 
                    ,@(if title `((title ,title)) '())))))]
        
        [(image alt url title)
         ;; Ensure URL is properly resolved
         (define resolved-url
           (with-error-handling
            (cond
              [(string? url) url]
              [(variable? url)
               (define var-value 
                 (with-error-handling
                  (lookup-variable (variable-id url) env)
                  (begin
                    (log-warning/ctx "Variable lookup failed: ~a" (variable-id url))
                    "unknown")))
               (if (string? var-value)
                   var-value
                   (format "~a" var-value))]
              [(llm-md-command? url)
               (define cmd-result
                 (with-error-handling
                  (interpret-command 
                   (llm-md-command-content url) 
                   (llm-md-command-force-modifier? url) 
                   env)
                  (begin
                    (log-warning/ctx "Command execution failed")
                    "command-failed")))
               (if (string? cmd-result)
                   cmd-result
                   (format "~a" cmd-result))]
              [else (format "~a" url)])
            (begin
              (log-warning/ctx "URL resolution failed - using placeholder")
              "url-resolution-failed")))
         
         `(image ((alt ,alt) (url ,resolved-url)
                             ,@(if title
                                   `((title ,title))
                                   '())))]
        
        [(llm-md-command force? content)
         (log-debug/ctx "Interpreting command: ~a (force: ~a)" content force?)
         (with-error-handling
          (let ([result (interpret-command content force? env)])
            (log-debug/ctx "Command result: ~a" result)
            result)
          (begin
            (log-error/ctx "Command execution failed")
            "command-execution-failed"))]
        
        [(comment text) (void)] ; Comments are ignored
        [(escaped-text text) text]
        [(newline-content) "\n"]
        
        [(? pair?) 
         (for/list ([x item])
           (with-error-handling
            (interpret-content-item x env)
            (begin
              (log-warning/ctx "Failed to interpret list item - skipping")
              #f)))]
        
        [_ (raise-interpret-error 
            (format "Invalid content item: ~a" item))]))))
```

4. Update the `interpret-file` function:

```racket
(define (interpret-file path #:debug? [debug? #f] #:profile? [profile? #f])
  (with-error-context (format "file: ~a" path)
    (unless (path-string? path)
      (raise-io-error (format "Invalid path: ~a" path)))

    (parameterize ([enable-debug-output? debug?]
                   [enable-profiling? profile?])
      (with-profiling 'total-interpretation
        (with-error-handling
         (λ ()
           (with-error-handling
            (let-values ([(ast start end) 
                          (with-handlers 
                              ([(λ (e) #t)
                                (λ (e)
                                  (raise-parse-error 
                                   (format "Failed to parse file ~a: ~a" 
                                           path (exn-message e))))])
                            (with-input-from-file
                             path
                             (λ () (parse-llm-md (current-input-port)))))])
              (log-debug/ctx "Parsed AST from file: ~a" path)
              (when debug?
                (pretty-print-ast ast))

              (define result (interpret-llm-md ast))

              (when profile?
                (print-profile-report))

              result)
            (begin
              (log-error/ctx "Failed to read or parse file")
              #f)))
         (begin
           (log-error/ctx "Fatal error during file interpretation")
           #f))))))
```

5. Update the `interpret-string` function:

```racket
(define (interpret-string str #:debug? [debug? #f] #:profile? [profile? #f])
  (with-error-context "string-input"
    (unless (string? str)
      (raise-io-error "Input must be a string"))

    (parameterize ([enable-debug-output? debug?]
                   [enable-profiling? profile?])
      (with-profiling
       'total-interpretation
       (with-error-handling
        (λ ()
          (with-error-handling
           (let-values ([(ast start-pos end-pos)
                         (with-handlers 
                             ([(λ (e) #t)
                               (λ (e)
                                 (raise-parse-error 
                                  (format "Failed to parse input string: ~a" 
                                          (exn-message e))))])
                           (with-input-from-string 
                            str 
                            (λ () (parse-llm-md (current-input-port)))))])
             (log-debug/ctx "Parsed AST from string")
             (when debug?
               (pretty-print-ast ast))

             (define result (interpret-llm-md ast))

             (when profile?
               (print-profile-report))

             result)
           (begin
             (log-error/ctx "Failed to parse string input")
             #f)))
        (begin
          (log-error/ctx "Fatal error during string interpretation")
          #f))))))
```

6. Update the `fetch-url-content` function:

```racket
(define (fetch-url-content url-string)
  (with-error-context (format "fetch-url: ~a" url-string)
    (with-handlers ([exn:fail? 
                     (lambda (e) 
                       (log-warning/ctx "Error fetching URL: ~a" (exn-message e))
                       (format "Error fetching URL: ~a" (exn-message e)))])
      (let* ([url (string->url url-string)]
             [port (get-pure-port url)])
        (log-debug/ctx "Successfully connected to URL")
        (with-handlers ([exn:fail? 
                         (lambda (e) 
                           (close-input-port port)
                           (log-warning/ctx "Error reading URL content: ~a" (exn-message e))
                           (raise e))])
          (let ([html (port->string port)])
            (close-input-port port)
            (log-debug/ctx "Successfully fetched HTML content (~a bytes)" (string-length html))
            (let* ([sxml (html->xexp html)]
                   [text
                    (string-join
                     ((sxpath
                       "//body//text()[not(ancestor::script) and not(ancestor::style) and normalize-space(.) != '']")
                      sxml)
                     " ")])
              (log-debug/ctx "Extracted ~a bytes of readable text" (string-length text))
              text)))))))
```

7. Update the `process-link` function:

```racket
(define (process-link text url title env)
  (with-error-context (format "process-link: ~a" url)
    (define fetch-urls-value 
      (with-error-handling
       (lookup-variable/default "fetch-urls" env #t)
       (begin
         (log-warning/ctx "Error looking up fetch-urls setting - using default #t")
         #t)))

    (log-debug/ctx "fetch-urls value: ~a" fetch-urls-value)

    ;; Only include URL content if fetching is explicitly enabled
    (if (and fetch-urls-value
             (not (equal? fetch-urls-value #f))
             (not (equal? fetch-urls-value "false"))
             (not (equal? fetch-urls-value 0))
             (string? url)
             (or (string-prefix? url "http://") (string-prefix? url "https://")))

        ;; Fetching is enabled - try to get content
        (let ([url-content 
               (with-error-handling
                (fetch-url-content url)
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
```

8. Update `initialize-interpreter!` and `shutdown-interpreter!`:

```racket
(define (initialize-interpreter!)
  (with-error-context "initialization"
    (log-info/ctx "Initializing interpreter")
    (with-error-handling
     (begin
       (clear-caches!)
       (cleanup-agent-states!))
     (log-warning/ctx "Failed to initialize interpreter properly"))))

(define (shutdown-interpreter!)
  (with-error-context "shutdown"
    (log-info/ctx "Shutting down interpreter")
    (with-error-handling
     (begin
       (clear-caches!)
       (cleanup-agent-states!))
     (log-warning/ctx "Failed to shutdown interpreter properly"))))
```

Now I'll put it all together to create the improved version of the interpreter.rkt file:

The improved code adds:
1. Structured error types for different categories of errors
2. Context-aware error handling throughout
3. Much better error recovery
4. Enhanced logging with context
5. More graceful failure handling
6. Better error messages

Wait, there are a few issues with the approach I just designed. Let me refactor more appropriately for Racket:

1. Exception types in Racket are typically defined using struct types with `exn` as a supertype
2. Instead of creating a long list of helper functions up front, I should focus on the key improvements

Let me revise my approach to be more idiomatic Racket:
```

# Improved Error Handling and Logging for LLM-MD Interpreter

I'll enhance the error handling and logging system in the interpreter.rkt file to make it more robust, informative, and maintainable. Here's my implementation:

```racket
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
         "../parser/ast.rkt"
         "../parser/parser.rkt"
         racket/contract
         racket/match
         racket/string
         net/url
         html-parsing
         sxml)

;; Custom exception types for better error handling
(struct exn:llm-md exn:fail () #:transparent)
(struct exn:llm-md:parse exn:llm-md () #:transparent)
(struct exn:llm-md:interpret exn:llm-md () #:transparent)
(struct exn:llm-md:command exn:llm-md () #:transparent)
(struct exn:llm-md:agent exn:llm-md () #:transparent)
(struct exn:llm-md:io exn:llm-md () #:transparent)

;; Create error-raising helpers
(define (raise-llm-md-error type message [srcloc #f])
  (raise (type (format "LLM-MD error: ~a" message)
               (current-continuation-marks))))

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
  (parameterize ([current-error-context 
                  (cons context (current-error-context))])
    body ...))

;; Enhanced error handling macro
(define-syntax-rule (with-error-handling body default-value)
  (with-handlers 
      ([(λ (e) (exn:llm-md? e))
        (λ (e)
          (log-error "~a~nError context: ~a" 
                     (exn-message e)
                     (current-error-context))
          default-value)]
       [(λ (e) #t)
        (λ (e)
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
          ;; Core interpreter functions
          [interpret-llm-md (-> llm-md-file? any/c)]
          [interpret-message (-> message? environment? any/c)]
          [interpret-content-item (-> any/c environment? any/c)]
          ;; Initialization and shutdown
          [initialize-interpreter! (-> void?)]
          [shutdown-interpreter! (-> void?)]))

;; @function interpret-llm-md
;; @description Main interpreter function for LLM-MD files
;; @param ast The AST of the LLM-MD file
;; @return The result of interpretation
(define (interpret-llm-md ast)
  (with-error-context "interpret-llm-md"
    (log-debug/ctx "Starting interpretation of LLM-MD file")
    (unless (llm-md-file? ast)
      (raise-interpret-error
       (format "Invalid AST structure: expected llm-md-file, got: ~a" ast)))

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
  (with-error-context 
    (format "message:~a" 
            (cond 
              [(agent-message? msg) "agent-message"]
              [(context-message? msg) "context-message"]
              [else (format "unknown:~a" msg)]))
    
    (match msg
      [(agent-message chain content)
       (log-debug/ctx "Interpreting agent message")
       (log-debug/ctx "Agent chain: ~a" chain)
       (log-debug/ctx "Content items: ~a" (length content))

       (define agent-result
         (with-error-handling
          (with-error-context "agent-chain"
            (log-debug/ctx "Interpreting agent chain...")
            (let ([result (interpret-agent-chain chain env)])
              (log-debug/ctx "Agent chain result: ~a" result)
              result))
          (begin
            (log-error/ctx "Failed to interpret agent chain")
            #f)))

       (define content-result
         (for/fold ([results '()])
                   ([item content]
                    [index (in-naturals)])
           (with-error-context (format "content-item[~a]" index)
             (log-debug/ctx "Interpreting item: ~a" 
                           (cond
                             [(text-content? item) "text"]
                             [(link? item) "link"]
                             [(image? item) "image"]
                             [(llm-md-command? item) "command"]
                             [(comment? item) "comment"]
                             [(newline-content? item) "newline"]
                             [else (format "unknown:~a" item)]))
             (with-error-handling
              (let ([result (interpret-content-item item env)])
                (cons result results))
              (begin
                (log-warning/ctx "Failed to interpret content item - skipping")
                results)))))

       (log-debug/ctx "Completed message interpretation")
       (list agent-result (reverse content-result))]

      [(context-message data)
       (log-debug/ctx "Interpreting context message with TOML data")
       (log-debug/ctx "Setting variables from TOML data (~a entries)" (hash-count data))
       (for ([(key value) (in-hash data)])
         (with-error-context (format "variable:~a" key)
           (with-error-handling
            (begin
              (log-debug/ctx "Setting ~a = ~a" key value)
              (set-variable! (if (symbol? key)
                                 (symbol->string key)
                                 key)
                             value
                             env))
            (log-warning/ctx "Failed to set variable ~a" key))))
       data]

      [_ (raise-interpret-error 
          (format "Invalid message structure: ~a" msg))])))

;; @function interpret-content-item
;; @description Interprets a content item in a message
;; @param item The content item to interpret
;; @param env The current environment
;; @return The interpreted content
(define (interpret-content-item item env)
  (match item
    [(text-content text) text]
    [(string-text text) text]
    
    [(link text url title)
     (with-error-context (format "link:~a" url)
       (with-error-handling
        (process-link text url title env)
        (begin
          (log-warning/ctx "Error processing link - using simplified version")
          `(link (@ (text ,text) (url ,url) 
                   ,@(if title `((title ,title)) '()))))))]
    
    [(image alt url title)
     (with-error-context "image"
       ;; Ensure URL is properly resolved
       (define resolved-url
         (with-error-handling
          (cond
            [(string? url) url]
            [(variable? url)
             (with-error-context (format "variable:~a" (variable-id url))
               (define var-value 
                 (with-error-handling
                  (lookup-variable (variable-id url) env)
                  (begin
                    (log-warning/ctx "Variable lookup failed: ~a" (variable-id url))
                    "unknown-variable")))
               (if (string? var-value)
                   var-value
                   (format "~a" var-value)))]
            [(llm-md-command? url)
             (with-error-context "command-in-url"
               (define cmd-result
                 (with-error-handling
                  (interpret-command 
                   (llm-md-command-content url) 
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
                                '())))))]
    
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
    
    [(? pair?) 
     (for/list ([x item])
       (with-error-handling
        (interpret-content-item x env)
        (begin
          (log-warning/ctx "Failed to interpret list item - skipping")
          #f)))]
    
    [_ (raise-interpret-error 
        (format "Invalid content item: ~a" item))]))

;; @function interpret-file
;; @description Interprets an LLM-MD file from disk
;; @param path The path to the file
;; @param debug? Optional flag to enable debug output
;; @param profile? Optional flag to enable profiling
;; @return The result of interpretation
(define (interpret-file path #:debug? [debug? #f] #:profile? [profile? #f])
  (with-error-context (format "file:~a" path)
    (unless (path-string? path)
      (raise-io-error (format "Invalid path: ~a" path)))

    (unless (file-exists? path)
      (raise-io-error (format "File does not exist: ~a" path)))

    (parameterize ([enable-debug-output? debug?]
                   [enable-profiling? profile?])
      (with-profiling 'total-interpretation
        (with-error-handling
         (λ ()
           (let-values ([(ast start end) 
                         (with-handlers 
                             ([(λ (e) #t)
                               (λ (e)
                                 (raise-parse-error 
                                  (format "Failed to parse file ~a: ~a" 
                                          path (exn-message e))))])
                           (with-input-from-file
                            path
                            (λ () (parse-llm-md (current-input-port)))))])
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
  (with-error-context "string-input"
    (unless (string? str)
      (raise-io-error "Input must be a string"))

    (parameterize ([enable-debug-output? debug?]
                   [enable-profiling? profile?])
      (with-profiling
       'total-interpretation
       (with-error-handling
        (λ ()
          (let-values ([(ast start-pos end-pos)
                        (with-handlers 
                            ([(λ (e) #t)
                              (λ (e)
                                (raise-parse-error 
                                 (format "Failed to parse input string: ~a" 
                                         (exn-message e))))])
                          (with-input-from-string 
                           str 
                           (λ () (parse-llm-md (current-input-port)))))])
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

;; @function fetch-url-content
;; @description Fetches HTML content from URL and extracts readable text
;; @param url-string The URL to fetch content from
;; @return Text content extracted from the URL
(define (fetch-url-content url-string)
  (with-error-context (format "fetch-url:~a" url-string)
    (with-handlers ([exn:fail:network? 
                     (lambda (e) 
                       (log-warning/ctx "Network error fetching URL: ~a" (exn-message e))
                       (format "Error fetching URL: ~a" (exn-message e)))]
                    [exn:fail? 
                     (lambda (e) 
                       (log-warning/ctx "Error fetching URL: ~a" (exn-message e))
                       (format "Error fetching URL: ~a" (exn-message e)))])
      (let* ([url (string->url url-string)]
             [port #f])
        (log-debug/ctx "Attempting to connect to URL")
        (with-handlers ([exn:fail? 
                         (lambda (e) 
                           (when port (close-input-port port))
                           (raise e))])
          (set! port (get-pure-port url))
          (log-debug/ctx "Successfully connected to URL")
          (let ([html (port->string port)])
            (close-input-port port)
            (log-debug/ctx "Successfully fetched HTML content (~a bytes)" 
                          (string-length html))
            (let* ([sxml (with-handlers 
                             ([exn:fail? 
                               (lambda (e)
                                 (log-warning/ctx "Failed to parse HTML: ~a" (exn-message e))
                                 '())])
                           (html->xexp html))]
                   [text
                    (string-join
                     (with-handlers 
                         ([exn:fail? 
                           (lambda (e)
                             (log-warning/ctx "Failed to extract text from HTML: ~a" 
                                            (exn-message e))
                             '("Error extracting readable text"))])
                       ((sxpath
                         "//body//text()[not(ancestor::script) and not(ancestor::style) and normalize-space(.) != '']")
                        sxml))
                     " ")])
              (log-debug/ctx "Extracted ~a bytes of readable text" (string-length text))
              text)))))))

;; @function process-link
;; @description Processes a link and optionally fetches its content
;; @param text Link text
;; @param url Link URL
;; @param title Optional link title
;; @param env Current environment
;; @return Processed link structure
(define (process-link text url title env)
  (with-error-context (format "process-link:~a" url)
    (define fetch-urls-value 
      (with-error-handling
       (lookup-variable/default "fetch-urls" env #t)
       (begin
         (log-warning/ctx "Error looking up fetch-urls setting - using default #t")
         #t)))

    (log-debug/ctx "fetch-urls value: ~a" fetch-urls-value)

    ;; Only include URL content if fetching is explicitly enabled
    (if (and fetch-urls-value
             (not (equal? fetch-urls-value #f))
             (not (equal? fetch-urls-value "false"))
             (not (equal? fetch-urls-value 0))
             (string? url)
             (or (string-prefix? url "http://") (string-prefix? url "https://")))

        ;; Fetching is enabled - try to get content
        (let ([url-content 
               (with-error-handling
                (fetch-url-content url)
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
    (check-exn exn:llm-md:interpret? 
               (λ () (raise-interpret-error "Test interpret error")))
    
    (check-exn exn:llm-md:parse? 
               (λ () (raise-parse-error "Test parse error")))
    
    (check-exn exn:llm-md:io? 
               (λ () (raise-io-error "Test IO error"))))

  (test-case "Debug and Profile Options"
    (define input "### User >>> Assistant\nTest message")

    (check-not-exn (λ () (interpret-string input #:debug? #t)))

    (check-not-exn (λ () (interpret-string input #:profile? #t))))

  (test-case "Initialization and Shutdown"
    (check-not-exn (λ ()
                     (initialize-interpreter!)
                     (shutdown-interpreter!)))))

(module+ main
  (initialize-interpreter!)
  (command-line
   #:program "llm-md-interpreter"
   #:once-each [("-d" "--debug") "Enable debug output" (enable-debug-output? #t)]
   [("-p" "--profile") "Enable profiling" (enable-profiling? #t)]
   #:args (filename)
   (interpret-file filename #:debug? (enable-debug-output?) #:profile? (enable-profiling?))
   (shutdown-interpreter!)))
```

## Key Improvements

1. **Custom Exception Types**:
   - Added structured exception types for different categories of errors
   - Created specialized error-raising functions for better error classification

2. **Context-Aware Error Handling**:
   - Introduced `with-error-context` to track nested execution contexts
   - Enhanced error messages to include contextual information about where errors occurred

3. **Consistent Error Recovery**:
   - Added `with-error-handling` to provide a uniform error-handling approach across functions
   - Implemented graceful fallbacks and recovery strategies for common error scenarios

4. **Improved Logging**:
   - Added context-aware logging functions (`log-debug/ctx`, etc.)
   - Enhanced log messages to include execution context
   - Added more detailed logging throughout critical code paths

5. **Better Error Messages**:
   - Made error messages more descriptive with context information
   - Added specific details about the failure location in nested structures

6. **Defensive Programming**:
   - Added more validation of input data
   - Added file existence check in `interpret-file`
   - Improved handling of network errors in `fetch-url-content`
   - Protected against resource leaks with proper cleanup in error cases

7. **Better Test Coverage**:
   - Added test cases for error handling mechanisms
   - Added tests for custom exception types

These improvements make the interpreter more robust against failures, provide better debugging information, and maintain a cleaner execution model even when errors occur.

### user >>>

