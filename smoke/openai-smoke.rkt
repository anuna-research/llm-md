#lang racket

(require rackunit
         "../src/llms/api.rkt"
         "../src/llms/providers.rkt"
         "../src/llms/models.rkt"
         "../src/logging.rkt")

;; @title OpenAI Provider Smoke Tests
;; @description Comprehensive smoke tests for all OpenAI models

(define (api-key-available?)
  (and (getenv "OPENAI_API_KEY") #t))

(define (make-test-conversation)
  (make-conversation
   (list (hash 'role "user" 'content "Please respond with exactly the word 'OK' and nothing else."))
   "You are a helpful assistant. Follow instructions precisely."))

(define (valid-response? response)
  (and (string? response)
       (> (string-length response) 0)
       (not (string-prefix? response "ERROR:"))
       (string-contains? (string-upcase response) "OK")))

(define openai-models '("gpt-4o-mini" "gpt-5" "gpt-3.5-turbo"))

(module+ test
  (printf "\n🧪 OpenAI Smoke Tests\n")

  (if (api-key-available?)
      (for ([model openai-models])
        (test-case (format "OpenAI ~a smoke test" model)
          (printf "Testing OpenAI ~a... " model)
          (define conv (make-test-conversation))
          (define response (send-prompt 'openai conv #:model model #:max-tokens 10))
          (check-pred valid-response? response)
          (printf "✓ Response: '~a'\n" (string-trim response))))

      (test-case "OpenAI API key not available"
        (printf "⚠ Skipping OpenAI tests - OPENAI_API_KEY not set\n")
        (check-true #t "Skipped due to missing API key"))))
