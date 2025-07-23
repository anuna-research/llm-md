#lang racket

(require rackunit
         "../src/llms/api.rkt"
         "../src/llms/providers.rkt"
         "../src/llms/models.rkt"
         "../src/logging.rkt")

;; @title Validation Test
;; @description Test that our validation logic works correctly

(define (valid-response? response)
  (and (string? response)
       (> (string-length response) 0)
       (not (string-prefix? response "ERROR:"))
       (string-contains? (string-upcase response) "OK")))

(module+ test
  (printf "\n🧪 Testing Response Validation Logic\n")

  (test-case "Valid OK responses"
    (check-true (valid-response? "OK"))
    (check-true (valid-response? "ok"))
    (check-true (valid-response? "Ok"))
    (check-true (valid-response? "OK."))
    (check-true (valid-response? "Sure, OK"))
    (printf "✓ Valid 'OK' responses correctly accepted\n"))

  (test-case "Invalid responses"
    (check-false (valid-response? "Hello"))
    (check-false (valid-response? "No"))
    (check-false (valid-response? ""))
    (check-false (valid-response? "ERROR: Something went wrong"))
    (printf "✓ Invalid responses correctly rejected\n"))

  (test-case "Edge cases"
    (check-false (valid-response? 123)) ; not a string
    (check-true (valid-response? "The answer is OK")) ; contains OK
    (printf "✓ Edge cases handled correctly\n")))
