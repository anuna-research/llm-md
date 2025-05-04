#lang racket

(require racket/contract
         "types.rkt"
         "environment.rkt"
         "utils.rkt")

(provide (contract-out [make-execution-context
                        (->* (string?) ((or/c execution-context? #f)) execution-context?)]
                       [current-execution-context (parameter/c (or/c execution-context? #f))]
                       [with-new-context (-> string? (-> any) any)]
                       [handle-create-context-command (-> path-string? void?)]))

;; Parameter for Current Execution Context
(define current-execution-context (make-parameter #f))

;; @function make-execution-context
;; @description Creates a new execution context
;; @param agent-id The current agent identifier
;; @param parent Optional parent context
;; @return A new execution context
(define (make-execution-context agent-id [parent #f])
  (unless (string? agent-id)
    (error 'make-execution-context "Agent ID must be a string: ~v" agent-id))
  (execution-context agent-id
                     'sequential
                     parent
                     (make-environment (and parent (execution-context-variables parent)))))

;; @function with-new-context
;; @description Executes a thunk with a new execution context
;; @param agent-id The agent identifier for the new context
;; @param thunk The function to execute in the new context
;; @return The result of the thunk
(define (with-new-context agent-id thunk)
  (unless (string? agent-id)
    (error 'with-new-context "Agent ID must be a string: ~v" agent-id))
  (parameterize ([current-execution-context (make-execution-context agent-id
                                                                    (current-execution-context))])
    (thunk)))

;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return void - outputs to stdout
(define (handle-create-context-command dir-path)
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))

  (log-info "Creating context from directory: ~a" dir-path)
  (define structure (scan-directory dir-path))
  (define context-content (format-context-as-toml structure))

  ;; Display the generated context
  (displayln "### context >>>")
  (displayln context-content))

;; @function scan-directory
;; @description Recursively scans a directory and builds a nested structure
;; @param path Directory path to scan
;; @return Nested hash table representing the directory structure
(define (scan-directory path)
  (define result (make-hash))

  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))

    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        ;; For directories, recursively scan and add as nested hash
        [(directory-exists? full-path) (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, add the relative path as the value
         (hash-set! result
                    (string-downcase (path->string (path-replace-extension name "")))
                    (file-name-from-path full-path))])))

  result)

;; @function format-context-as-toml
;; @description Formats the directory structure as TOML for context
;; @param structure Nested hash representing the directory structure
;; @return String containing the TOML formatted structure
(define (format-context-as-toml structure)
  (define output "")

  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For directories, create a nested table
       (set! output (string-append output (format "\n[~a]\n" key)))
       (set! output (string-append output (format-nested-structure value key)))]
      ;; For files, just mark their existence
      [else (set! output (string-append output (format "~a = \"~a\"\n" key value)))]))

  output)

;; @function format-nested-structure
;; @description Formats nested structure with proper TOML dotted notation
;; @param structure Hash table to format
;; @param prefix Prefix for nested keys
;; @return Formatted TOML string
(define (format-nested-structure structure prefix)
  (define output "")

  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For subdirectories, use nested dotted notation
       (set! output (string-append output (format "\n[~a.~a]\n" prefix key)))
       (set! output
             (string-append output (format-nested-structure value (format "~a.~a" prefix key))))]
      ;; For files, use dotted notation to show nesting
      [else (set! output (string-append output (format "~a = \"~a\"\n" key value)))]))

  output)

(module+ test
  (require rackunit)

  (test-case "Execution Context Creation"
    (define ctx (make-execution-context "test-agent"))
    (check-true (execution-context? ctx))
    (check-equal? (execution-context-current-agent ctx) "test-agent")
    (check-equal? (execution-context-flow-type ctx) 'sequential)
    (check-false (execution-context-parent-context ctx))
    (check-true (environment? (execution-context-variables ctx)))

    (check-exn exn:fail? (λ () (make-execution-context 'not-a-string))))

  (test-case "Context Parameter"
    (check-false (current-execution-context))

    (define result
      (parameterize ([current-execution-context (make-execution-context "test")])
        (execution-context-current-agent (current-execution-context))))

    (check-equal? result "test")
    (check-false (current-execution-context)))

  (test-case "With New Context"
    (check-equal? (with-new-context "test-agent"
                                    (λ ()
                                      (execution-context-current-agent (current-execution-context))))
                  "test-agent")

    (check-exn exn:fail? (λ () (with-new-context 'not-a-string void)))

    (define nested-result
      (with-new-context "parent"
                        (λ ()
                          (with-new-context "child"
                                            (λ ()
                                              (define ctx (current-execution-context))
                                              (list (execution-context-current-agent ctx)
                                                    (execution-context-current-agent
                                                     (execution-context-parent-context ctx))))))))

    (check-equal? nested-result '("child" "parent"))))
