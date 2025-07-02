#lang racket

;; @title Agent Chain with Custom Provider Tests
;; @description Tests executing agent chains with custom providers
;; @author Anuna Research

(require rackunit
         (only-in "../../src/llms/custom-providers.rkt"
                  register-custom-provider!
                  register-custom-model!
                  clear-custom-providers!)
         (only-in "../../src/llms/api.rkt"
                  current-send-prompt-proc
                  conversation-messages
                  conversation-system-message)
         "../../src/llms/types.rkt"
         "../../src/llms/api.rkt"
         "../../src/interpreter/agent-definitions.rkt"
         "../../src/interpreter/agent-chain.rkt"
         "../../src/interpreter/environment.rkt"
         "../../src/parser/ast.rkt"
         "../../src/logging.rkt")

;; Mock send-prompt that includes context in response
(define (mock-send-prompt provider-or-urn
                          conv
                          #:model [model #f]
                          #:streaming? [streaming? #f]
                          #:temperature [temperature #f]
                          #:max-tokens [max-tokens #f])
  (define provider
    (if (llm-urn? provider-or-urn)
        (llm-urn-provider provider-or-urn)
        provider-or-urn))

  (define effective-model
    (if (llm-urn? provider-or-urn)
        (llm-urn-model provider-or-urn)
        model))

  (define user-content
    (let ([msgs (conversation-messages conv)])
      (if (null? msgs)
          "No content"
          (hash-ref (car (reverse msgs)) 'content))))

  (format "Provider: ~a\nModel: ~a\nInput: ~a\nResponse: This is a response from the test provider."
          provider
          effective-model
          user-content))
;; Setup and test functions
(module+ test
  (test-case "Complex agent chain with custom providers"
    (clear-custom-providers!)
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      ;; 1. Register test provider and models
      (define test-provider-config
        (hash 'name
              "test-chain-provider"
              'endpoint
              "https://test-provider.example/api"
              'api_key_env
              "TEST_PROVIDER_API_KEY"))

      (define provider-sym (register-custom-provider! test-provider-config))

      (define test-model-1-config
        (hash 'name
              "test-summarizer"
              'provider
              "test-chain-provider"
              'context_window
              8192
              'request_parameters
              (hash 'temperature 0.3)))

      (define test-model-2-config
        (hash 'name
              "test-analyzer"
              'provider
              "test-chain-provider"
              'context_window
              16384
              'request_parameters
              (hash 'temperature 0.7)))

      (register-custom-model! provider-sym test-model-1-config)
      (register-custom-model! provider-sym test-model-2-config)

      ;; 2. Create an environment with agent definitions
      (define env (make-environment #f))
      (define agents-hash (make-hash))

      (hash-set! agents-hash
                 "summarizer"
                 (hash 'provider
                       'test-chain-provider
                       'model
                       "test-summarizer"
                       'system_message
                       "You are a summarization assistant."
                       'parameters
                       (hash)))

      (hash-set! agents-hash
                 "analyzer"
                 (hash 'provider
                       'test-chain-provider
                       'model
                       "test-analyzer"
                       'system_message
                       "You are an analysis assistant."
                       'parameters
                       (hash)))

      (define-variable! "agents" agents-hash env)

      ;; 3. Create and execute a chain with multiple agents and operations
      (define chain
        (agent-chain ;; First summarize
         (list (agent-element (agent (agent-id "summarizer")) #f #f)
               ;; Then send to two separate analyzers (fan-out)
               (agent-element (agent (agent-id "analyzer")) (operation 'fan-out) #f)
               (agent-element (agent (agent-id "analyzer")) #f #f)
               ;; Combine the analyses (fan-in)
               (agent-element (agent (agent-id "summarizer")) (operation 'fan-in) #f))))

      (define result (execute-agent-chain chain "This is a test input for the agent chain." env))

      ;; 4. Verify the result
      (check-pred conversation? result)
      (define last-msg (last (conversation-messages result)))
      (define content (hash-ref last-msg 'content))
      (check-regexp-match #rx"Provider: test-chain-provider" content)
      (check-regexp-match #rx"Model: test-summarizer" content)))

  (test-case "Agent chain with URN-specified models"
    (clear-custom-providers!)
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      ;; Create an environment with URN variables
      (define env (make-environment #f))
      (define-variable! "test-urn" "urn:llm:test-chain-provider:test-summarizer" env)

      ;; Create a chain that uses the URN reference
      (define chain (agent-chain (list (agent-element (node-reference (agent-id "test-urn")) #f #f))))

      (define result (execute-agent-chain chain "Testing URN reference." env))

      ;; Verify the result
      (check-pred conversation? result)
      (define last-msg (last (conversation-messages result)))
      (define content (hash-ref last-msg 'content))
      (check-regexp-match #rx"Provider: test-chain-provider" content)
      (check-regexp-match #rx"Model: test-summarizer" content)))

  (test-case "Nested agent chains with custom providers"
    (clear-custom-providers!)
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      ;; Create nested chains
      (define inner-chain (agent-chain (list (agent-element (agent (agent-id "summarizer")) #f #f))))

      (define outer-chain
        (agent-chain (list (agent-element (agent (agent-id "analyzer")) #f #f)
                           (agent-element inner-chain #f #f))))

      ;; Create environment with agent definitions
      (define env (make-environment #f))
      (define agents-hash (make-hash))

      (hash-set! agents-hash
                 "summarizer"
                 (hash 'provider
                       'test-chain-provider
                       'model
                       "test-summarizer"
                       'system_message
                       "You are a summarization assistant."
                       'parameters
                       (hash)))

      (hash-set! agents-hash
                 "analyzer"
                 (hash 'provider
                       'test-chain-provider
                       'model
                       "test-analyzer"
                       'system_message
                       "You are an analysis assistant."
                       'parameters
                       (hash)))

      (define-variable! "agents" agents-hash env)

      ;; Execute the nested chain
      (define result (execute-agent-chain outer-chain "Testing nested chains." env))

      ;; Verify the result reflects the inner chain's execution
      (check-pred conversation? result)
      (define last-msg (last (conversation-messages result)))
      (define content (hash-ref last-msg 'content))
      (check-regexp-match #rx"Provider: test-chain-provider" content)
      (check-regexp-match #rx"Model: test-summarizer" content))))
