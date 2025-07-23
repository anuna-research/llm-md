#lang racket

#|
 @title{Debug Agent Loop Test}
 @author{Anuna Research}
 @date{2025-01-23}

 Simple test to understand what's happening in agent-loop execution
|#

(require rackunit
         "../src/interpreter/environment.rkt"
         (prefix-in loop: "../src/interpreter/agent-loop.rkt")
         "../src/interpreter/agent-definitions.rkt"
         "../src/interpreter/evaluation.rkt"
         "../src/llms/api.rkt"
         "../src/parser/ast.rkt"
         racket/path)

;; Track all function calls
(define call-log '())

;; Mock send-prompt function
(define (mock-send-prompt provider conversation #:model [model #f] . other-args)
  (define call-info (list 'send-prompt provider model))
  (set! call-log (cons call-info call-log))
  (printf "MOCK SEND-PROMPT CALLED: provider=~a model=~a~n" provider model)
  "Mock response")

;; Mock exec-agent-element to see what's being called
(define (debug-exec-agent-element element input env)
  (define agent-ast (agent-element-agent element))
  (define agent-name
    (cond
      [(agent? agent-ast) (agent-id-name (agent-identifier agent-ast))]
      [(node-reference? agent-ast) (agent-id-name (node-reference-identifier agent-ast))]
      [else "unknown"]))

  (define call-info (list 'exec-agent-element agent-name))
  (set! call-log (cons call-info call-log))
  (printf "EXEC-AGENT-ELEMENT CALLED: agent=~a input=~a~n" agent-name input)

  ;; Return simple conversation
  (make-conversation (list (hash 'role "user" 'content (format "~a" input))
                           (hash 'role "assistant" 'content "response"))
                     ""))

(define (clear-call-log!)
  (set! call-log '()))

(module+ test
  (test-case "Debug simple agent loop execution"
    (clear-call-log!)

    ;; Simple test environment
    (define test-env (make-environment #f))
    (define-variable! "var-contracts" (hash) test-env)
    (define-variable! "agent-contracts" (hash) test-env)
    (define-variable! "protocols" (hash "max-iterations" 1) test-env)
    (define-variable! "context_toml" (hash) test-env)

    ;; Create agents with names that should trigger different providers
    (define agent1 (agent-element (agent (agent-id "openai-test-agent")) #f #f))
    (define agent2 (agent-element (agent (agent-id "anthropic-test-agent")) #f #f))

    (define loop-chain (agent-loop-chain agent1 (list agent2) (hash 'loop-budget 1)))

    (printf "Starting agent loop test...~n")

    ;; Execute with debug functions
    (parameterize ([loop:current-send-prompt-proc mock-send-prompt])
      (define result
        (loop:execute-agent-loop loop-chain "Test input" test-env debug-exec-agent-element))

      (printf "Loop completed. Call log: ~a~n" (reverse call-log))
      (check-pred conversation? result)

      ;; Check what was called
      (define exec-calls (filter (lambda (call) (eq? (first call) 'exec-agent-element)) call-log))
      (define send-calls (filter (lambda (call) (eq? (first call) 'send-prompt)) call-log))

      (printf "Exec calls: ~a~n" exec-calls)
      (printf "Send calls: ~a~n" send-calls)

      (check-true (>= (length exec-calls) 2) "Should call exec-agent-element at least twice")
      (check-equal? (length send-calls) 0 "Send-prompt should not be called directly in this test"))))
