#lang racket

;; Test the diff processing logic
(define test-input "diff\n # Changelog\n+## 0.1.0-alpha.64 - 2025-08-10")

(displayln "Testing diff prefix stripping...")
(displayln (format "Input: ~s" test-input))

(if (string-prefix? test-input "diff\n")
    (let ([result (substring test-input 5)])
      (displayln (format "After stripping 'diff\\n': ~s" result))
      (displayln (format "First line of result: ~s" (car (string-split result "\n")))))
    (displayln "No 'diff\\n' prefix found"))