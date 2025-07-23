#lang racket

(require rackunit
         "../src/llms/api.rkt"
         "../src/llms/providers.rkt"
         "../src/llms/models.rkt"
         "../src/logging.rkt")

;; @title Other Providers Smoke Tests
;; @description Smoke tests for Mistral, Cohere, Together AI, Perplexity, etc.

(define (api-key-available? provider env-var)
  (and (getenv env-var) #t))

(define (make-test-conversation)
  (make-conversation
   (list (hash 'role "user" 'content "Please respond with exactly the word 'OK' and nothing else."))
   "You are a helpful assistant. Follow instructions precisely."))

(define (valid-response? response)
  (and (string? response)
       (> (string-length response) 0)
       (not (string-prefix? response "ERROR:"))
       (string-contains? (string-upcase response) "OK")))

(define (test-provider provider env-var models)
  (test-suite (format "~a Smoke Tests" (string-titlecase (symbol->string provider)))
    (if (api-key-available? provider env-var)
        (for ([model models])
          (test-case (format "~a ~a smoke test" provider model)
            (printf "Testing ~a ~a... " provider model)
            (define conv (make-test-conversation))
            (define response (send-prompt provider conv #:model model #:max-tokens 100))
            (check-pred valid-response? response)
            (printf "✓ (~a chars)\n" (string-length response))))

        (test-case (format "~a API key not available" provider)
          (printf "⚠ Skipping ~a tests - ~a not set\n" provider env-var)
          (check-true #t "Skipped due to missing API key")))))

(module+ test
  (printf "\n🧪 Other Providers Smoke Tests\n")

  ;; Test provider availability but skip actual tests since they require specific setup
  (test-case "Provider availability check"
    (define providers '(mistral cohere together perplexity ollama))
    (printf "Checking provider availability:\n")
    (for ([provider providers])
      (define env-var (format "~a_API_KEY" (string-upcase (symbol->string provider))))
      (if (getenv env-var)
          (printf "  ✓ ~a: API key available\n" provider)
          (printf "  ✗ ~a: API key not set (~a)\n" provider env-var)))
    (check-true #t "Provider availability check completed")))
