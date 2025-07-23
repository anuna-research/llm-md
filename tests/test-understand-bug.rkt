#lang racket

#|
 @title{Understand the Bug Test}
 @author{Anuna Research}
 @date{2025-01-23}

 Let's add debugging to understand exactly what configs are resolved
|#

(require rackunit
         "../src/interpreter/environment.rkt"
         (prefix-in loop: "../src/interpreter/agent-loop.rkt")
         "../src/interpreter/agent-definitions.rkt"
         "../src/llms/api.rkt"
         "../src/parser/ast.rkt")

;; Mock send-prompt with detailed logging
(define (mock-send-prompt provider conversation #:model [model #f] . other-args)
  (printf "SEND-PROMPT: provider=~a model=~a~n" provider model)
  "Mock response")

(module+ test
  (test-case "Understand what configs are resolved"

    ;; Create test environment - parent uses OpenAI
    (define test-env (make-environment #f))
    (define-variable! "llm-provider" "openai" test-env) ; Parent uses OpenAI!
    (define-variable! "llm-model" "gpt-3.5-turbo" test-env)
    (define-variable! "system" "Parent system message" test-env)
    (define-variable! "var-contracts" (hash) test-env)
    (define-variable! "agent-contracts" (hash) test-env)
    (define-variable! "protocols" (hash "max-iterations" 1) test-env)
    (define-variable! "context_toml" (hash) test-env)

    ;; Create agents with different names
    (define agent1 (agent-element (agent (agent-id "openai-agent")) #f #f))
    (define agent2 (agent-element (agent (agent-id "anthropic-agent")) #f #f))

    (define loop-chain (agent-loop-chain agent1 (list agent2) (hash 'loop-budget 1)))

    ;; Mock exec-agent-element to see what happens when configs aren't found
    (define (debug-exec-agent-element element input env)
      (define agent-name (agent-id-name (agent-identifier (agent-element-agent element))))
      (printf "FALLBACK exec-agent-element called for: ~a~n" agent-name)

      ;; This will use the parent environment's provider - that's the bug!
      (define provider-str (lookup-variable/default "llm-provider" env "anthropic"))
      (define provider (string->symbol provider-str))
      (define model (lookup-variable/default "llm-model" env "default-model"))

      (printf "FALLBACK using parent env provider: ~a model: ~a~n" provider model)

      ;; Call send-prompt directly
      ((loop:current-send-prompt-proc) provider
                                       (make-conversation (list (hash 'role "user" 'content input))
                                                          "")
                                       #:model model)

      (make-conversation (list (hash 'role "user" 'content input)
                               (hash 'role "assistant" 'content "response"))
                         ""))

    (printf "Parent env provider: ~a~n" (lookup-variable "llm-provider" test-env))

    (parameterize ([loop:current-send-prompt-proc mock-send-prompt])
      (define result
        (loop:execute-agent-loop loop-chain "Test input" test-env debug-exec-agent-element))

      (printf "Test completed~n"))))
