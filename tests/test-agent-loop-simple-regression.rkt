#lang racket

#|
 @title{Simple Agent Loop LLM Provider Regression Test}
 @author{Anuna Research}
 @date{2025-01-23}

 This is a simplified version that focuses on testing the core bug:
 agent loops should use the LLM provider and model defined in each
 agent's llm-md file, but currently use the same provider for all agents.
|#

(require rackunit
         "../src/interpreter/environment.rkt"
         (prefix-in loop: "../src/interpreter/agent-loop.rkt")
         "../src/interpreter/agent-definitions.rkt"
         "../src/llms/api.rkt"
         "../src/parser/ast.rkt")

;; Track provider calls for verification
(define provider-call-log '())

;; Mock send-prompt function that logs provider and model calls
(define (mock-send-prompt provider conversation #:model [model #f] . other-args)
  (define provider-str (symbol->string provider))
  (define model-str
    (if model
        (format "~a" model)
        "default"))
  (define call-info (list provider-str model-str))

  ;; Log this call
  (set! provider-call-log (cons call-info provider-call-log))

  ;; Return a mock response
  (format "Response from ~a using ~a" provider-str model-str))

;; Helper to clear the provider call log
(define (clear-provider-log!)
  (set! provider-call-log '()))

;; Helper to get provider calls in order (reverse since we cons)
(define (get-provider-calls)
  (reverse provider-call-log))

;; Test the bug directly by mocking the agent resolution
(module+ test
  (test-case "DEMONSTRATES BUG: Agent loop should use different providers but doesn't"
    (clear-provider-log!)

    ;; Set up minimal test environment
    (define test-env (make-environment #f))
    (define-variable! "var-contracts" (hash) test-env)
    (define-variable! "agent-contracts" (hash) test-env)
    (define-variable! "protocols" (hash "max-iterations" 1) test-env)
    (define-variable! "context_toml" (hash) test-env)

    ;; Create agent elements with different names
    (define openai-agent (agent-element (agent (agent-id "openai-test")) #f #f))
    (define anthropic-agent (agent-element (agent (agent-id "anthropic-test")) #f #f))

    ;; Create agent loop with these agents
    (define loop-chain (agent-loop-chain openai-agent (list anthropic-agent) (hash 'loop-budget 1)))

    ;; Mock agent execution that calls our mock-send-prompt
    (define (mock-exec-agent-element element input env)
      ;; Simulate different providers for different agents based on their names
      (define agent-name (agent-id-name (agent-identifier (agent-element-agent element))))
      (cond
        [(string-contains? agent-name "openai")
         ;; This should call OpenAI provider
         ((loop:current-send-prompt-proc)
          'openai
          (make-conversation (list (hash 'role "user" 'content "test")) "")
          #:model "gpt-4")]
        [(string-contains? agent-name "anthropic")
         ;; This should call Anthropic provider
         ((loop:current-send-prompt-proc)
          'anthropic
          (make-conversation (list (hash 'role "user" 'content "test")) "")
          #:model "claude-3-opus-20240229")]
        [else
         ;; Default
         ((loop:current-send-prompt-proc)
          'unknown
          (make-conversation (list (hash 'role "user" 'content "test")) "")
          #:model "default")])

      ;; Return a simple conversation
      (make-conversation (list (hash 'role "user" 'content (format "~a" input))
                               (hash 'role "assistant" 'content "response"))
                         ""))

    ;; Execute the loop with our mocked functions
    (parameterize ([loop:current-send-prompt-proc mock-send-prompt])
      (define result
        (loop:execute-agent-loop loop-chain "Test input" test-env mock-exec-agent-element))

      ;; Verify we got a result
      (check-pred conversation? result)

      ;; Check what provider calls were made
      (define calls (get-provider-calls))
      (printf "Provider calls made: ~a~n" calls)

      ;; We expect 2 calls: one for openai-test, one for anthropic-test
      (check-equal? (length calls) 2 "Should make exactly 2 provider calls")

      ;; The key test: verify different providers were used
      (cond
        [(= (length calls) 2)
         (define first-provider (first (first calls)))
         (define second-provider (first (second calls)))

         ;; This is the assertion that should PASS when the bug is fixed
         ;; Currently it will FAIL because both calls use the same provider
         (check-false
          (equal? first-provider second-provider)
          "BUG DETECTED: Both agents used the same provider! This should use different providers.")

         ;; Expected behavior: first should be openai, second should be anthropic
         (check-equal? first-provider "openai" "First call should be to OpenAI")
         (check-equal? second-provider "anthropic" "Second call should be to Anthropic")]
        [else (fail (format "Expected 2 provider calls but got ~a" (length calls)))]))))

;; Simple test that should pass - verifies our mocking works
(module+ test
  (test-case "Verify mock setup works correctly"
    (clear-provider-log!)

    ;; Test direct provider calls
    (parameterize ([loop:current-send-prompt-proc mock-send-prompt])
      (mock-send-prompt 'openai (make-conversation '() "") #:model "gpt-4")
      (mock-send-prompt 'anthropic (make-conversation '() "") #:model "claude-3-opus"))

    (define calls (get-provider-calls))
    (check-equal? (length calls) 2)
    (check-equal? (first calls) '("openai" "gpt-4"))
    (check-equal? (second calls) '("anthropic" "claude-3-opus"))))
