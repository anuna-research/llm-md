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
  (log-debug "Starting interpretation of LLM-MD file")
  (unless (llm-md-file? ast)
    (error 'interpret-llm-md "Invalid AST structure"))

  (define global-env (make-environment))
  (with-new-context "global"
                    (λ ()
                      (for/list ([msg (llm-md-file-messages ast)])
                        (interpret-message msg global-env)))))

;; @function interpret-message
;; @description Interprets a single message in the LLM-MD file
;; @param msg The message to interpret
;; @param env The current environment
;; @return The result of message interpretation
(define (interpret-message msg env)
  (match msg
    [(agent-message chain content)
     (log-debug "Interpreting agent message")
     (log-debug "Agent chain: ~a\n" chain)
     (log-debug "Content: ~a\n" content)

     (define agent-result
       (begin
         (log-debug "Interpreting agent chain...\n")
         (let ([result (interpret-agent-chain chain env)])
           (log-debug "Agent chain result: ~a\n" result)
           result)))

     (define content-result
       (begin
         (log-debug "Interpreting content items...\n")
         (for/list ([item content])
           (log-debug "Interpreting item: ~a\n" item)
           (let ([result (interpret-content-item item env)])
             (log-debug "Item result: ~a\n" result)
             result))))

     (log-debug "Completed message interpretation\n")
     (list agent-result content-result)]

    [(context-message data)
     (log-debug "Interpreting context message with TOML data")
     (log-debug "Setting variables from TOML data: ~a\n" data)
     (for ([(key value) (in-hash data)])
       (log-debug "Setting ~a = ~a\n" key value)
       (set-variable! (if (symbol? key)
                          (symbol->string key)
                          key)
                      value
                      env))
     data]

    [_ (error 'interpret-message "Invalid message structure: ~a" msg)]))

;; @function interpret-content-item
;; @description Interprets a content item in a message
;; @param item The content item to interpret
;; @param env The current environment
;; @return The interpreted content
(define (interpret-content-item item env)
  (match item
    [(text-content text) text]
    [(string-text text) text]

    [(link text
           url
           title)
     (process-link text url title env)]

    [(image alt url title)
     ;; Ensure URL is properly resolved
     (define resolved-url
       (cond
         [(string? url) url]
         [(variable? url)
          (define var-value (lookup-variable (variable-id url) env))
          (if (string? var-value)
              var-value
              (format "~a" var-value))]
         [(llm-md-command? url)
          (define cmd-result
            (interpret-command (llm-md-command-content url) (llm-md-command-force-modifier? url) env))
          (if (string? cmd-result)
              cmd-result
              (format "~a" cmd-result))]
         [else (format "~a" url)]))

     `(image ((alt ,alt) (url ,resolved-url)
                         ,@(if title
                               `((title ,title))
                               '())))]

    [(llm-md-command force? content)
     (log-debug "Interpreting command: ~a, ~a, ~a \n" content force? env)
     (define result (interpret-command content force? env))
     (log-debug "Command result: ~a\n" result)
     result]

    [(comment text) (void)] ; Comments are ignored
    [(escaped-text text) text]
    [(newline-content) "\n"]

    [(newline-content)
     (log-debug "Newline\n")
     "\n"]

    [(? pair?) (map (λ (x) (interpret-content-item x env)) item)]

    [_ (error 'interpret-content-item "Invalid content item: ~a" item)]))

;; @function interpret-file
;; @description Interprets an LLM-MD file from disk
;; @param path The path to the file
;; @param debug? Optional flag to enable debug output
;; @param profile? Optional flag to enable profiling
;; @return The result of interpretation
(define (interpret-file path #:debug? [debug? #f] #:profile? [profile? #f])
  (unless (path-string? path)
    (error 'interpret-file "Invalid path: ~a" path))

  (parameterize ([enable-debug-output? debug?]
                 [enable-profiling? profile?])
    (with-profiling 'total-interpretation
                    (with-error-handling
                     (λ ()
                       (let-values ([(ast start end) (with-input-from-file
                                                      path
                                                      (λ () (parse-llm-md (current-input-port))))])
                         (log-debug "Parsed AST from file: ~a" path)
                         (when debug?
                           (pretty-print-ast ast))

                         (define result (interpret-llm-md ast))

                         (when profile?
                           (print-profile-report))

                         result))
                     #f))))

;; @function interpret-string
;; @description Interprets an LLM-MD string
;; @param str The input string to interpret
;; @param debug? Optional flag to enable debug output
;; @param profile? Optional flag to enable profiling
;; @return The result of interpretation
(define (interpret-string str #:debug? [debug? #f] #:profile? [profile? #f])
  (unless (string? str)
    (error 'interpret-string "Input must be a string"))

  (parameterize ([enable-debug-output? debug?]
                 [enable-profiling? profile?])
    (with-profiling
     'total-interpretation
     (with-error-handling
      (λ ()
        (let-values ([(ast start-pos end-pos)
                      (with-input-from-string str (λ () (parse-llm-md (current-input-port))))])
          (log-debug "Parsed AST from string")
          (when debug?
            (pretty-print-ast ast))

          (define result (interpret-llm-md ast))

          (when profile?
            (print-profile-report))

          result))
      #f))))

;; @function fetch-url-content
;; @description Fetches HTML content from URL and extracts readable text
;; @param url-string The URL to fetch content from
;; @return Text content extracted from the URL
(define (fetch-url-content url-string)
  (with-handlers ([exn:fail? (lambda (e) (format "Error fetching URL: ~a" (exn-message e)))])
    (let* ([url (string->url url-string)]
           [port (get-pure-port url)]
           [html (port->string port)])
      (close-input-port port)
      (let* ([sxml (html->xexp html)]
             [text
              (string-join
               ((sxpath
                 "//body//text()[not(ancestor::script) and not(ancestor::style) and normalize-space(.) != '']")
                sxml)
               " ")])
        text))))

;; @function process-link
;; @description Processes a link and optionally fetches its content
;; @param text Link text
;; @param url Link URL
;; @param title Optional link title
;; @param env Current environment
;; @return Processed link structure
(define (process-link text url title env)
  (define fetch-urls-value (lookup-variable/default "fetch-urls" env #t))

  (log-debug "fetch-urls value: ~a\n" fetch-urls-value)

  ;; Only include URL content if fetching is explicitly enabled
  (if (and fetch-urls-value
           (not (equal? fetch-urls-value #f))
           (not (equal? fetch-urls-value "false"))
           (not (equal? fetch-urls-value 0))
           (string? url)
           (or (string-prefix? url "http://") (string-prefix? url "https://")))

      ;; Fetching is enabled - try to get content
      (let ([url-content (fetch-url-content url)])
        (log-debug "URL content fetched: ~a\n" url-content)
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
        (log-debug "URL fetching disabled or invalid URL\n")
        `(link (@ (text ,text)
                  (url ,url)
                  ,@(if title
                        `((title ,title))
                        '()))))))

;; @function initialize-interpreter!
;; @description Initializes the interpreter
(define (initialize-interpreter!)
  (log-info "Initializing interpreter")
  (clear-caches!)
  (cleanup-agent-states!))

;; @function shutdown-interpreter!
;; @description Performs cleanup when shutting down the interpreter
(define (shutdown-interpreter!)
  (log-info "Shutting down interpreter")
  (clear-caches!)
  (cleanup-agent-states!))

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
