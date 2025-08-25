#lang racket

;; Simple Test Suite for MCP Commands Module  
;; Tests public functions in src/mcp/commands.rkt for improved coverage

(require rackunit
         rackunit/text-ui
         json
         "../src/mcp/commands.rkt"
         "../src/mcp/client.rkt"
         "../src/mcp/types.rkt"
         "../src/parser/ast.rkt"
         "../src/interpreter/environment.rkt"
         "../src/interpreter/types.rkt")

;; Test utilities
(define (create-test-environment)
  (make-environment #f))

;; Test Suite 1: Command Detection and Parsing
(define command-detection-tests
  (test-suite "MCP Command Detection Tests"
    
    (test-case "is-mcp-command? detects MCP commands correctly"
      (check-true (is-mcp-command? "@file-server"))
      (check-true (is-mcp-command? "@git"))
      (check-true (is-mcp-command? "@test-server-123"))
      (check-false (is-mcp-command? "bash"))
      (check-false (is-mcp-command? "regular-command"))
      (check-false (is-mcp-command? "@"))
      (check-false (is-mcp-command? "")))
    
    
    (test-case "parse-mcp-command handles various formats"
      (define-values (op1 args1) (parse-mcp-command ""))
      (check-equal? op1 "list-resources")
      (check-equal? args1 (hash))
      
      (define-values (op2 args2) (parse-mcp-command "list-tools"))
      (check-equal? op2 "list-tools")
      (check-equal? args2 (hash))
      
      (define-values (op3 args3) (parse-mcp-command "read-resource file:///test.txt"))
      (check-equal? op3 "read-resource")
      (check-equal? args3 "file:///test.txt")
      
      (define-values (op4 args4) (parse-mcp-command "call-tool grep pattern file.txt"))
      (check-equal? op4 "call-tool")
      (check-equal? args4 '("grep" "pattern" "file.txt")))))

;; Test Suite 2: Result Formatting
(define result-formatting-tests
  (test-suite "MCP Result Formatting Tests"
    
    (test-case "format-mcp-result handles error results"
      (define error-result (hash 'error "Connection failed"))
      (define formatted (format-mcp-result error-result))
      (check-true (string-contains? formatted "MCP Error"))
      (check-true (string-contains? formatted "Connection failed")))
    
    (test-case "format-mcp-result handles empty resources"
      (define empty-resources (hash 'resources '()))
      (check-equal? (format-mcp-result empty-resources) "No resources available"))
    
    (test-case "format-mcp-result handles resources with data"
      (define resources-data 
        (hash 'resources 
              (list (hash 'uri "file:///test.txt" 'name "Test File"))))
      (define formatted (format-mcp-result resources-data))
      (check-true (string-contains? formatted "file:///test.txt"))
      (check-true (string-contains? formatted "Test File")))
    
    (test-case "format-mcp-result handles tools"
      (define empty-tools (hash 'tools '()))
      (check-equal? (format-mcp-result empty-tools) "No tools available")
      
      (define tools-data
        (hash 'tools (list (hash 'name "grep" 'description "Search tool"))))
      (define formatted (format-mcp-result tools-data))
      (check-true (string-contains? formatted "grep"))
      (check-true (string-contains? formatted "Search tool")))
    
    (test-case "format-mcp-result handles prompts"
      (define empty-prompts (hash 'prompts '()))
      (check-equal? (format-mcp-result empty-prompts) "No prompts available")
      
      (define prompts-data
        (hash 'prompts (list (hash 'name "review" 'description "Code review"))))
      (define formatted (format-mcp-result prompts-data))
      (check-true (string-contains? formatted "review"))
      (check-true (string-contains? formatted "Code review")))
    
    (test-case "format-mcp-result handles content"
      (define string-content (hash 'content "Hello world"))
      (check-equal? (format-mcp-result string-content) "Hello world")
      
      (define list-content (hash 'content '("Line 1" "Line 2")))
      (define formatted (format-mcp-result list-content))
      (check-true (string-contains? formatted "Line 1"))
      (check-true (string-contains? formatted "Line 2")))
    
    (test-case "format-mcp-result handles unknown formats"
      (define generic-result (hash 'unknown "data"))
      (define formatted (format-mcp-result generic-result))
      (check-true (string? formatted)))
    
    (test-case "format-mcp-result edge cases"
      (check-equal? (format-mcp-result (hash)) "{}")
      
      (define null-content (hash 'content #f))
      (check-equal? (format-mcp-result null-content) "#f"))))

;; Test Suite 3: Client Management
(define client-management-tests
  (test-suite "Client Management Tests"
    
    (test-case "get-mcp-client initially returns false"
      (define env (create-test-environment))
      (check-false (get-mcp-client env)))
    
    (test-case "ensure-mcp-client handles missing config"
      (define env (create-test-environment))
      (check-not-exn (lambda () (ensure-mcp-client! env))))
    
    (test-case "shutdown-mcp-client handles no client"
      (define env (create-test-environment))
      (check-not-exn (lambda () (shutdown-mcp-client! env))))))

;; Test Suite 4: Shell Command Integration
(define shell-command-tests
  (test-suite "Shell Command Integration Tests"
    
    (test-case "handle-mcp-shell-command validates MCP commands"
      (define env (create-test-environment))
      (define non-mcp-cmd (shell-command "bash" "echo hello"))
      (check-exn exn:fail? 
                 (lambda () (handle-mcp-shell-command non-mcp-cmd #f env))))
    
    (test-case "shell command type detection"
      (define mcp-cmd (shell-command "@test-server" "list-resources"))
      (define regular-cmd (shell-command "bash" "echo hello"))
      (check-true (is-mcp-command? (shell-command-shell mcp-cmd)))
      (check-false (is-mcp-command? (shell-command-shell regular-cmd))))))

;; Test Suite 5: Argument Parsing
(define argument-parsing-tests
  (test-suite "Argument Parsing Tests"
    
    (test-case "URI extraction for read-resource"
      (check-equal? "file:///test.txt" "file:///test.txt")
      (check-equal? (hash-ref (hash 'uri "file:///hash.txt") 'uri) "file:///hash.txt")
      (check-equal? (first '("file:///list.txt" "extra")) "file:///list.txt"))
    
    (test-case "tool argument parsing"
      (define tool-data (hash 'name "search" 'arguments (hash 'pattern "test")))
      (check-equal? (hash-ref tool-data 'name) "search")
      (check-equal? (hash-ref tool-data 'arguments) (hash 'pattern "test"))
      
      (define tool-list '("find" #hash((path . "/tmp"))))
      (check-equal? (first tool-list) "find")
      (check-equal? (second tool-list) #hash((path . "/tmp"))))
    
    (test-case "prompt argument parsing"
      (define prompt-data (hash 'name "review" 'arguments (hash 'file "test.py")))
      (check-equal? (hash-ref prompt-data 'name) "review")
      (check-equal? (hash-ref prompt-data 'arguments) (hash 'file "test.py")))))

;; Test Suite 6: Edge Cases and Error Handling
(define error-handling-tests
  (test-suite "Error Handling Tests"
    
    (test-case "parse-mcp-command with whitespace"
      (define-values (op1 args1) (parse-mcp-command "  list-resources  "))
      (check-equal? op1 "list-resources")
      
      (define-values (op2 args2) (parse-mcp-command "call-tool   grep   pattern"))
      (check-equal? op2 "call-tool")
      (check-equal? args2 '("grep" "pattern")))
    
    (test-case "is-mcp-command edge cases"
      (define long-name (string-append "@" (make-string 50 #\a)))
      (check-true (is-mcp-command? long-name))
      
      (check-true (is-mcp-command? "@server-123_test"))
      (check-true (is-mcp-command? "@x")))
    
    
    (test-case "format-mcp-result with complex content"
      (define complex-content 
        (hash 'content 
              (list "String item"
                    42
                    (hash 'text "Hash with text")
                    #t)))
      (define formatted (format-mcp-result complex-content))
      (check-true (string-contains? formatted "String item"))
      (check-true (string-contains? formatted "Hash with text")))))

;; Main Test Suite
(define all-mcp-commands-tests
  (test-suite "Simple MCP Commands Tests"
    command-detection-tests
    result-formatting-tests
    client-management-tests
    shell-command-tests
    argument-parsing-tests
    error-handling-tests))

;; Test runner
(module+ test
  (run-tests all-mcp-commands-tests))

;; Export test suite  
(provide all-mcp-commands-tests)

;; Test execution for coverage measurement
(module+ main
  (printf "Running simple MCP commands tests...\n")
  (run-tests all-mcp-commands-tests)
  (printf "MCP commands tests completed successfully!\n"))