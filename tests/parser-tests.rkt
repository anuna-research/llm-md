#lang racket

(require rackunit
         rackunit/text-ui
         toml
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
             [toml-content (context-message-toml-data context)]
             [toml-data (toml-content-data toml-content)])
        (check-true (hash? toml-data) "TOML data should be a hash")
        (check-true (hash-has-key? toml-data "key") "TOML data should have key 'key'")
        (check-equal? (hash-ref toml-data "key") "value" "Value for 'key' should be 'value'"))))

   (test-case
    "Basic parsing test with TOML"
    (define test-input
      #<<llm-md-delimiter
context >>>
date = "2023-05-10"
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

        ;; Check context message
        (let* ([context (car messages)]
               [toml-content (context-message-toml-data context)]
               [toml-data (toml-content-data toml-content)])
          (check-true (hash? toml-data) "TOML data should be a hash")

          (check-equal? (hash-ref toml-data "date") "2023-05-10")
          (check-equal? (hash-ref toml-data "time") "14:30")
          (check-equal? (hash-ref toml-data "location") "New York")
          (check-equal? (hash-ref toml-data "description") "This is a\nmulti-line\ndescription\n")
          (check-equal? (hash-ref toml-data "tags") (list "important" "urgent"))
          (check-equal? (hash-ref toml-data "numbers") (list 1 2 3))
          (check-true (hash-has-key? toml-data "nested") "Should have 'nested' key")
          (let ([nested (hash-ref toml-data "nested")])
            (check-true (hash? nested) "Nested data should be a hash")
            (check-equal? (hash-ref nested "key1") "value1")
            (check-equal? (hash-ref nested "key2") "value2")))

        ;; Check agent messages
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

    ;; Check start and end positions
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
             [toml-content (context-message-toml-data context)]
             [toml-data (toml-content-data toml-content)])
        (check-true (hash? toml-data) "TOML data should be a hash")
        (check-true (hash-has-key? toml-data "inline_table") "Should have 'inline_table' key")
        (let ([inline-table (hash-ref toml-data "inline_table")])
          (check-true (hash? inline-table) "Inline table should be a hash")
          (check-equal? (hash-ref inline-table "key1") "value1")
          (check-equal? (hash-ref inline-table "key2") 42)
          (check-equal? (hash-ref inline-table "key3") #t))
        (check-true (hash-has-key? toml-data "mixed_array") "Should have 'mixed_array' key")
        (let ([mixed-array (hash-ref toml-data "mixed_array")])
          (check-equal? (list-ref mixed-array 0) 1)
          (check-equal? (list-ref mixed-array 1) "two")
          (check-equal? (list-ref mixed-array 2) 3.14)
          (check-equal? (list-ref mixed-array 3) #f)
          (let ([nested-item (list-ref mixed-array 4)])
            (check-true (hash? nested-item) "Nested item should be a hash")
            (check-equal? (hash-ref nested-item "nested_key") "nested_value"))))))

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
             [toml-content (context-message-toml-data context)]
             [toml-data (toml-content-data toml-content)])
        (check-true (hash? toml-data) "TOML data should be a hash")
        (check-equal? (hash-ref toml-data "dotted.key") "value")

        (check-true (hash-has-key? toml-data "nested") "Should have 'nested' key")
        (let ([nested (hash-ref toml-data "nested")])
          (check-true (hash? nested) "Nested data should be a hash")
          (check-equal? (hash-ref nested "key1") "nested1")
          (check-equal? (hash-ref nested "key2") "nested2"))

        (check-true (hash-has-key? toml-data "array_of_tables") "Should have 'array_of_tables' key")
        (let ([array-of-tables (hash-ref toml-data "array_of_tables")])
          (check-true (list? array-of-tables) "'array_of_tables' should be a list")
          (check-equal? (length array-of-tables) 2)
          (let ([table1 (list-ref array-of-tables 0)]
                [table2 (list-ref array-of-tables 1)])
            (check-true (hash? table1) "First table should be a hash")
            (check-true (hash? table2) "Second table should be a hash")
            (check-equal? (hash-ref table1 "name") "Table 1")
            (check-equal? (hash-ref table1 "value") 1)
            (check-equal? (hash-ref table2 "name") "Table 2")
            (check-equal? (hash-ref table2 "value") 2))))))

   ))

(module+ test
  (run-parser-tests))
