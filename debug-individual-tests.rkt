#lang racket

(require rackunit
         "src/interpreter/utils.rkt"
         "src/interpreter/types.rkt"
         "src/interpreter/environment.rkt")

;; Test individual functions one by one to isolate the failure

;; Test 1: Error Handling Wrapper
(printf "Testing error handling wrapper...\n")
(define result2 (with-error-handling (λ () (error "test error")) #f))
(printf "Result: ~a\n" result2)
(printf "Test completed\n")