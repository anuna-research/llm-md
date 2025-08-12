#lang racket

;; Simple Test Suite for Pipe Engine Module - Only Exported Functions
;; Tests only the functions that are exported from src/tools/pipe-engine.rkt

(require rackunit
         rackunit/text-ui
         racket/file
         racket/string
         "../src/tools/pipe-engine.rkt"
         "../src/parser/ast.rkt"
         "../src/interpreter/environment.rkt"
         "../src/tools/registry.rkt")

;; Test utilities and fixtures
(define test-temp-dir (build-path (find-system-path 'temp-dir) "llm-md-pipe-engine-test"))

(define (setup-test-env)
  "Set up clean test environment"
  (when (directory-exists? test-temp-dir)
    (delete-directory/files test-temp-dir))
  (make-directory* test-temp-dir)
  (make-environment))

(define (cleanup-test-env)
  "Clean up test environment"
  (when (directory-exists? test-temp-dir)
    (delete-directory/files test-temp-dir)))

;; Mock tool functions for testing
(define (mock-file-read filename)
  "Mock file read tool"
  (format "Content of ~a" filename))

(define (mock-search-text)
  "Mock text search tool"
  '("result1" "result2" "result3"))

(define (mock-extract-field input field)
  "Mock field extraction tool"
  (format "Extracted ~a from ~a" field input))

(define (setup-mock-tools)
  "Set up mock tools in registry"
  (register-tool! "file" (hash 'read mock-file-read))
  (register-tool! "search" (hash 'text mock-search-text)) 
  (register-tool! "extract" (hash 'field mock-extract-field)))

;; Test Suite 1: Data Serialization Functions
(define serialization-tests
  (test-suite "Data Serialization Tests"
    
    (test-case "serialize-for-pipe with string data"
      (check-equal? (serialize-for-pipe "hello world") "hello world"))
    
    (test-case "serialize-for-pipe with number data"
      (check-equal? (serialize-for-pipe 42) "42")
      (check-equal? (serialize-for-pipe 3.14) "3.14"))
    
    (test-case "serialize-for-pipe with boolean data"
      (check-equal? (serialize-for-pipe #t) "true")
      (check-equal? (serialize-for-pipe #f) "false"))
    
    (test-case "serialize-for-pipe with list of strings"
      (check-equal? (serialize-for-pipe '("line1" "line2" "line3")) "line1\nline2\nline3"))
    
    (test-case "serialize-for-pipe with empty list"
      (check-equal? (serialize-for-pipe '()) ""))
    
    (test-case "serialize-for-pipe with hash"
      (define test-hash (hash 'key "value" 'number 42))
      (define result (serialize-for-pipe test-hash))
      (check-true (string-contains? result "key"))
      (check-true (string-contains? result "value")))))

;; Test Suite 2: Input Positioning and Argument Processing
(define input-processing-tests
  (test-suite "Input Positioning Tests"
    
    (test-case "process-input-positioning with placeholder"
      (check-equal? (process-input-positioning '("arg1" "_" "arg3") "input-data")
                    '("arg1" "input-data" "arg3")))
    
    (test-case "process-input-positioning without placeholder"
      (check-equal? (process-input-positioning '("arg1" "arg2") "input-data")
                    '("input-data" "arg1" "arg2")))
    
    (test-case "process-input-positioning with empty args"
      (check-equal? (process-input-positioning '() "input-data")
                    '("input-data")))
    
    (test-case "process-input-positioning with only placeholder"
      (check-equal? (process-input-positioning '("_") "input-data")
                    '("input-data")))))

;; Test Suite 3: Variable Substitution
(define variable-substitution-tests
  (test-suite "Variable Substitution Tests"
    
    (test-case "substitute-variables-in-args with simple variables"
      (define env (setup-test-env))
      (define-variable! "filename" "test.txt" env)
      (define-variable! "format" "json" env)
      (define args '("read" "$filename" "--format" "$format"))
      (define result (substitute-variables-in-args args env))
      (check-equal? result '("read" "test.txt" "--format" "json")))
    
    (test-case "substitute-variables-in-args with undefined variables"
      (define env (setup-test-env))
      (define args '("cmd" "$undefined_var"))
      (define result (substitute-variables-in-args args env))
      (check-equal? result '("cmd" "$undefined_var")))))

;; Test Suite 4: Type Compatibility
(define type-validation-tests
  (test-suite "Type Compatibility Tests"
    
    (test-case "type-compatible? with exact matches"
      (check-true (type-compatible? 'string '(string)))
      (check-true (type-compatible? 'number '(number))))
    
    (test-case "type-compatible? with any type"
      (check-true (type-compatible? 'string '(any)))
      (check-true (type-compatible? 'unknown '(any))))
    
    (test-case "type-compatible? with incompatible types"
      (check-false (type-compatible? 'string '(number)))
      (check-false (type-compatible? 'boolean '(string))))
    
    (test-case "validate-pipe-chain with commands"
      (define cmd1 (tool-command "file" "read" '("test.txt") (hash) #f #f #f))
      (define cmd2 (tool-command "search" "text" '() (hash) #f #f #f))
      (check-not-exn (lambda () (validate-pipe-chain (list cmd1 cmd2)))))))

;; Test Suite 5: Tool Execution with Input
(define tool-execution-tests
  (test-suite "Tool Execution Tests"
    
    (test-case "execute-tool-command-with-input with placeholder"
      (setup-mock-tools)
      (define env (setup-test-env))
      (define cmd (tool-command "extract" "field" '("_" "name") (hash) #f #f #f))
      (define result (execute-tool-command-with-input cmd "input-data" env))
      (check-true (tool-result? result)))))

;; Test Suite 6: Pipe Chain Execution  
(define pipe-chain-tests
  (test-suite "Pipe Chain Tests"
    
    (test-case "execute-pipe-chain with single command"
      (setup-mock-tools)
      (define env (setup-test-env))
      (define cmd (tool-command "search" "text" '() (hash) #f #f #f))
      (define result (execute-pipe-chain (list cmd) env))
      (check-true (tool-result? result)))))

;; Test Suite 7: Pipe Expression Execution
(define pipe-expression-tests
  (test-suite "Pipe Expression Tests"
    
    (test-case "execute-pipe-expression basic functionality"
      (setup-mock-tools)
      (define env (setup-test-env))
      (define cmd1 (tool-command "search" "text" '() (hash) #f #f #f))
      (define cmd2 (tool-command "extract" "field" '("_" "test") (hash) #f #f #f))
      (define pipe-expr (pipe-expression (list cmd1 cmd2) #f #f))
      (define result (execute-pipe-expression pipe-expr env))
      (check-true (tool-result? result)))))

;; Main Test Suite
(define all-pipe-engine-tests
  (test-suite "Simple Pipe Engine Tests"
    serialization-tests
    input-processing-tests
    variable-substitution-tests
    type-validation-tests
    tool-execution-tests
    pipe-chain-tests
    pipe-expression-tests))

;; Test runner
(module+ test
  (run-tests all-pipe-engine-tests)
  (cleanup-test-env))

;; Export test suite
(provide all-pipe-engine-tests setup-test-env cleanup-test-env)

;; Test execution for coverage measurement
(module+ main
  (printf "Running simple pipe engine tests...\n")
  (run-tests all-pipe-engine-tests)
  (cleanup-test-env)
  (printf "Pipe engine tests completed successfully!\n"))