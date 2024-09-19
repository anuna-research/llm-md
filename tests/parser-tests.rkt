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
    "Simple key-value pair"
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

    (check-true (llm-md-file? parse-result) "Result should be an llm-md-file struct")
    (when (llm-md-file? parse-result)
      (let* ([messages (llm-md-file-messages parse-result)]
             [context (car messages)]
             [toml-content (context-message-toml-content context)]
             [toml-expressions (toml-content-expressions toml-content)])
        (check-equal? (length toml-expressions) 1 "Should have 1 TOML expression")
        (check-true (toml-key-value? (car toml-expressions)) "Expression should be a key-value pair")
        (check-equal? (toml-key-value-key (car toml-expressions)) "key")
        (check-equal? (toml-key-value-value (car toml-expressions)) (toml-string "value")))))

   (test-case
    "Basic parsing test with TOML"
    (define test-input
      #<<llm-md-delimiter
context >>>
date = 2023-05-10
time = "14:30"
location = "New York"
description = """
This is a
multi-line
description
"""
tags = ["important", "urgent"]
numbers = [1, 2, 3]

[nested]
key1 = "value1"
key2 = "value2"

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
               [toml-content (context-message-toml-content context)]
               [toml-expressions (toml-content-expressions toml-content)])
          (check-true (list? toml-expressions) "TOML content should be a list of expressions")
          (let ([toml-hash (make-hash)])
            (for ([expr toml-expressions])
              (when (toml-key-value? expr)
                (hash-set! toml-hash (toml-key-value-key expr) (toml-key-value-value expr))))
            (check-equal? (hash-ref toml-hash "date") (toml-string "2023-05-10"))
            (check-equal? (hash-ref toml-hash "time") (toml-string "14:30"))
            (check-equal? (hash-ref toml-hash "location") (toml-string "New York"))
            (check-equal? (hash-ref toml-hash "description") 
                          (toml-string "This is a\nmulti-line\ndescription\n"))
            (check-true (toml-array? (hash-ref toml-hash "tags")))
            (check-equal? (toml-array-items (hash-ref toml-hash "tags"))
                          (list (toml-string "important") (toml-string "urgent")))
            (check-true (toml-array? (hash-ref toml-hash "numbers")))
            (check-equal? (toml-array-items (hash-ref toml-hash "numbers"))
                          (list (toml-integer 1) (toml-integer 2) (toml-integer 3)))
            (check-true (toml-table? (hash-ref toml-hash "nested")))
            (let ([nested-hash (toml-table->hash (hash-ref toml-hash "nested"))])
              (check-equal? (hash-ref nested-hash "key1") (toml-string "value1"))
              (check-equal? (hash-ref nested-hash "key2") (toml-string "value2")))))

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
    "TOML with inline tables and arrays"
    (define test-input
      #<<llm-md-delimiter
context >>>
inline_table = { key1 = "value1", key2 = 42, key3 = true }
mixed_array = [ 1, "two", 3.14, false, { nested_key = "nested_value" } ]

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
             [toml-content (context-message-toml-content context)]
             [toml-expressions (toml-content-expressions toml-content)])
        (check-true (list? toml-expressions) "TOML content should be a list of expressions")
        (let ([toml-hash (make-hash)])
          (for ([expr toml-expressions])
            (when (toml-key-value? expr)
              (hash-set! toml-hash (toml-key-value-key expr) (toml-key-value-value expr))))
          (check-true (toml-table? (hash-ref toml-hash "inline_table")))
          (let ([inline-table (toml-table->hash (hash-ref toml-hash "inline_table"))])
            (check-equal? (hash-ref inline-table "key1") (toml-string "value1"))
            (check-equal? (hash-ref inline-table "key2") (toml-integer 42))
            (check-equal? (hash-ref inline-table "key3") (toml-boolean #t)))
          (check-true (toml-array? (hash-ref toml-hash "mixed_array")))
          (let ([mixed-array (toml-array-items (hash-ref toml-hash "mixed_array"))])
            (check-equal? (list-ref mixed-array 0) (toml-integer 1))
            (check-equal? (list-ref mixed-array 1) (toml-string "two"))
            (check-equal? (list-ref mixed-array 2) (toml-float 3.14))
            (check-equal? (list-ref mixed-array 3) (toml-boolean #f))
            (check-true (toml-table? (list-ref mixed-array 4)))
            (let ([nested-table (toml-table->hash (list-ref mixed-array 4))])
              (check-equal? (hash-ref nested-table "nested_key") (toml-string "nested_value"))))))))

   (test-case
    "TOML with dotted keys and array of tables"
    (define test-input
      #<<llm-md-delimiter
context >>>
"dotted.key" = "value"
nested.key1 = "nested1"
nested.key2 = "nested2"

[[array_of_tables]]
name = "Table 1"
value = 1

[[array_of_tables]]
name = "Table 2"
value = 2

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
             [toml-content (context-message-toml-content context)]
             [toml-expressions (toml-content-expressions toml-content)])
        (check-true (list? toml-expressions) "TOML content should be a list of expressions")
        (let ([toml-hash (make-hash)])
          (for ([expr toml-expressions])
            (when (toml-key-value? expr)
              (hash-set! toml-hash (toml-key-value-key expr) (toml-key-value-value expr))))
          (check-equal? (hash-ref toml-hash "dotted.key") (toml-string "value"))
          (check-true (toml-table? (hash-ref toml-hash "nested")))
          (let ([nested-table (toml-table->hash (hash-ref toml-hash "nested"))])
            (check-equal? (hash-ref nested-table "key1") (toml-string "nested1"))
            (check-equal? (hash-ref nested-table "key2") (toml-string "nested2")))
          (check-true (toml-array? (hash-ref toml-hash "array_of_tables")))
          (let ([array-of-tables (toml-array-items (hash-ref toml-hash "array_of_tables"))])
            (check-equal? (length array-of-tables) 2)
            (let ([table1 (toml-table->hash (first array-of-tables))]
                  [table2 (toml-table->hash (second array-of-tables))])
              (check-equal? (hash-ref table1 "name") (toml-string "Table 1"))
              (check-equal? (hash-ref table1 "value") (toml-integer 1))
              (check-equal? (hash-ref table2 "name") (toml-string "Table 2"))
              (check-equal? (hash-ref table2 "value") (toml-integer 2))))))))
   ))

(module+ test
  (run-parser-tests))
