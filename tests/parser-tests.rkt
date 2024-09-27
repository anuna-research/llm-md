#lang racket

(require rackunit
         "../src/parser.rkt"
         "../src/ast.rkt")

;; Define test inputs
(define test-input-1 (open-input-string "agent1 >>> agent2\n\nThis is a message.\n"))
(define test-input-2 (open-input-string "agent1 >>= agent2\n\nAnother message.\n"))
(define test-input-3 (open-input-string "agent1 >>>\n\nLink: [Racket](https://racket-lang.org)\n"))

;; Test case 1
(test-case
 "Test parsing simple agent message"
 (let-values ([(ast start-pos end-pos) (parse-llm-md test-input-1)])
   (check-true (llm-md-file? ast))
   (check-equal? (length (llm-md-file-messages ast)) 1)
   (check-equal? (message? (first (llm-md-file-messages ast))) #t)))

;; Test case 2
(test-case
 "Test parsing message with fan-out operator"
 (let-values ([(ast start-pos end-pos) (parse-llm-md test-input-2)])
   (check-true (llm-md-file? ast))
   (check-equal? (length (llm-md-file-messages ast)) 1)))

;; Test case 3
(test-case
 "Test parsing message with link"
 (let-values ([(ast start-pos end-pos) (parse-llm-md test-input-3)])
   (check-true (llm-md-file? ast))
   (check-equal? (length (llm-md-file-messages ast)) 1)))
