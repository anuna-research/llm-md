#lang racket

(require racket/contract
         "types.rkt"
         "environment.rkt")

(provide (contract-out [make-execution-context
                        (->* (string?) ((or/c execution-context? #f)) execution-context?)]
                       [current-execution-context (parameter/c (or/c execution-context? #f))]
                       [with-new-context (-> string? (-> any) any)]))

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
