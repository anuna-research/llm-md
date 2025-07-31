#lang racket

#|
 @title{Tools System Initialization}
 @author{LLM-MD Development Team}
 @date{2025-01-31}

 This module provides initialization and management for the complete LLM-MD
 tools system, coordinating all components and providing a unified interface.
|#

(provide (contract-out [initialize-tools-system! (-> void?)]
                       [execute-tool-command (-> tool-command? hash? tool-result?)]
                       [tool-system-ready? (-> boolean?)]))

(require racket/contract
         racket/logging
         "registry.rkt"
         "builtin.rkt"
         "introspection.rkt"
         "pipe-engine.rkt"
         "variables.rkt"
         "../parser/ast.rkt")

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; System Initialization
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define tools-system-initialized? #f)

;; @function{initialize-tools-system!}
;; @description{Initialize the complete tools system with all built-in tools}
;; @returns{void?} Initializes global state
;; @example{(initialize-tools-system!)}
;; @note{This function must be called before using any tools}
(define (initialize-tools-system!)
  (log-info "Initializing LLM-MD tools system...")

  ;; Register built-in tools
  (register-builtin-tools!)

  ;; Register introspection tools
  (register-introspection-tool!)

  (set! tools-system-initialized? #t)
  (log-info "Tools system initialized successfully"))

(define (tool-system-ready?)
  "Check if the tools system is ready for use."
  tools-system-initialized?)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tool Execution Interface
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (execute-tool-command cmd env)
  "Execute a single tool command."
  (unless tools-system-initialized?
    (error 'execute-tool-command "Tools system not initialized"))

  ;; Initialize variable scopes if needed
  (initialize-variable-scopes! env)

  ;; Execute the command using the pipe engine
  (define tool-name (tool-command-tool-name cmd))
  (define operation (tool-command-operation cmd))
  (define args (tool-command-arguments cmd))
  (define flags (tool-command-flags cmd))

  (log-debug "Executing ~a:~a with args ~a" tool-name operation args)

  ;; Look up the tool operation
  (define tool-proc
    (with-handlers ([exn:fail? (lambda (e) #f)])
      (lookup-tool tool-name operation)))
  (if tool-proc
      (with-handlers ([exn:fail? (λ (e)
                                   (tool-error (exn-message e)
                                               #f
                                               'execution-error
                                               (hash 'tool tool-name 'operation operation)))])
        ;; Execute the tool with substituted arguments
        (define substituted-args (substitute-variables-in-args args env))
        (define result-data (apply tool-proc substituted-args))
        (tool-success result-data
                      (infer-result-type result-data)
                      (format "~a:~a completed successfully" tool-name operation)
                      (hash 'tool tool-name 'operation operation)))
      (tool-error (format "Tool operation ~a:~a not found" tool-name operation)
                  #f
                  'not-found
                  (hash 'tool tool-name 'operation operation))))

;; Note: execute-pipe-expression is provided directly from pipe-engine.rkt

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Helper Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (infer-result-type data)
  "Infer the type of result data."
  (cond
    [(string? data) 'string]
    [(list? data)
     (cond
       [(andmap hash? data) 'list-of-objects]
       [(andmap string? data) 'list-of-strings]
       [else 'list])]
    [(hash? data) 'hash]
    [(number? data) 'number]
    [(boolean? data) 'boolean]
    [else 'unknown]))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit)

  (test-case "System initialization"
    (initialize-tools-system!)
    (check-true (tool-system-ready?))
    (check-true (tool-exists? "file"))
    (check-true (tool-exists? "tools")))

  (test-case "Tool execution"
    (initialize-tools-system!)
    (define env (make-hash))

    ;; Test simple tool execution
    (define cmd (tool-command "diagnostics" "version" '() (hash) #f #f #f))
    (define result (execute-tool-command cmd env))

    (check-true (tool-result? result))
    (check-true (tool-result-success? result))
    (check-true (hash? (tool-result-data result))))

  (test-case "Variable integration"
    (initialize-tools-system!)
    (define env (make-hash))
    (initialize-variable-scopes! env)

    ;; Set a variable and use it
    (set-variable-scoped! "test_var" "hello" 'local env)
    (check-equal? (lookup-variable-scoped "test_var" 'local env) "hello")))
