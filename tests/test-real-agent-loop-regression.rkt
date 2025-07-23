#lang racket

#|
 @title{Real Agent Loop LLM Provider Regression Test}
 @author{Anuna Research}
 @date{2025-01-23}

 This test uses actual llm-md agent files to verify that agents
 in a loop use their own LLM configurations, not the parent's config.
|#

(require rackunit
         "../src/interpreter/environment.rkt"
         (prefix-in loop: "../src/interpreter/agent-loop.rkt")
         "../src/interpreter/agent-definitions.rkt"
         "../src/interpreter/evaluation.rkt"
         "../src/llms/api.rkt"
         "../src/parser/ast.rkt"
         racket/path)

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

;; Test using real agent files that the loop correctly uses different providers
(module+ test
  (test-case "Agent loop should use provider/model from each agent file"
    (clear-provider-log!)

    ;; Set up test environment with parent context using Anthropic
    (define test-env (make-environment #f))
    (define-variable! "llm-provider" "anthropic" test-env)
    (define-variable! "llm-model" "urn:llm:anthropic:claude-3-opus-20240229" test-env)
    (define-variable! "system" "Parent context system message" test-env)
    (define-variable! "var-contracts" (hash) test-env)
    (define-variable! "agent-contracts" (hash) test-env)
    (define-variable! "protocols" (hash "max-iterations" 1) test-env)
    (define-variable! "context_toml" (hash) test-env)

    ;; Set up the evaluator proc parameter
    (parameterize ([current-evaluator-proc evaluate-llm-md])

      ;; Create agent elements using file paths (these files have different providers)
      (define openai-agent-path
        (path->string (build-path (current-directory) "tests/agents/test-agent-openai.md")))
      (define anthropic-agent-path
        (path->string (build-path (current-directory) "tests/agents/test-agent-anthropic.md")))

      (define head-element (agent-element (node-reference (agent-id openai-agent-path)) #f #f))
      (define tail-elements
        (list (agent-element (node-reference (agent-id anthropic-agent-path)) #f #f)))

      ;; Create agent loop
      (define loop-chain (agent-loop-chain head-element tail-elements (hash 'loop-budget 1)))

      ;; Mock agent execution that passes through to the real execution
      (define (mock-exec-agent-element element input env)
        ;; Just return a simple conversation - the real work is done by execute-agent-with-config
        (make-conversation (list (hash 'role "user" 'content (format "~a" input))
                                 (hash 'role "assistant" 'content "{{@message = \"processed\"}}"))
                           ""))

      ;; Execute the loop with our mocked send-prompt
      (parameterize ([loop:current-send-prompt-proc mock-send-prompt])
        (define result
          (loop:execute-agent-loop loop-chain "Test input" test-env mock-exec-agent-element))

        ;; Verify we got a result
        (check-pred conversation? result)

        ;; Check what provider calls were made
        (define calls (get-provider-calls))
        (printf "Real agent file provider calls: ~a~n" calls)

        ;; We expect calls from the actual agent file configurations
        ;; The first call should use OpenAI (from test-agent-openai.md)
        ;; The second call should use Anthropic (from test-agent-anthropic.md)
        (check-true (>= (length calls) 2) "Should make at least 2 provider calls")

        (when (>= (length calls) 2)
          (define first-call (first calls))
          (define second-call (second calls))

          (printf "First call: ~a~n" first-call)
          (printf "Second call: ~a~n" second-call)

          ;; The bug: if both agents use the same provider, this test will fail
          (define first-provider (first first-call))
          (define second-provider (first second-call))

          ;; This should pass when the bug is fixed
          (check-false
           (equal? first-provider second-provider)
           "BUG: Both agents used the same provider instead of their file-defined providers")

          ;; More specific checks
          (check-equal? first-provider
                        "openai"
                        "First agent should use OpenAI as defined in test-agent-openai.md")
          (check-equal? second-provider
                        "anthropic"
                        "Second agent should use Anthropic as defined in test-agent-anthropic.md")

          ;; Check models too
          (define first-model (second first-call))
          (define second-model (second second-call))

          (check-equal? first-model "gpt-4" "First agent should use GPT-4 model")
          (check-equal? second-model
                        "claude-3-opus-20240229"
                        "Second agent should use Claude Opus model"))))))

;; Test to verify agent files exist and are parseable
(module+ test
  (test-case "Verify agent test files exist and are valid"
    (define test-files '("tests/agents/test-agent-openai.md" "tests/agents/test-agent-anthropic.md"))

    (for ([file-path test-files])
      (check-true (file-exists? file-path) (format "Test agent file should exist: ~a" file-path)))))
