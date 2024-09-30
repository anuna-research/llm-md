#lang racket

(require "./src/parser.rkt"
         "./src/ast.rkt"
         rackunit)

(provide parse-llm-md)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Main Program
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @brief Main entry point for parsing an LLM-MD file from a string.
;; @note For testing purposes.

(define test-input
  "context >>>\nkey = \"value\"\n\nUser >>> Assistant\n\nTest message\n")

(define-values (parse-result start-pos end-pos)
  (parse-llm-md (open-input-string test-input)))

(printf "Parse Result: ~a\n" parse-result)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Unit Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (define test-input
    "context >>>\nkey = \"value\"\n\nUser >>> Assistant\n\nTest message\n")
  (define-values (parse-result start-pos end-pos)
    (parse-llm-md (open-input-string test-input)))
  (check-true (llm-md-file? parse-result)))
