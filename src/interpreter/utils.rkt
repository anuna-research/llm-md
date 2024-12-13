#lang racket
(require racket/contract
         racket/match)

(provide (all-defined-out)
         (contract-out
          [with-error-handling (-> (-> any) any)]
          [debug-print (-> string? any/c ... -> void?)]
          [log-debug (-> string? any/c ... -> void?)]
          [log-info (-> string? any/c ... -> void?)]
          [log-error (-> string? any/c ... -> void?)]
          [with-profiling (syntax->datum ...)] ; For macro
          [print-profile-report (-> void?)]
          [enable-debug-output? (parameter/c boolean?)]
          [enable-profiling? (parameter/c boolean?)]
          [optimized-lookup-variable (-> string? environment? any/c)]
          [optimize-expression (-> any/c any/c)]
          [clear-caches! (-> void?)]
          [with-clean-caches (-> (-> any) any)]
          [cleanup-agent-states! (-> void?)]
          [touch-agent-state! (-> agent-state? void?)]
          [make-scope (-> environment? environment?)]))

;; Logging and Debugging Support

(define interpreter-logger
  (make-logger 'llm-md-interpreter (current-logger)))

(define (log-debug msg . args)
  (log-message interpreter-logger 'debug msg #f args))

(define (log-info msg . args)
  (log-message interpreter-logger 'info msg #f args))

(define (log-error msg . args)
  (log-message interpreter-logger 'error msg #f args))

;; @function with-error-handling
;; @description Executes code with error handling
(define (with-error-handling thunk)
  (with-handlers
      ([exn:fail? (λ (e)
                    (log-error "Interpretation error: ~a" (exn-message e))
                    (raise e))]
       [exn:break? (λ (e)
                     (log-info "Interpretation interrupted")
                     (raise e))])
    (thunk)))

;; Debugging and Profiling Support

(define enable-debug-output? (make-parameter #f))
(define enable-profiling? (make-parameter #f))

(define-syntax-rule (debug-print fmt arg ...)
  (when (enable-debug-output?)
    (printf fmt arg ...)))

(define execution-times (make-hash))

(define-syntax with-profiling
  (syntax-rules ()
    [(_ name body ...)
     (if (enable-profiling?)
         (let ([start (current-inexact-milliseconds)])
           (begin0
             (begin body ...)
             (let ([end (current-inexact-milliseconds)])
               (hash-update! execution-times
                             name
                             (λ (old) (cons (- end start) old))
                             '()))))
         (begin body ...))]))

(define (print-profile-report)
  (when (enable-profiling?)
    (printf "\nProfile Report:\n")
    (for ([(name times) (in-hash execution-times)])
      (define times-list (if (empty? times) '(0) times))
      (define avg (/ (apply + times-list) (length times-list)))
      (define maxval (if (empty? times-list) 0 (apply max times-list)))
      (define minval (if (empty? times-list) 0 (apply min times-list)))
      (printf "~a:\n" name)
      (printf "  Calls: ~a\n" (length times-list))
      (printf "  Average: ~ams\n" (real->decimal-string avg 2))
      (printf "  Maximum: ~ams\n" (real->decimal-string maxval 2))
      (printf "  Minimum: ~ams\n" (real->decimal-string minval 2)))))

;; Cache Management

(define variable-cache (make-hash))
(define expression-cache (make-hash))

;; @function optimized-lookup-variable
;; @description Looks up a variable with caching
(define (optimized-lookup-variable name env)
  (hash-ref! variable-cache
             (cons name env)
             (λ () (lookup-variable name env))))

;; @function optimize-expression
;; @description Optimizes an expression for repeated evaluation
(define (optimize-expression expr)
  (hash-ref! expression-cache
             expr
             (λ ()
               (match expr
                 [(variable name) expr]
                 [(text-content text)
                  (if (string->number text)
                      (text-content text)
                      expr)]
                 [_ expr]))))

;; @function clear-caches!
;; @description Clears all interpreter caches
(define (clear-caches!)
  (hash-clear! variable-cache)
  (hash-clear! expression-cache))

;; @function with-clean-caches
;; @description Executes code with fresh caches
(define (with-clean-caches thunk)
  (dynamic-wind
   clear-caches!
   thunk
   clear-caches!))

;; Memory Management

;; @function cleanup-agent-states!
;; @description Removes old agent states from memory
(define (cleanup-agent-states!)
  (let ([current-time (current-seconds)])
    (for ([(id state) (in-hash agent-states)])
      (when (> (- current-time (agent-state-last-access state)) 3600)
        (hash-remove! agent-states id)))))

;; @function touch-agent-state!
;; @description Updates the last access time of an agent state
(define (touch-agent-state! state)
  (set-agent-state-last-access! state (current-seconds)))

;; Utility function to create a new scope
(define (make-scope parent-env)
  (make-environment parent-env))
