#lang racket

;; @title Working LLM Providers Tests
;; @description Tests for the LLM providers module

(require rackunit
         rackunit/text-ui
         "../src/llms/providers.rkt"
         "../src/llms/types.rkt")

;; Test suite for providers coverage
(define providers-working-tests
  (test-suite "Working LLM Providers Tests"

    ;; Test provider-configs hash access
    (test-case "provider-configs contains expected providers"
      (check-true (hash-has-key? provider-configs 'openai))
      (check-true (hash-has-key? provider-configs 'anthropic))
      (check-true (hash-has-key? provider-configs 'google)))

    ;; Test get-provider-config with symbols
    (test-case "get-provider-config with valid provider symbols"
      (define openai-config (get-provider-config 'openai))
      (check-true (provider-config? openai-config))

      (define anthropic-config (get-provider-config 'anthropic))
      (check-true (provider-config? anthropic-config))

      (define google-config (get-provider-config 'google))
      (check-true (provider-config? google-config)))

    ;; Test get-provider-config with LLM URNs
    (test-case "get-provider-config with LLM URNs"
      (define openai-urn (llm-urn 'openai "gpt-4"))
      (define config (get-provider-config openai-urn))
      (check-true (provider-config? config)))

    ;; Test get-provider-config with invalid providers
    (test-case "get-provider-config with invalid provider"
      (check-exn exn:fail? (λ () (get-provider-config 'nonexistent-provider))))

    ;; Test get-provider-rate-limits
    (test-case "get-provider-rate-limits with valid providers"
      (define openai-limits (get-provider-rate-limits 'openai))
      (check-true (provider-rate-limits? openai-limits))

      (define anthropic-limits (get-provider-rate-limits 'anthropic))
      (check-true (provider-rate-limits? anthropic-limits))

      (define google-limits (get-provider-rate-limits 'google))
      (check-true (provider-rate-limits? google-limits)))

    ;; Test get-provider-rate-limits with invalid provider
    (test-case "get-provider-rate-limits with invalid provider"
      (check-exn exn:fail? (λ () (get-provider-rate-limits 'nonexistent-provider))))

    ;; Test get-provider-features
    (test-case "get-provider-features with valid providers"
      (define openai-features (get-provider-features 'openai))
      (check-true (list? openai-features))
      (check-true (> (length openai-features) 0))

      (define anthropic-features (get-provider-features 'anthropic))
      (check-true (list? anthropic-features))

      (define google-features (get-provider-features 'google))
      (check-true (list? google-features)))

    ;; Test get-provider-features with invalid provider
    (test-case "get-provider-features with invalid provider"
      (check-exn exn:fail? (λ () (get-provider-features 'nonexistent-provider))))

    ;; Test get-available-models
    (test-case "get-available-models with valid providers"
      (define openai-models (get-available-models 'openai))
      (check-true (list? openai-models))
      (check-true (> (length openai-models) 0))

      (define anthropic-models (get-available-models 'anthropic))
      (check-true (list? anthropic-models))

      (define google-models (get-available-models 'google))
      (check-true (list? google-models)))

    ;; Test get-available-models with invalid provider
    (test-case "get-available-models with invalid provider"
      (check-exn exn:fail? (λ () (get-available-models 'nonexistent-provider))))

    ;; Test valid-model? function
    (test-case "valid-model? with various combinations"
      (check-true (valid-model? 'openai "gpt-4"))
      (check-false (valid-model? 'openai "nonexistent-model"))
      (check-false (valid-model? 'nonexistent-provider "any-model")))

    ;; Test provider configuration components
    (test-case "provider config structure validation"
      (define config (get-provider-config 'openai))

      ;; Test headers function
      (define headers-fn (provider-config-headers-fn config))
      (define headers (headers-fn "test-api-key"))
      (check-true (list? headers))
      (check-true (> (length headers) 0))

      ;; Test format request function
      (define format-fn (provider-config-format-request-fn config))
      (define messages (list (hash 'role "user" 'content "Hello")))
      (define request (format-fn messages "You are helpful" "gpt-4"))
      (check-true (hash? request))

      ;; Test parse response function
      (define parse-fn (provider-config-parse-response-fn config))
      (define mock-response (hash 'choices (list (hash 'message (hash 'content "Hello back!")))))
      (define parsed (parse-fn mock-response))
      (check-equal? parsed "Hello back!")

      ;; Test other config fields
      (check-true (list? (provider-config-supported-types config)))
      (check-true (string? (provider-config-api-version config)))
      (check-true (provider-rate-limits? (provider-config-rate-limits config)))
      (check-true (boolean? (provider-config-supports-streaming? config)))
      (check-true (procedure? (provider-config-token-counter config)))
      (check-true (list? (provider-config-features config))))

    ;; Test specific provider features
    (test-case "specific provider features"
      (define openai-features (get-provider-features 'openai))
      (check-true (list? openai-features))
      (check-true (> (length openai-features) 3))

      (define nomic-features (get-provider-features 'nomic))
      (check-true (list? nomic-features))
      (check-true (> (length nomic-features) 0))

      (define stability-features (get-provider-features 'stability))
      (check-true (list? stability-features))
      (check-true (> (length stability-features) 0)))

    ;; Test token counter functions
    (test-case "token counter functionality"
      (define config (get-provider-config 'openai))
      (define token-counter (provider-config-token-counter config))

      (check-equal? (token-counter "") 0)
      (check-true (> (token-counter "Hello world") 0)))

    ;; Test error handling in response parsing
    (test-case "response parsing error handling"
      (define config (get-provider-config 'openai))
      (define parse-fn (provider-config-parse-response-fn config))

      ;; Test with malformed response
      (check-exn exn:fail? (λ () (parse-fn (hash)))))))

;; Run the working tests
(run-tests providers-working-tests)
