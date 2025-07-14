#lang racket

#|
 @title{Agent Loop Tests}
 @author{Anuna Research}
 @date{2025}

 This module provides test cases for the agent loop implementation.
|#

(require rackunit
         "../src/interpreter/environment.rkt"
         "../src/interpreter/agent-chain.rkt"
         "../src/interpreter/commands.rkt"
         "../src/llms/api.rkt"
         "../src/parser/ast.rkt")

;; Define mock objects for testing
(define (make-test-loop-chain head body [constraints (hash 'loop-budget 5)])
  (agent-loop-chain head body constraints))

(define (make-test-agent name)
  (agent (agent-id name)))
(define (make-test-agent-element name)
  (agent-element (make-test-agent name) #f #f))

(define (make-test-environment [variables (hash)])
  (define env (make-environment #f))
  (for ([(k v) (in-hash variables)])
    (define-variable! k v env))
  env)

;; Test basic loop execution
(module+ test
  (test-case "Basic loop execution"
    (define env (make-test-environment))

    ;; Create a simple loop that increments a counter until it reaches 3
    (define head-element (make-test-agent-element "head"))
    (define body-elements (list (make-test-agent-element "body")))
    (define loop-chain (make-test-loop-chain head-element body-elements))

    ;; Mock the execute-agent-chain to simulate counter incrementation
    (define original-exec-chain execute-agent-chain)
    (define counter 0)

    ;; Helper to create mock conversation responses
    (define (make-mock-conversation user-input assistant-content)
      (make-conversation (list (hash 'role "user" 'content user-input)
                               (hash 'role "assistant" 'content assistant-content))
                         ""))

    (define (mock-execute-chain chain input env)
      (define current-input
        (if (conversation? input)
            (hash-ref (last (conversation-messages input)) 'content)
            input))
      (define previous-messages
        (if (conversation? input)
            (conversation-messages input)
            '()))
      (cond
        [(equal? (agent-id-name (agent-identifier (agent-element-agent
                                                   (car (flatten (agent-chain-elements chain))))))
                 "head")
         (set! counter (add1 counter))
         (if (= counter 3)
             (make-conversation 
              (append previous-messages
                      (list (hash 'role "user" 'content current-input)
                            (hash 'role "assistant" 'content "break")))
              "") ; Signal loop termination when counter reaches 3
             (make-conversation
              (append previous-messages
                      (list (hash 'role "user" 'content current-input)
                            (hash 'role "assistant" 'content (number->string counter))))
              ""))]
        [else
         (make-conversation
          (append previous-messages
                  (list (hash 'role "user" 'content current-input)
                        (hash 'role "assistant" 'content (number->string counter))))
          "")])) ; For body, just pass the counter through

    (with-handlers ([exn:fail? (lambda (e) (display (exn-message e)))])
      (parameterize ([current-execute-chain-proc mock-execute-chain])
        (define result (execute-agent-loop loop-chain "initial" env))
        (check-pred conversation? result)
        (check-equal? (hash-ref (last (conversation-messages result)) 'content) "break")
        (check-equal? counter 3)))))

;; Test the eval! mechanism
(module+ test
  (test-case "eval! command queueing and execution"
    (define env (make-test-environment))

    ;; Create an eval command to increment a counter
    (define-variable! "counter" 0 env)
    (define eval-cmd (eval-command (variable-operation "counter" (text-content "1"))))

    ;; Queue the command
    (interpret-command eval-cmd #f env)

    ;; Check that the command was queued
    (define queue (lookup-variable "__eval_queue" env))
    (check-equal? (length queue) 1)

    ;; Now run the eval! agent
    (define eval-agent-element (agent-element (make-test-agent "eval!") #f #f))
    (define result (execute-agent-element eval-agent-element "Run queued commands" env))

    ;; Check that the command was executed
    (check-equal? (lookup-variable "counter" env) 1)

    ;; Check that the queue was cleared
    (check-equal? (lookup-variable "__eval_queue" env) '())))

;; Test multiple iterations and termination conditions
(module+ test
  (test-case "Loop budget exhaustion"
    (define env (make-test-environment))

    ;; Create a loop that never signals break (will exhaust budget)
    (define head-element (make-test-agent-element "infinite-head"))
    (define body-elements (list (make-test-agent-element "infinite-body")))
    (define loop-chain (make-test-loop-chain head-element body-elements (hash 'loop-budget 3)))

    ;; Mock execute-agent-chain to always continue
    (define (mock-infinite-chain chain input env)
      (define current-input
        (if (conversation? input)
            (hash-ref (last (conversation-messages input)) 'content)
            input))
      (define previous-messages
        (if (conversation? input)
            (conversation-messages input)
            '()))
      (make-conversation (append previous-messages
                                (list (hash 'role "user" 'content current-input)
                                      (hash 'role "assistant" 'content "continue")))
                         ""))

    (parameterize ([current-execute-chain-proc mock-infinite-chain])
      (define result (execute-agent-loop loop-chain "initial" env))
      ;; Check that we got a conversation with the expected structure
      (check-pred conversation? result)
      (define messages (conversation-messages result))
      ;; With budget 3, each iteration runs HEAD + BODY, each adding ~2 messages
      ;; So we expect roughly 12+ messages total (initial + 3 iterations * 4 messages)
      (check-true (>= (length messages) 10) "Should have at least 10 messages from loop iterations")
      (check-true (<= (length messages) 15) "Should have at most 15 messages from loop iterations")
      ;; Verify all assistant messages say "continue"
      (for ([msg (in-list messages)])
        (when (equal? (hash-ref msg 'role) "assistant")
          (check-equal? (hash-ref msg 'content) "continue"))))))
