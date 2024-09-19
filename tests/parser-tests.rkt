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
  (void))

(define parser-tests
  (test-suite
   "Parser Tests"

   #:before
   (lambda () (display "Running parser tests...\n"))

   #:after
   (lambda () (display "Parser tests completed.\n"))

   (test-case
    "Basic parsing test with YAML"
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
numbers: [1, 2, 3]
nested:
  key1: value1
  key2: value2

User >>> Assistant

Hello, how are you?

Assistant >>> User

I'm doing well, thank you for asking. How can I assist you today?

llm-md-delimiter
      )

    (define-values (parse-result start-pos end-pos)
      (parse-llm-md (open-input-string test-input)))

    (check-true (llm-md-file? parse-result) "Result should be an llm-md-file struct")
    (when (llm-md-file? parse-result)
      (let ([messages (llm-md-file-messages parse-result)])
        (check-equal? (length messages) 3 "Should have 3 messages")
        (check-true (context-message? (car messages)) "First message should be a context message")
        (check-true (agent-message? (cadr messages)) "Second message should be an agent message")
        (check-true (agent-message? (caddr messages)) "Third message should be an agent message")

        ; Check context message
        (let* ([context (car messages)]
               [yaml-content (context-message-yaml-content context)]
               [yaml-doc (yaml-content-document yaml-content)])
          (check-true (yaml-mapping? yaml-doc) "YAML content should be a mapping")
          (let ([yaml-hash (yaml-mapping->hash yaml-doc)])
            (check-equal? (hash-ref yaml-hash "date") (yaml-string "2023-05-10"))
            (check-equal? (hash-ref yaml-hash "time") (yaml-string "14:30"))
            (check-equal? (hash-ref yaml-hash "location") (yaml-string "New York"))
            (check-equal? (hash-ref yaml-hash "description") 
                          (yaml-multi-line-string 'folded '("This is a" "multi-line" "description")))
            (check-true (yaml-sequence? (hash-ref yaml-hash "tags")))
            (check-equal? (yaml-sequence-items (hash-ref yaml-hash "tags"))
                          (list (yaml-string "important") (yaml-string "urgent")))
            (check-true (yaml-sequence? (hash-ref yaml-hash "numbers")))
            (check-equal? (yaml-sequence-items (hash-ref yaml-hash "numbers"))
                          (list (yaml-number 1) (yaml-number 2) (yaml-number 3)))
            (check-true (yaml-mapping? (hash-ref yaml-hash "nested")))
            (let ([nested-hash (yaml-mapping->hash (hash-ref yaml-hash "nested"))])
              (check-equal? (hash-ref nested-hash "key1") (yaml-string "value1"))
              (check-equal? (hash-ref nested-hash "key2") (yaml-string "value2")))))

        ; Check agent messages (same as before)
        (let ([agent-msg1 (cadr messages)])
          (check-true (agent-message? agent-msg1))
          (let ([chain (agent-message-chain agent-msg1)])
            (check-true (sequential-chain? chain))
            (check-equal? (map agent-identifier-name (sequential-chain-agents chain))
                          (list "User" "Assistant")))
          (check-equal? (agent-message-content agent-msg1) 
                        (list "Hello, how are you?")))

        (let ([agent-msg2 (caddr messages)])
          (check-true (agent-message? agent-msg2))
          (let ([chain (agent-message-chain agent-msg2)])
            (check-true (sequential-chain? chain))
            (check-equal? (map agent-identifier-name (sequential-chain-agents chain))
                          (list "Assistant" "User")))
          (check-equal? (agent-message-content agent-msg2) 
                        (list "I'm doing well, thank you for asking. How can I assist you today?")))))

    ; Check start and end positions
    (check-true (number? start-pos) "Start position should be a number")
    (check-true (number? end-pos) "End position should be a number")
    (check-true (< start-pos end-pos) "End position should be greater than start position"))

   (test-case
    "YAML with flow style collections"
    (define test-input
      #<<llm-md-delimiter
context >>>
flow_sequence: [1, "two", 3.14, true, null]
flow_mapping: {key1: value1, key2: 42, key3: false}

User >>> Assistant

Test message
llm-md-delimiter
      )

    (define-values (parse-result start-pos end-pos)
      (parse-llm-md (open-input-string test-input)))

    (check-true (llm-md-file? parse-result) "Result should be an llm-md-file struct")
    (when (llm-md-file? parse-result)
      (let* ([messages (llm-md-file-messages parse-result)]
             [context (car messages)]
             [yaml-content (context-message-yaml-content context)]
             [yaml-doc (yaml-content-document yaml-content)])
        (check-true (yaml-mapping? yaml-doc) "YAML content should be a mapping")
        (let ([yaml-hash (yaml-mapping->hash yaml-doc)])
          (check-true (yaml-sequence? (hash-ref yaml-hash "flow_sequence")))
          (check-equal? (yaml-sequence-items (hash-ref yaml-hash "flow_sequence"))
                        (list (yaml-number 1) (yaml-string "two") (yaml-number 3.14) 
                              (yaml-boolean #t) (yaml-null)))
          (check-true (yaml-mapping? (hash-ref yaml-hash "flow_mapping")))
          (let ([flow-mapping (yaml-mapping->hash (hash-ref yaml-hash "flow_mapping"))])
            (check-equal? (hash-ref flow-mapping "key1") (yaml-string "value1"))
            (check-equal? (hash-ref flow-mapping "key2") (yaml-number 42))
            (check-equal? (hash-ref flow-mapping "key3") (yaml-boolean #f)))))))

   (test-case
    "YAML with multi-line strings"
    (define test-input
      #<<llm-md-delimiter
context >>>
literal_block: |
  This is a literal block
  It preserves line breaks
  And leading spaces
folded_block: >
  This is a folded block
  It folds line breaks
  Into a single space

User >>> Assistant

Test message
llm-md-delimiter
      )

    (define-values (parse-result start-pos end-pos)
      (parse-llm-md (open-input-string test-input)))

    (check-true (llm-md-file? parse-result) "Result should be an llm-md-file struct")
    (when (llm-md-file? parse-result)
      (let* ([messages (llm-md-file-messages parse-result)]
             [context (car messages)]
             [yaml-content (context-message-yaml-content context)]
             [yaml-doc (yaml-content-document yaml-content)])
        (check-true (yaml-mapping? yaml-doc) "YAML content should be a mapping")
        (let ([yaml-hash (yaml-mapping->hash yaml-doc)])
          (check-true (yaml-multi-line-string? (hash-ref yaml-hash "literal_block")))
          (check-equal? (yaml-multi-line-string-style (hash-ref yaml-hash "literal_block")) 'literal)
          (check-equal? (yaml-multi-line-string-lines (hash-ref yaml-hash "literal_block"))
                        '("This is a literal block" "It preserves line breaks" "And leading spaces"))
          (check-true (yaml-multi-line-string? (hash-ref yaml-hash "folded_block")))
          (check-equal? (yaml-multi-line-string-style (hash-ref yaml-hash "folded_block")) 'folded)
          (check-equal? (yaml-multi-line-string-lines (hash-ref yaml-hash "folded_block"))
                        '("This is a folded block" "It folds line breaks" "Into a single space"))))))
   ))

(module+ test
  (run-parser-tests))
