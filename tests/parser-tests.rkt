#lang racket/base

(require rackunit
         "../src/parser.rkt"
         "../src/ast.rkt")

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

(define (capture-output thunk)
  (let ([out (open-output-string)])
    (parameterize ([current-output-port out])
      (thunk))
    (get-output-string out)))

(define (run-tests)
  (test-case
   "Basic parsing test"
   (let* ([debug-output (capture-output (lambda () (parse-llm-md (open-input-string test-input))))]
          [result (parse-llm-md (open-input-string test-input))])
     (printf "Debug output:~n~a~n" debug-output)
     (check-equal? (length (llm-md-file-messages result)) 3)
     (check-true (context-message? (car (llm-md-file-messages result))))
     (check-true (agent-message? (cadr (llm-md-file-messages result))))
     (check-true (agent-message? (caddr (llm-md-file-messages result))))
     (check-equal? (length (context-message-yaml-content (car (llm-md-file-messages result)))) 6)
     (check-equal? (yaml-item-key (car (context-message-yaml-content (car (llm-md-file-messages result))))) "date")
     (check-equal? (yaml-item-value (car (context-message-yaml-content (car (llm-md-file-messages result))))) "2023-05-10")
     (check-equal? (yaml-item-key (cadr (context-message-yaml-content (car (llm-md-file-messages result))))) "time")
     (check-equal? (yaml-item-value (cadr (context-message-yaml-content (car (llm-md-file-messages result))))) "14:30")
     (check-equal? (yaml-item-key (caddr (context-message-yaml-content (car (llm-md-file-messages result))))) "location")
     (check-equal? (yaml-item-value (caddr (context-message-yaml-content (car (llm-md-file-messages result))))) "New York")
     (check-equal? (yaml-item-key (cadddr (context-message-yaml-content (car (llm-md-file-messages result))))) "description")
     (check-equal? (yaml-item-value (cadddr (context-message-yaml-content (car (llm-md-file-messages result))))) "This is a\nmulti-line\ndescription")
     (check-equal? (yaml-item-key (car (cddddr (context-message-yaml-content (car (llm-md-file-messages result)))))) "tags")
     (check-false (yaml-item-key (cadr (cddddr (context-message-yaml-content (car (llm-md-file-messages result)))))))
     (check-equal? (yaml-item-value (cadr (cddddr (context-message-yaml-content (car (llm-md-file-messages result)))))) "important"))))

(module+ test
  (run-tests))
