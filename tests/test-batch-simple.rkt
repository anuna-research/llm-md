#lang racket

;; @title Simplified Batch Processing Tests
;; @description Basic tests for batch processing module functions that actually exist

(require rackunit
         rackunit/text-ui
         "../src/llms/batch.rkt")

;; Test suite for batch processing module
(define batch-tests
  (test-suite "Batch Processing Module Tests"

    ;; Test batch request structure
    (test-case "Create batch request structure"
      (define params
        (hash 'model "gpt-3.5-turbo" 'messages (list (hash 'role "user" 'content "Hello"))))

      (define batch-req (batch-request "req-1" params))
      (check-true (batch-request? batch-req))
      (check-equal? (batch-request-custom-id batch-req) "req-1")
      (check-equal? (batch-request-params batch-req) params))

    ;; Test batch result structure
    (test-case "Create batch result structure"
      (define result (batch-result "req-1" 'success "response data" #f))
      (check-true (batch-result? result))
      (check-equal? (batch-result-custom-id result) "req-1")
      (check-equal? (batch-result-type result) 'success))

    ;; Test batch config structure
    (test-case "Create batch config structure"
      (define config
        (batch-config "/batch"
                      (λ (id) (format "/batch/~a" id))
                      (λ (id) (format "/batch/~a/results" id))
                      1000
                      10
                      24
                      30
                      (λ (reqs) (hash 'requests reqs))
                      (λ (resp) resp)
                      (λ (data) '())))
      (check-true (batch-config? config)))

    ;; Test anthropic batch config
    (test-case "Anthropic batch config"
      (define config anthropic-batch-config)
      (check-true (batch-config? config)))))

;; Run the tests
(run-tests batch-tests)
