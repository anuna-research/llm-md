#lang racket

(require rackunit
         "../src/llms/api.rkt"
         "../src/llms/providers.rkt"
         "../src/llms/models.rkt"
         "../src/llms/types.rkt"
         "../src/logging.rkt")

;; @title Smoke Tests for LLM Providers and Models
;; @description Tests real API calls to all providers and models with "Hello world"
;; @author LLM-MD Development Team

;; Helper function to check if API key is available
(define (api-key-available? provider)
  (define config (get-provider-config provider))
  (define api-key-env (provider-config-api-key-env config))
  (and (getenv api-key-env) #t))

;; Helper function to create test conversation
(define (make-test-conversation)
  (make-conversation
   (list (hash 'role "user" 'content "Please respond with exactly the word 'OK' and nothing else."))
   "You are a helpful assistant. Follow instructions precisely."))

;; Helper function to validate response
(define (valid-response? response)
  (and (string? response)
       (> (string-length response) 0)
       (not (string-prefix? response "ERROR:"))
       (string-contains? (string-upcase response) "OK")))

;; Test suite for OpenAI models
(test-suite "OpenAI Provider Smoke Tests"
  (when (api-key-available? 'openai)

    (test-case "GPT-4o-mini smoke test"
      (define conv (make-test-conversation))
      (define response (send-prompt 'openai conv #:model "gpt-4o-mini"))
      (check-pred valid-response? response)
      (printf "✓ OpenAI gpt-4o-mini: ~a\n" (substring response 0 (min 50 (string-length response)))))

    (test-case "GPT-3.5-turbo smoke test"
      (define conv (make-test-conversation))
      (define response (send-prompt 'openai conv #:model "gpt-3.5-turbo"))
      (check-pred valid-response? response)
      (printf "✓ OpenAI gpt-3.5-turbo: ~a\n"
              (substring response 0 (min 50 (string-length response)))))

    (test-case "O1-mini smoke test"
      (define conv (make-test-conversation))
      (define response (send-prompt 'openai conv #:model "o1-mini-2024-09-12"))
      (check-pred valid-response? response)
      (printf "✓ OpenAI o1-mini: ~a\n" (substring response 0 (min 50 (string-length response))))))

  (unless (api-key-available? 'openai)
    (printf "⚠ Skipping OpenAI tests - OPENAI_API_KEY not set\n")))

;; Test suite for Anthropic models
(test-suite "Anthropic Provider Smoke Tests"
  (when (api-key-available? 'anthropic)

    (test-case "Claude 3.5 Sonnet smoke test"
      (define conv (make-test-conversation))
      (define response (send-prompt 'anthropic conv #:model "claude-3-5-sonnet-20241022"))
      (check-pred valid-response? response)
      (printf "✓ Anthropic claude-3-5-sonnet: ~a\n"
              (substring response 0 (min 50 (string-length response)))))

    (test-case "Claude 3.5 Haiku smoke test"
      (define conv (make-test-conversation))
      (define response (send-prompt 'anthropic conv #:model "claude-3-5-haiku-20241022"))
      (check-pred valid-response? response)
      (printf "✓ Anthropic claude-3-5-haiku: ~a\n"
              (substring response 0 (min 50 (string-length response)))))

    (test-case "Claude 3 Haiku smoke test"
      (define conv (make-test-conversation))
      (define response (send-prompt 'anthropic conv #:model "claude-3-haiku-20240307"))
      (check-pred valid-response? response)
      (printf "✓ Anthropic claude-3-haiku: ~a\n"
              (substring response 0 (min 50 (string-length response))))))

  (unless (api-key-available? 'anthropic)
    (printf "⚠ Skipping Anthropic tests - ANTHROPIC_API_KEY not set\n")))

;; Test suite for Google models
(test-suite "Google Provider Smoke Tests"
  (when (api-key-available? 'google)

    (test-case "Gemini Pro smoke test"
      (define conv (make-test-conversation))
      (define response (send-prompt 'google conv #:model "gemini-pro"))
      (check-pred valid-response? response)
      (printf "✓ Google gemini-pro: ~a\n" (substring response 0 (min 50 (string-length response))))))

  (unless (api-key-available? 'google)
    (printf "⚠ Skipping Google tests - GOOGLE_API_KEY not set\n")))

;; Test suite for Mistral models
(test-suite "Mistral Provider Smoke Tests"
  (when (api-key-available? 'mistral)

    (test-case "Mistral medium smoke test"
      (define conv (make-test-conversation))
      (define response (send-prompt 'mistral conv #:model "mistral-medium"))
      (check-pred valid-response? response)
      (printf "✓ Mistral mistral-medium: ~a\n"
              (substring response 0 (min 50 (string-length response))))))

  (unless (api-key-available? 'mistral)
    (printf "⚠ Skipping Mistral tests - MISTRAL_API_KEY not set\n")))

;; Test suite for Cohere models
(test-suite "Cohere Provider Smoke Tests"
  (when (api-key-available? 'cohere)

    (test-case "Cohere command smoke test"
      (define conv (make-test-conversation))
      (define response (send-prompt 'cohere conv #:model "command"))
      (check-pred valid-response? response)
      (printf "✓ Cohere command: ~a\n" (substring response 0 (min 50 (string-length response))))))

  (unless (api-key-available? 'cohere)
    (printf "⚠ Skipping Cohere tests - COHERE_API_KEY not set\n")))

;; Test suite for Together AI models
(test-suite "Together AI Provider Smoke Tests"
  (when (api-key-available? 'together)

    (test-case "Together Mistral smoke test"
      (define conv (make-test-conversation))
      (define response (send-prompt 'together conv #:model "mistral-8x7b-instruct-v0.1"))
      (check-pred valid-response? response)
      (printf "✓ Together mistral-8x7b: ~a\n"
              (substring response 0 (min 50 (string-length response))))))

  (unless (api-key-available? 'together)
    (printf "⚠ Skipping Together AI tests - TOGETHER_API_KEY not set\n")))

;; Test suite for Perplexity models
(test-suite "Perplexity Provider Smoke Tests"
  (when (api-key-available? 'perplexity)

    (test-case "Perplexity Mixtral smoke test"
      (define conv (make-test-conversation))
      (define response (send-prompt 'perplexity conv #:model "mixtral-8x7b-instruct"))
      (check-pred valid-response? response)
      (printf "✓ Perplexity mixtral-8x7b: ~a\n"
              (substring response 0 (min 50 (string-length response))))))

  (unless (api-key-available? 'perplexity)
    (printf "⚠ Skipping Perplexity tests - PERPLEXITY_API_KEY not set\n")))

;; Test suite for Ollama (local models)
(test-suite "Ollama Provider Smoke Tests"
  (when (api-key-available? 'ollama)

    (test-case "Ollama llama2 smoke test"
      (define conv (make-test-conversation))
      (define response (send-prompt 'ollama conv #:model "llama2"))
      (check-pred valid-response? response)
      (printf "✓ Ollama llama2: ~a\n" (substring response 0 (min 50 (string-length response))))))

  (unless (api-key-available? 'ollama)
    (printf "⚠ Skipping Ollama tests - service not available or OLLAMA_API_KEY not set\n")))

;; Summary test to show which providers are available
(test-suite "Provider Availability Summary"

  (test-case "Check all provider API keys"
    (define providers '(openai anthropic google mistral cohere together perplexity ollama))

    (printf "\n=== Provider Availability Summary ===\n")
    (for ([provider providers])
      (if (api-key-available? provider)
          (printf "✓ ~a: API key available\n" provider)
          (printf "✗ ~a: API key not set\n" provider)))

    (define available-count (length (filter api-key-available? providers)))
    (define total-count (length providers))
    (printf "\nTotal: ~a/~a providers available\n" available-count total-count)
    (check-true (>= available-count 1) "At least one provider should be available for testing")))

;; Run all tests
(module+ test
  (printf "\n🧪 Starting LLM-MD Smoke Tests...\n\n"))
