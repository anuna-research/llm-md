#lang racket

#|
 @title{Tools System Integration Tests}
 @author{LLM-MD Development Team}
 @date{2025-01-31}

 This module provides comprehensive integration tests for the LLM-MD tools system,
 testing the interaction between all components including registry, variables,
 pipe execution, built-in tools, and introspection capabilities.
|#

(require rackunit
         rackunit/text-ui
         racket/file
         json
         "../src/tools/init.rkt"
         "../src/tools/registry.rkt"
         "../src/tools/builtin.rkt"
         "../src/tools/introspection.rkt"
         "../src/tools/pipe-engine.rkt"
         "../src/tools/variables.rkt"
         "../src/parser/ast.rkt")

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Test Environment Setup
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{setup-test-env}
;; @description{Set up a clean test environment for tools testing}
;; @returns{hash?} A fresh environment with initialized tools and variable scopes
;; @example{(setup-test-env)}
(define (setup-test-env)
  (define env (make-hash))
  (initialize-tools-system!)
  (initialize-variable-scopes! env)
  env)

;; @function{create-test-file}
;; @description{Create a temporary test file with specified content}
;; @param[content]{string?} Content to write to the test file
;; @returns{string?} Path to the created test file
;; @example{(create-test-file "Hello World")}
(define (create-test-file content)
  (define filename (format "test-~a.txt" (current-seconds)))
  (display-to-file content filename #:exists 'replace)
  filename)

;; @function{cleanup-test-file}
;; @description{Clean up a temporary test file}
;; @param[filename]{string?} Path to the test file to delete
;; @returns{void?} Deletes the file if it exists
;; @example{(cleanup-test-file "test-123.txt")}
(define (cleanup-test-file filename)
  (when (file-exists? filename)
    (delete-file filename)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Basic Tool Execution Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define basic-tool-tests
  (test-suite "Basic Tool Execution"

    (test-case "File operations"
      (define env (setup-test-env))
      (define test-content "Hello, World!\nLine 2\nLine 3")
      (define filename (create-test-file test-content))

      ;; Test file read
      (define read-cmd (tool-command "file" "read" (list filename) (hash) #f #f #f))
      (define read-result (execute-tool-command read-cmd env))
      (check-true (tool-result-success? read-result))
      (check-equal? (tool-result-data read-result) test-content)

      ;; Test file exists
      (define exists-cmd (tool-command "file" "exists" (list filename) (hash) #f #f #f))
      (define exists-result (execute-tool-command exists-cmd env))
      (check-true (tool-result-success? exists-result))
      (check-true (tool-result-data exists-result))

      (cleanup-test-file filename))

    (test-case "Shell commands"
      (define env (setup-test-env))

      ;; Test shell exec
      (define cmd (tool-command "shell" "exec" (list "echo hello") (hash) #f #f #f))
      (define result (execute-tool-command cmd env))
      (check-true (tool-result-success? result))
      (check-true (string-contains? (tool-result-data result) "hello")))

    (test-case "Diagnostics"
      (define env (setup-test-env))

      ;; Test version info
      (define cmd (tool-command "diagnostics" "version" '() (hash) #f #f #f))
      (define result (execute-tool-command cmd env))
      (check-true (tool-result-success? result))
      (check-true (hash? (tool-result-data result)))
      (check-true (hash-has-key? (tool-result-data result) 'racket)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Variable System Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define variable-tests
  (test-suite "Variable System"

    (test-case "Variable assignment and retrieval"
      (define env (setup-test-env))

      ;; Set variables in different scopes
      (set-variable-scoped! "local_var" "local_value" 'local env)
      (set-variable-scoped! "session_var" "session_value" 'session env)
      (set-variable-scoped! "global_var" "global_value" 'global env)

      ;; Test retrieval with scope hierarchy
      (check-equal? (lookup-variable-scoped "local_var" 'local env) "local_value")
      (check-equal? (lookup-variable-scoped "session_var" 'local env) "session_value")
      (check-equal? (lookup-variable-scoped "global_var" 'local env) "global_value")

      ;; Test scope isolation
      (check-equal? (lookup-variable-scoped "local_var" 'session env) #f))

    (test-case "Variable substitution"
      (define env (setup-test-env))
      (set-variable-scoped! "name" "world" 'local env)
      (set-variable-scoped! "count" 42 'local env)

      ;; Test string substitution
      (check-equal? (substitute-string-variables "Hello @{name}!" env) "Hello world!")
      (check-equal? (substitute-string-variables "Count: @{count}" env) "Count: 42")

      ;; Test argument substitution
      (define args (list "Hello" "@{name}" "count=@{count}"))
      (define substituted (substitute-variables-in-args args env))
      (check-equal? substituted (list "Hello" "world" "count=42")))

    (test-case "Variable marking and unmarking"
      (define env (setup-test-env))
      (set-variable-scoped! "test" "value" 'local env)

      ;; Test marking
      (define marked (mark-string-variables "Hello @{test}!"))
      (check-equal? marked "Hello VAR_SUBST:test!")

      ;; Test unmarking via substitution
      (check-equal? (substitute-string-variables marked env) "Hello value!"))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Pipe System Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define pipe-tests
  (test-suite "Pipe System"

    (test-case "Simple pipe execution"
      (define env (setup-test-env))

      ;; Create test data
      (define test-data
        (list (hash 'name "Alice" 'age 30 'file "file1.txt")
              (hash 'name "Bob" 'age 25 'file "file2.txt")))

      ;; Test extract field operation
      (define extract-cmd
        (tool-command "extract" "field" (list (jsexpr->string test-data) "name") (hash) #f #f #f))
      (define result (execute-tool-command extract-cmd env))
      (check-true (tool-result-success? result))
      (check-equal? (tool-result-data result) '("Alice" "Bob")))

    (test-case "Input positioning"
      ;; Test placeholder handling
      (check-equal? (process-input-positioning '("arg1" "_" "arg3") "input") '("arg1" "input" "arg3"))

      ;; Test prepending when no placeholder
      (check-equal? (process-input-positioning '("arg1" "arg2") "input") '("input" "arg1" "arg2")))

    (test-case "Data serialization"
      ;; Test various data types
      (check-equal? (serialize-for-pipe "hello") "hello")
      (check-equal? (serialize-for-pipe 42) "42")
      (check-equal? (serialize-for-pipe #t) "true")
      (check-equal? (serialize-for-pipe '("a" "b" "c")) "a\nb\nc")

      ;; Test structured data
      (define test-hash (hash 'key "value" 'num 123))
      (define serialized (serialize-for-pipe test-hash))
      (check-true (string-contains? serialized "key"))
      (check-true (string-contains? serialized "value")))

    (test-case "Type compatibility"
      (check-true (type-compatible? 'string '(string)))
      (check-true (type-compatible? 'list-of-matches '(list)))
      (check-false (type-compatible? 'string '(number))))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tool Introspection Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define introspection-tests
  (test-suite "Tool Introspection"

    (test-case "Tool listing"
      (define env (setup-test-env))

      ;; Test basic listing
      (define list-cmd (tool-command "tools" "list" '() (hash) #f #f #f))
      (define result (execute-tool-command list-cmd env))
      (check-true (tool-result-success? result))
      (define tools (tool-result-data result))
      (check-true (and (member "file" tools) #t))
      (check-true (and (member "tools" tools) #t)))

    (test-case "Tool description"
      (define env (setup-test-env))

      ;; Test tool description
      (define desc-cmd (tool-command "tools" "describe" (list "file") (hash) #f #f #f))
      (define result (execute-tool-command desc-cmd env))
      (check-true (tool-result-success? result))
      (define metadata (tool-result-data result))
      (check-true (hash? metadata))
      (check-equal? (hash-ref metadata 'name) "file"))

    (test-case "Help system"
      (define env (setup-test-env))

      ;; Test general help
      (define help-cmd (tool-command "tools" "help" '() (hash) #f #f #f))
      (define result (execute-tool-command help-cmd env))
      (check-true (tool-result-success? result))
      (check-true (string-contains? (tool-result-data result) "LLM-MD Tools System")))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Error Handling Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define error-tests
  (test-suite "Error Handling"

    (test-case "Unknown tool"
      (define env (setup-test-env))

      ;; Test unknown tool
      (define cmd (tool-command "unknown" "operation" '() (hash) #f #f #f))
      (define result (execute-tool-command cmd env))
      (check-false (tool-result-success? result))
      (check-equal? (tool-result-type result) 'not-found))

    (test-case "Unknown operation"
      (define env (setup-test-env))

      ;; Test unknown operation
      (define cmd (tool-command "file" "unknown" '() (hash) #f #f #f))
      (define result (execute-tool-command cmd env))
      (check-false (tool-result-success? result)))

    (test-case "Invalid arguments"
      (define env (setup-test-env))

      ;; Test file read with non-existent file
      (define cmd (tool-command "file" "read" (list "nonexistent.txt") (hash) #f #f #f))
      (define result (execute-tool-command cmd env))
      (check-false (tool-result-success? result)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; End-to-End Workflow Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define workflow-tests
  (test-suite "End-to-End Workflows"

    (test-case "File processing workflow"
      (define env (setup-test-env))

      ;; Create test file with structured data
      (define test-data '(("Alice" "Engineer" "file1.txt") ("Bob" "Designer" "file2.txt")))
      (define test-content (string-join (map (lambda (row) (string-join row ",")) test-data) "\n"))
      (define filename (create-test-file test-content))

      ;; Step 1: Read file
      (define read-cmd (tool-command "file" "read" (list filename) (hash) "content" 'local #f))
      (define read-result (execute-tool-command read-cmd env))
      (check-true (tool-result-success? read-result))

      ;; Step 2: Store in variable
      (set-variable-scoped! "file_content" (tool-result-data read-result) 'local env)

      ;; Step 3: Verify variable storage
      (check-equal? (lookup-variable-scoped "file_content" 'local env) test-content)

      (cleanup-test-file filename))

    (test-case "Search and extract workflow"
      (define env (setup-test-env))

      ;; Create structured test data
      (define test-data
        (list (hash 'name "Alice" 'role "Engineer" 'priority "high")
              (hash 'name "Bob" 'role "Designer" 'priority "low")))

      ;; Test field extraction
      (define extract-cmd
        (tool-command "extract" "field" (list (jsexpr->string test-data) "name") (hash) #f #f #f))
      (define result (execute-tool-command extract-cmd env))
      (check-true (tool-result-success? result))
      (check-equal? (tool-result-data result) '("Alice" "Bob")))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Test Suite Runner
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define all-tests
  (test-suite "LLM-MD Tools System Integration Tests"
    basic-tool-tests
    variable-tests
    pipe-tests
    introspection-tests
    error-tests
    workflow-tests))

;; Run tests if this file is executed directly
(module+ test
  (run-tests all-tests))

;; Also provide the test suite for external runners
(provide all-tests)
