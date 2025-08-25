#lang racket

#|
 @title{Command Interpreter Regression Tests}
 @author{Anuna Research}
 @date{2025-08-25}

 Regression tests for command interpreter bug fixes including:
 1. string-text AST node support in interpret-expression
 2. Assignment command processing fixes
 3. Expression evaluation edge cases
|#

(require rackunit
         rackunit/text-ui
         "../src/parser/ast.rkt"
         "../src/interpreter/commands.rkt"
         "../src/interpreter/environment.rkt")

(provide run-commands-regression-tests)

;; @function{run-commands-regression-tests}
;; @description{Runs all command interpreter regression tests}
;; @returns{void}
(define (run-commands-regression-tests)
  (run-tests
   (test-suite "Command Interpreter Regression Tests"

     ;; Regression Test 1: string-text AST node support
     (test-suite "string-text AST Node Support"
       
       (test-case "interpret-expression should handle string-text nodes"
         (define env (make-environment #f))
         (define node (string-text "Hello World"))
         (define result (interpret-expression node env))
         (check-equal? result "Hello World"))
       
       (test-case "interpret-expression should handle empty string-text nodes"
         (define env (make-environment #f))
         (define node (string-text ""))
         (define result (interpret-expression node env))
         (check-equal? result ""))
       
       (test-case "interpret-expression should handle string-text with special characters"
         (define env (make-environment #f))
         (define node (string-text "Line 1\nLine 2\tTab\r\nWindows"))
         (define result (interpret-expression node env))
         (check-equal? result "Line 1\nLine 2\tTab\r\nWindows"))
       
       (test-case "interpret-expression should handle string-text with Unicode"
         (define env (make-environment #f))
         (define node (string-text "Hello 世界 🌍"))
         (define result (interpret-expression node env))
         (check-equal? result "Hello 世界 🌍")))

     ;; Regression Test 2: Assignment command processing
     (test-suite "Assignment Command Processing"
       
       (test-case "Assignment with string-text value should work"
         (define env (make-environment #f))
         (define var-node (variable "test_var"))
         (define value-node (string-text "test value"))
         (define assign-cmd (assignment var-node '= value-node))
         (define result (interpret-command assign-cmd #f env))
         (check-equal? result "test value")
         (check-equal? (lookup-variable "test_var" env) "test value"))
       
       (test-case "Assignment with text-content value should still work"
         (define env (make-environment #f))
         (define var-node (variable "test_var2"))
         (define value-node (text-content "text content value"))
         (define assign-cmd (assignment var-node '= value-node))
         (define result (interpret-command assign-cmd #f env))
         (check-equal? result "text content value")
         (check-equal? (lookup-variable "test_var2" env) "text content value"))
       
       (test-case "Assignment with empty string-text should work"
         (define env (make-environment #f))
         (define var-node (variable "empty_var"))
         (define value-node (string-text ""))
         (define assign-cmd (assignment var-node '= value-node))
         (define result (interpret-command assign-cmd #f env))
         (check-equal? result "")
         (check-equal? (lookup-variable "empty_var" env) ""))
       
       (test-case "Assignment should override existing variables"
         (define env (make-environment #f))
         (define-variable! "existing" "old value" env)
         (define var-node (variable "existing"))
         (define value-node (string-text "new value"))
         (define assign-cmd (assignment var-node '= value-node))
         (define result (interpret-command assign-cmd #f env))
         (check-equal? result "new value")
         (check-equal? (lookup-variable "existing" env) "new value")))

     ;; Regression Test 3: Expression evaluation edge cases
     (test-suite "Expression Evaluation Edge Cases"
       
       (test-case "All supported AST node types should evaluate correctly"
         (define env (make-environment #f))
         (define-variable! "test_var" "variable value" env)
         
         ;; Test each supported node type
         (check-equal? (interpret-expression (string-text "string") env) "string")
         (check-equal? (interpret-expression (text-content "text") env) "text")
         (check-equal? (interpret-expression (variable "test_var") env) "variable value")
         (check-equal? (interpret-expression 42 env) 42)
         (check-equal? (interpret-expression "direct string" env) "direct string")
         (check-equal? (interpret-expression #t env) #t)
         (check-equal? (interpret-expression #f env) #f))
       
       (test-case "text-content with numeric strings should parse as numbers when possible"
         (define env (make-environment #f))
         (define node (text-content "42"))
         (define result (interpret-expression node env))
         (check-equal? result 42))
       
       (test-case "text-content with non-numeric strings should remain strings"
         (define env (make-environment #f))
         (define node (text-content "not a number"))
         (define result (interpret-expression node env))
         (check-equal? result "not a number"))
       
       (test-case "Unsupported node types should raise descriptive errors"
         (define env (make-environment #f))
         (define unsupported-node (list 'unsupported 'node 'type))
         (check-exn 
          exn:fail?
          (lambda () (interpret-expression unsupported-node env)))))

     ;; Regression Test 4: Variable reference handling
     (test-suite "Variable Reference Handling"
       
       (test-case "Variable references should resolve correctly"
         (define env (make-environment #f))
         (define-variable! "my_var" "my value" env)
         (define var-ref (variable "my_var"))
         (define result (interpret-expression var-ref env))
         (check-equal? result "my value"))
       
       (test-case "Undefined variable references should raise errors"
         (define env (make-environment #f))
         (define var-ref (variable "undefined_var"))
         (check-exn 
          exn:fail?
          (lambda () (interpret-expression var-ref env))))
       
       (test-case "Variable names with underscores and numbers should work"
         (define env (make-environment #f))
         (define-variable! "var_123" "test value" env)
         (define var-ref (variable "var_123"))
         (define result (interpret-expression var-ref env))
         (check-equal? result "test value")))

     ;; Regression Test 5: Assignment validation and error handling
     (test-suite "Assignment Validation and Error Handling"
       
       (test-case "Assignment with invalid variable should raise error"
         (define env (make-environment #f))
         (define invalid-var "not a variable node")
         (define value-node (string-text "value"))
         (define assign-cmd (assignment invalid-var '= value-node))
         (check-exn 
          exn:fail?
          (lambda () (interpret-command assign-cmd #f env))))
       
       (test-case "Assignment should handle complex nested expressions"
         (define env (make-environment #f))
         (define var-node (variable "complex"))
         ;; Create a nested llm-md-command with assignment inside
         (define inner-assign (assignment (variable "inner") '= (string-text "inner value")))
         (define cmd-node (llm-md-command #f inner-assign))
         (define outer-assign (assignment var-node '= cmd-node))
         
         ;; This should execute the inner command and use its result
         (check-not-exn 
          (lambda () (interpret-command outer-assign #f env)))
         (check-equal? (lookup-variable "inner" env) "inner value")))

     ;; Regression Test 6: Integration with existing functionality  
     (test-suite "Integration with Existing Functionality"
       
       (test-case "Mixed assignment types should work together"
         (define env (make-environment #f))
         
         ;; Set up multiple variables with different value types
         (define assign1 (assignment (variable "str") '= (string-text "string value")))
         (define assign2 (assignment (variable "txt") '= (text-content "42")))
         (define assign3 (assignment (variable "num") '= 123))
         
         (interpret-command assign1 #f env)
         (interpret-command assign2 #f env)
         (interpret-command assign3 #f env)
         
         (check-equal? (lookup-variable "str" env) "string value")
         (check-equal? (lookup-variable "txt" env) 42) ; Should parse as number
         (check-equal? (lookup-variable "num" env) 123))
       
       (test-case "Assignment in agent context should preserve functionality"
         (define env (make-environment #f))
         (define-variable! "__current_agent" "test-agent" env)
         (define-variable! "agent-contracts" (hash) env)
         
         ;; Should work without contract restrictions when no contract exists
         (define assign-cmd (assignment (variable "free_var") '= (string-text "free value")))
         (check-not-exn 
          (lambda () (interpret-command assign-cmd #f env)))
         (check-equal? (lookup-variable "free_var" env) "free value"))))))

;; Performance test for regression
(define (run-performance-regression-tests)
  (test-suite "Performance Regression Tests"
    
    (test-case "Large string assignment should not timeout"
      (define env (make-environment #f))
      (define large-string (make-string 10000 #\a))
      (define var-node (variable "large"))
      (define value-node (string-text large-string))
      (define assign-cmd (assignment var-node '= value-node))
      
      ;; Should complete quickly
      (define start-time (current-inexact-milliseconds))
      (interpret-command assign-cmd #f env)
      (define end-time (current-inexact-milliseconds))
      (define elapsed (- end-time start-time))
      
      (check-true (< elapsed 1000) "Large assignment should complete in under 1 second")
      (check-equal? (string-length (lookup-variable "large" env)) 10000))
    
    (test-case "Many small assignments should scale linearly"
      (define env (make-environment #f))
      (define num-assignments 1000)
      
      (define start-time (current-inexact-milliseconds))
      (for ([i (in-range num-assignments)])
        (define var-name (format "var_~a" i))
        (define value (format "value_~a" i))
        (define assign-cmd (assignment (variable var-name) '= (string-text value)))
        (interpret-command assign-cmd #f env))
      (define end-time (current-inexact-milliseconds))
      (define elapsed (- end-time start-time))
      
      (check-true (< elapsed 5000) "1000 assignments should complete in under 5 seconds")
      (check-equal? (lookup-variable "var_999" env) "value_999"))))

;; Run the tests when this file is executed
(module+ test
  (run-commands-regression-tests)
  (run-performance-regression-tests))

(module+ main
  (run-commands-regression-tests)
  (run-performance-regression-tests)
  (displayln "All command interpreter regression tests completed."))
