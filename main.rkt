#lang racket

(require "src/parser.rkt")

(provide parse-llm-md)


  (define test-input
      #<<llm-md-delimiter
context >>>
key = "value"

User >>> Assistant

Test message

llm-md-delimiter
    )

(define-values (parse-result start-pos end-pos)
  (parse-llm-md (open-input-string test-input)))

(printf "parse-result ~a \n\n\n" parse-result)
