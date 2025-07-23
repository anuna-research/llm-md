#lang racket

(require rackunit
         "../src/llms/api.rkt"
         "../src/llms/providers.rkt"
         "../src/llms/models.rkt"
         "../src/logging.rkt")

;; @title Anthropic Provider Smoke Tests
;; @description Comprehensive smoke tests for all Anthropic Claude models

(define (api-key-available?)
  (and (getenv "ANTHROPIC_API_KEY") #t))

(define (make-test-conversation)
  (make-conversation
   (list (hash 'role "user" 'content "Please respond with exactly the word 'OK' and nothing else."))
   "You are a helpful assistant. Follow instructions precisely."))

(define (valid-response? response)
  (and (string? response)
       (> (string-length response) 0)
       (not (string-prefix? response "ERROR:"))
       (string-contains? (string-upcase response) "OK")))

(define anthropic-models '("claude-3-5-haiku-20241022" "claude-3-haiku-20240307"))

(module+ test
  (printf "\n🧪 Anthropic Smoke Tests\n")

  (if (api-key-available?)
      (for ([model anthropic-models])
        (test-case (format "Anthropic ~a smoke test" model)
          (printf "Testing Anthropic ~a... " model)
          (define conv (make-test-conversation))
          (define response (send-prompt 'anthropic conv #:model model #:max-tokens 10))
          (check-pred valid-response? response)
          (printf "✓ Response: '~a'\n" (string-trim response))))

      (test-case "Anthropic API key not available"
        (printf "⚠ Skipping Anthropic tests - ANTHROPIC_API_KEY not set\n")
        (check-true #t "Skipped due to missing API key"))))
