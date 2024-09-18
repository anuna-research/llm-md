#lang racket

(require rackunit
         rackunit/text-ui
         "../src/parser.rkt"
         "../src/ast.rkt")

(provide run-parser-tests)

;; @brief Runs all parser tests
;; @return Void
(define/contract (run-parser-tests)
  (-> void?)
  (define test-results (run-tests parser-tests))
  (when (> test-results 0)
    (printf "~a test(s) failed.\n" test-results))
  (void)) ; Explicitly return void

(define parser-tests
  (test-suite
   "Parser Tests"

   #:before
   (lambda () (display "Running parser tests...\n"))

   #:after
   (lambda () (display "Parser tests completed.\n"))

   (test-case
    "Basic parsing test"
    (define test-input
      #<<llm-md-delimiter
context >>>
date: 2023-05-10
time: 14:30
location: New York
description: This is a
  multi-line
  description
tags:
- important
- urgent

User >>> Assistant

Hello, how are you?

Assistant >>> User

I'm doing well, thank you for asking. How can I assist you today?

llm-md-delimiter
      )

     (printf "Test input:\n~a\n" test-input)


    (define-values (parse-result start-pos end-pos)
      (parse-llm-md (open-input-string test-input)))

    (check-true (llm-md-file? parse-result) "Result should be an llm-md-file struct")
    (when (llm-md-file? parse-result)
      (let ([messages (llm-md-file-messages parse-result)])
        (check-equal? (length messages) 3)
        (check-true (context-message? (car messages)))
        (check-true (agent-message? (cadr messages)))
        (check-true (agent-message? (caddr messages)))

        ; Check context message
        (let ([context (car messages)])
          (check-true (context-message? context))
          (let ([yaml-content (context-message-yaml-content context)])
            (check-equal? (length yaml-content) 5)
            (check-equal? (yaml-item-key (list-ref yaml-content 0)) "date")
            (check-equal? (yaml-item-value (list-ref yaml-content 0)) "2023-05-10")
            (check-equal? (yaml-item-key (list-ref yaml-content 1)) "time")
            (check-equal? (yaml-item-value (list-ref yaml-content 1)) "14:30")
            (check-equal? (yaml-item-key (list-ref yaml-content 2)) "location")
            (check-equal? (yaml-item-value (list-ref yaml-content 2)) "New York")
            (check-equal? (yaml-item-key (list-ref yaml-content 3)) "description")
            (check-equal? (yaml-item-value (list-ref yaml-content 3)) "This is a\n  multi-line\n  description")
            (check-equal? (yaml-item-key (list-ref yaml-content 4)) "tags")
            (check-true (yaml-list? (yaml-item-value (list-ref yaml-content 4))))
            (check-equal? (yaml-list-items (yaml-item-value (list-ref yaml-content 4))) 
                          (list "important" "urgent"))))

        ; Check first agent message
        (let ([agent-msg1 (cadr messages)])
          (check-true (agent-message? agent-msg1))
          (let ([chain (agent-message-chain agent-msg1)])
            (check-true (sequential-chain? chain))
            (check-equal? (map agent-identifier-name (get-chain-agents chain))
                          (list "User" "Assistant")))
          (check-equal? (agent-message-content agent-msg1) 
                        (list "Hello, how are you?")))

        ; Check second agent message
        (let ([agent-msg2 (caddr messages)])
          (check-true (agent-message? agent-msg2))
          (let ([chain (agent-message-chain agent-msg2)])
            (check-true (sequential-chain? chain))
            (check-equal? (map agent-identifier-name (get-chain-agents chain))
                          (list "Assistant" "User")))
          (check-equal? (agent-message-content agent-msg2) 
                        (list "I'm doing well, thank you for asking. How can I assist you today?")))))

    ; Check start and end positions
    (check-true (number? start-pos) "Start position should be a number")
    (check-true (number? end-pos) "End position should be a number")
    (check-true (< start-pos end-pos) "End position should be greater than start position"))


   ))

(module+ test
  (run-parser-tests))
