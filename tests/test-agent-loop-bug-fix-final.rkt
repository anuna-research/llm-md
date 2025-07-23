#lang racket

#|
 @title{Agent Loop Bug Fix - Final Verification}
 @author{Anuna Research}
 @date{2025-01-23}

 This test demonstrates that the agent loop bug has been fixed.
 Each agent now uses its own inferred LLM provider instead of
 sharing the parent environment's provider.
|#

(require rackunit
         "../src/interpreter/environment.rkt"
         (prefix-in loop: "../src/interpreter/agent-loop.rkt")
         "../src/llms/api.rkt"
         "../src/parser/ast.rkt")

;; Track provider calls
(define call-log '())

(define (mock-send-prompt provider conversation #:model [model #f] . other-args)
  (define call-info (list (symbol->string provider) (format "~a" model)))
  (set! call-log (cons call-info call-log))
  "Mock response")

(define (clear-log!)
  (set! call-log '()))
(define (get-calls)
  (reverse call-log))

(module+ test
  (test-case "FIXED: Agent loop now uses different providers per agent"
    (clear-log!)

    ;; Parent environment uses one provider
    (define test-env (make-environment #f))
    (define-variable! "llm-provider" "mistral" test-env) ; Parent uses Mistral
    (define-variable! "var-contracts" (hash) test-env)
    (define-variable! "agent-contracts" (hash) test-env)
    (define-variable! "protocols" (hash "max-iterations" 1) test-env)
    (define-variable! "context_toml" (hash) test-env)

    ;; Create agents with names that should infer different providers
    (define gpt-agent (agent-element (agent (agent-id "gpt-researcher")) #f #f))
    (define claude-agent (agent-element (agent (agent-id "claude-reviewer")) #f #f))
    (define gemini-agent (agent-element (agent (agent-id "gemini-summarizer")) #f #f))

    (define loop-chain
      (agent-loop-chain gpt-agent (list claude-agent gemini-agent) (hash 'loop-budget 1)))

    (define (mock-exec-element element input env)
      (make-conversation (list (hash 'role "user" 'content input)
                               (hash 'role "assistant" 'content "response"))
                         ""))

    ;; Execute the loop
    (parameterize ([loop:current-send-prompt-proc mock-send-prompt])
      (define result (loop:execute-agent-loop loop-chain "Test prompt" test-env mock-exec-element))

      (check-pred conversation? result)

      ;; Verify the calls
      (define calls (get-calls))
      (printf "Provider calls: ~a~n" calls)

      ;; Should have 3 calls with different providers
      (check-equal? (length calls) 3 "Should make 3 provider calls")

      (when (= (length calls) 3)
        (define first-call (first calls))
        (define second-call (second calls))
        (define third-call (third calls))

        ;; Check providers are different and correctly inferred
        (check-equal? (first first-call) "openai" "First agent (gpt-researcher) should use OpenAI")
        (check-equal? (first second-call)
                      "anthropic"
                      "Second agent (claude-reviewer) should use Anthropic")
        (check-equal? (first third-call) "google" "Third agent (gemini-summarizer) should use Google")

        ;; Check models are appropriate for providers
        (check-equal? (second first-call) "gpt-4-turbo" "OpenAI should use gpt-4-turbo")
        (check-equal? (second second-call)
                      "claude-sonnet-4-20250514"
                      "Anthropic should use claude-sonnet-4")
        (check-equal? (second third-call) "gemini-1.5-pro" "Google should use gemini-1.5-pro")

        ;; Verify no agent used the parent's provider (mistral)
        (define used-providers (map first calls))
        (check-false (member "mistral" used-providers)
                     "No agent should fall back to parent's Mistral provider")

        ;; Verify all agents used different providers
        (define unique-providers (remove-duplicates used-providers))
        (check-equal? (length unique-providers) 3 "All 3 agents should use different providers"))))

  (test-case "Agent names without provider hints use parent provider"
    (clear-log!)

    ;; Test fallback behavior for generic names
    (define test-env (make-environment #f))
    (define-variable! "llm-provider" "anthropic" test-env)
    (define-variable! "var-contracts" (hash) test-env)
    (define-variable! "agent-contracts" (hash) test-env)
    (define-variable! "protocols" (hash "max-iterations" 1) test-env)
    (define-variable! "context_toml" (hash) test-env)

    ;; Generic agent names that don't hint at providers
    (define agent1 (agent-element (agent (agent-id "researcher")) #f #f))
    (define agent2 (agent-element (agent (agent-id "reviewer")) #f #f))

    (define loop-chain (agent-loop-chain agent1 (list agent2) (hash 'loop-budget 1)))

    (define (mock-exec-element element input env)
      (make-conversation (list (hash 'role "user" 'content input)
                               (hash 'role "assistant" 'content "response"))
                         ""))

    (parameterize ([loop:current-send-prompt-proc mock-send-prompt])
      (define result (loop:execute-agent-loop loop-chain "Test" test-env mock-exec-element))

      (define calls (get-calls))
      (printf "Generic agent calls: ~a~n" calls)

      ;; Both should use parent's provider (anthropic) since no provider hints
      (check-equal? (length calls) 2)
      (when (= (length calls) 2)
        (check-equal? (first (first calls)) "anthropic")
        (check-equal? (first (second calls)) "anthropic")))))
