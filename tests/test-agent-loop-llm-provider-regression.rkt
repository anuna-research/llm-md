#lang racket

#|
 @title{Agent Loop LLM Provider Regression Test}
 @author{Anuna Research}
 @date{2025-01-23}

 This module tests that agent loops correctly use the LLM provider and model
 defined in each agent's llm-md file, rather than using a single provider
 for all agents in the loop.
|#

(require rackunit
         "../src/interpreter/environment.rkt"
         (prefix-in loop: "../src/interpreter/agent-loop.rkt")
         "../src/interpreter/agent-definitions.rkt"
         "../src/interpreter/contracts.rkt"
         "../src/interpreter/types.rkt"
         "../src/llms/api.rkt"
         "../src/llms/types.rkt"
         "../src/parser/ast.rkt"
         "../src/parser/parser.rkt"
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

  ;; Return a mock response that includes provider and model info
  (format "Response from ~a using ~a" provider-str model-str))

;; Helper to create test agent elements from file paths
(define (make-agent-element-from-file file-path)
  (define current-dir (current-directory))
  (define absolute-path (path->string (build-path current-dir file-path)))
  (agent-element (node-reference (agent-id absolute-path)) #f #f))

;; Helper to clear the provider call log
(define (clear-provider-log!)
  (set! provider-call-log '()))

;; Helper to get provider calls in order (reverse since we cons)
(define (get-provider-calls)
  (reverse provider-call-log))

;; Test that agent loop uses correct providers for each agent
(module+ test
  (test-case "Agent loop uses correct LLM providers for each agent"
    (clear-provider-log!)

    ;; Set up test environment
    (define test-env (make-environment #f))

    ;; Define contracts for the loop
    (define var-contracts
      (hash
       "message"
       (variable-contract "message" "string" "The message to process" "shared" #f #f "" #f #f #f)))

    (define agent-contracts
      (hash "openai-agent"
            (agent-contract "openai-agent"
                            #f
                            "OpenAI agent"
                            '("message")
                            '("message")
                            '()
                            '()
                            (hash)
                            '()
                            '()
                            '()
                            60)
            "anthropic-agent"
            (agent-contract "anthropic-agent"
                            #f
                            "Anthropic agent"
                            '("message")
                            '("message")
                            '()
                            '()
                            (hash)
                            '()
                            '()
                            '()
                            60)))

    ;; Set up environment with contracts
    (define-variable! "var-contracts" var-contracts test-env)
    (define-variable! "agent-contracts" agent-contracts test-env)
    (define-variable! "protocols" (hash 'max-iterations 2) test-env)
    (define-variable! "context_toml"
                      (hash "contracts"
                            (hash "variables"
                                  (hash "message" (hash "type" "string" "scope" "shared" "init" ""))
                                  "agents"
                                  (hash "openai-agent"
                                        (hash "provides" '("message") "requires" '("message"))
                                        "anthropic-agent"
                                        (hash "provides" '("message") "requires" '("message")))
                                  "protocols"
                                  (hash "max-iterations" 2)))
                      test-env)

    ;; Create agent elements referencing the test agent files
    (define openai-agent-path "tests/agents/test-agent-openai.md")
    (define anthropic-agent-path "tests/agents/test-agent-anthropic.md")

    (define head-element (make-agent-element-from-file openai-agent-path))
    (define tail-elements (list (make-agent-element-from-file anthropic-agent-path)))

    ;; Create the agent loop
    (define loop-chain (agent-loop-chain head-element tail-elements (hash 'loop-budget 2)))

    ;; Mock agent execution function that just returns the input
    (define (mock-exec-agent-element element input env)
      ;; For this test, we just return a simple conversation
      (make-conversation (list (hash 'role "user" 'content (format "~a" input))
                               (hash 'role "assistant" 'content "{{@message = \"processed\"}}"))
                         ""))

    ;; Execute the loop with mocked send-prompt
    (parameterize ([loop:current-send-prompt-proc mock-send-prompt])
      (define result
        (loop:execute-agent-loop loop-chain "Test input" test-env mock-exec-agent-element))

      ;; Verify we got a conversation result
      (check-pred conversation? result)

      ;; Get the provider calls that were made
      (define calls (get-provider-calls))

      ;; Print calls for debugging
      (printf "Provider calls made: ~a~n" calls)

      ;; We expect 4 calls total: 2 iterations * (1 head + 1 tail) = 4 calls
      ;; Each iteration should call OpenAI for head and Anthropic for tail
      (check-equal? (length calls) 4 "Should make exactly 4 provider calls")

      ;; Check that the providers and models are correct
      ;; First iteration: OpenAI (head), then Anthropic (tail)
      (check-equal? (first calls) '("openai" "gpt-4") "First call should be to OpenAI GPT-4")
      (check-equal? (second calls)
                    '("anthropic" "claude-3-opus-20240229")
                    "Second call should be to Anthropic Claude Opus")

      ;; Second iteration: OpenAI (head), then Anthropic (tail)
      (check-equal? (third calls) '("openai" "gpt-4") "Third call should be to OpenAI GPT-4")
      (check-equal? (fourth calls)
                    '("anthropic" "claude-3-opus-20240229")
                    "Fourth call should be to Anthropic Claude Opus")

      ;; Verify that different providers were used (not all the same)
      (define unique-providers (remove-duplicates (map first calls)))
      (check-true (>= (length unique-providers) 2) "Should use at least 2 different providers")

      ;; Verify specific providers were called
      (check-true (member "openai" unique-providers) "Should call OpenAI provider")
      (check-true (member "anthropic" unique-providers) "Should call Anthropic provider"))))

;; Test with three different providers in a single iteration
(module+ test
  (test-case "Agent loop with three different providers in sequence"
    (clear-provider-log!)

    ;; Set up test environment
    (define test-env (make-environment #f))

    ;; Define contracts
    (define var-contracts
      (hash "data"
            (variable-contract "data" "string" "The data to process" "shared" #f #f "" #f #f #f)))

    (define agent-contracts
      (hash "openai-agent"
            (agent-contract "openai-agent"
                            #f
                            "OpenAI agent"
                            '("data")
                            '("data")
                            '()
                            '()
                            (hash)
                            '()
                            '()
                            '()
                            60)
            "anthropic-agent"
            (agent-contract "anthropic-agent"
                            #f
                            "Anthropic agent"
                            '("data")
                            '("data")
                            '()
                            '()
                            (hash)
                            '()
                            '()
                            '()
                            60)
            "gemini-agent"
            (agent-contract "gemini-agent"
                            #f
                            "Gemini agent"
                            '("data")
                            '("data")
                            '()
                            '()
                            (hash)
                            '()
                            '()
                            '()
                            60)))

    ;; Set up environment with contracts
    (define-variable! "var-contracts" var-contracts test-env)
    (define-variable! "agent-contracts" agent-contracts test-env)
    (define-variable! "protocols" (hash 'max-iterations 1) test-env)
    (define-variable! "context_toml"
                      (hash "contracts"
                            (hash "variables"
                                  (hash "data" (hash "type" "string" "scope" "shared" "init" ""))
                                  "agents"
                                  (hash "openai-agent"
                                        (hash "provides" '("data") "requires" '("data"))
                                        "anthropic-agent"
                                        (hash "provides" '("data") "requires" '("data"))
                                        "gemini-agent"
                                        (hash "provides" '("data") "requires" '("data")))
                                  "protocols"
                                  (hash "max-iterations" 1)))
                      test-env)

    ;; Create three different agents
    (define head-element (make-agent-element-from-file "tests/agents/test-agent-openai.md"))
    (define tail-elements
      (list (make-agent-element-from-file "tests/agents/test-agent-anthropic.md")
            (make-agent-element-from-file "tests/agents/test-agent-gemini.md")))

    ;; Create the agent loop
    (define loop-chain (agent-loop-chain head-element tail-elements (hash 'loop-budget 1)))

    ;; Mock agent execution function
    (define (mock-exec-agent-element element input env)
      (make-conversation (list (hash 'role "user" 'content (format "~a" input))
                               (hash 'role "assistant" 'content "{{@data = \"processed\"}}"))
                         ""))

    ;; Execute the loop
    (parameterize ([loop:current-send-prompt-proc mock-send-prompt])
      (define result
        (loop:execute-agent-loop loop-chain "Test input" test-env mock-exec-agent-element))

      (check-pred conversation? result)

      (define calls (get-provider-calls))
      (printf "Three-provider test calls: ~a~n" calls)

      ;; Should have 3 calls: 1 head + 2 tail agents
      (check-equal? (length calls) 3 "Should make exactly 3 provider calls")

      ;; Check each provider is called with correct model
      (check-equal? (first calls) '("openai" "gpt-4") "First call should be OpenAI GPT-4")
      (check-equal? (second calls)
                    '("anthropic" "claude-3-opus-20240229")
                    "Second call should be Anthropic Claude Opus")
      (check-equal? (third calls)
                    '("google" "gemini-1.5-pro")
                    "Third call should be Google Gemini Pro")

      ;; Verify all three providers were used
      (define unique-providers (remove-duplicates (map first calls)))
      (check-equal? (length unique-providers) 3 "Should use exactly 3 different providers")
      (check-true (member "openai" unique-providers))
      (check-true (member "anthropic" unique-providers))
      (check-true (member "google" unique-providers)))))

;; Test that demonstrates the bug - all agents use same provider
(module+ test
  (test-case "EXPECTED TO FAIL: Current implementation bug - all agents use same provider"
    (clear-provider-log!)

    ;; This test is expected to fail with current implementation
    ;; It will pass when the bug is fixed

    (define test-env (make-environment #f))

    ;; Set up minimal contracts
    (define-variable! "var-contracts" (hash) test-env)
    (define-variable! "agent-contracts" (hash) test-env)
    (define-variable! "protocols" (hash 'max-iterations 1) test-env)
    (define-variable! "context_toml" (hash) test-env)

    (define head-element (make-agent-element-from-file "tests/agents/test-agent-openai.md"))
    (define tail-elements
      (list (make-agent-element-from-file "tests/agents/test-agent-anthropic.md")))

    (define loop-chain (agent-loop-chain head-element tail-elements (hash 'loop-budget 1)))

    (define (mock-exec-agent-element element input env)
      (make-conversation (list (hash 'role "user" 'content (format "~a" input))
                               (hash 'role "assistant" 'content "response"))
                         ""))

    ;; Execute with current implementation
    (parameterize ([loop:current-send-prompt-proc mock-send-prompt])
      (define result
        (loop:execute-agent-loop loop-chain "Test input" test-env mock-exec-agent-element))

      (define calls (get-provider-calls))
      (printf "Bug demonstration calls: ~a~n" calls)

      ;; With the bug, all calls will use the same provider/model
      ;; This assertion should FAIL with current implementation
      (define unique-providers (remove-duplicates (map first calls)))
      (check-true
       (> (length unique-providers) 1)
       "BUG: All agents are using the same provider instead of their configured providers"))))

;; Helper test to verify our test setup is working
(module+ test
  (test-case "Verify test agent files can be parsed"
    ;; Test that our agent files are valid and parseable
    (define test-files
      '("tests/agents/test-agent-openai.md" "tests/agents/test-agent-anthropic.md"
                                            "tests/agents/test-agent-gemini.md"))

    (for ([file-path test-files])
      (check-true (file-exists? file-path) (format "Test agent file should exist: ~a" file-path))

      ;; Try to parse each file
      (with-handlers ([exn:fail?
                       (lambda (e)
                         (fail (format "Failed to parse ~a: ~a" file-path (exn-message e))))])
        (call-with-input-file
         file-path
         (lambda (input-port)
           (define-values (ast start-pos end-pos) (parse-llm-md input-port))
           (check-pred llm-md-file? ast (format "Should parse valid AST from ~a" file-path))))))))
