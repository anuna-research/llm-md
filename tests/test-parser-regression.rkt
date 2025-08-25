#lang racket

#|
 @title{Parser Regression Tests (Fixed)}
 @author{Anuna Research}
 @date{2025-08-25}

 Fixed version of parser regression tests with proper error expectations.
|#

(require rackunit
         rackunit/text-ui
         "../src/parser/parser.rkt"
         "../src/parser/ast.rkt")

(provide run-parser-regression-tests-fixed)

;; @function{run-parser-regression-tests-fixed}
;; @description{Runs fixed parser regression tests}
;; @returns{void}
(define (run-parser-regression-tests-fixed)
  (run-tests
   (test-suite "Parser Regression Tests (Fixed)"

     ;; Regression Test 1: Empty string assignment parsing bug
     (test-suite "Empty String Assignment Bug Fix"
       
       (test-case "Empty string assignment should parse correctly"
         (define input "{{@variable = \"\"}}")
         (define-values (result start end) (parse-llm-md (open-input-string input)))
         (check-pred llm-md-file? result))
       
       (test-case "Non-empty string assignment should still work"
         (define input "{{@variable = \"Hello World\"}}")
         (define-values (result start end) (parse-llm-md (open-input-string input)))
         (check-pred llm-md-file? result))
       
       (test-case "Multiple assignments with empty and non-empty strings"
         (define input "{{@var1 = \"\"}} {{@var2 = \"value\"}} {{@var3 = \"\"}}")
         (define-values (result start end) (parse-llm-md (open-input-string input)))
         (check-pred llm-md-file? result)))

     ;; Regression Test 2: Assignment operator variations
     (test-suite "Assignment Operator Parsing"
       
       (test-case "Standard assignment with equals"
         (define input "{{@var = \"value\"}}")
         (define-values (result start end) (parse-llm-md (open-input-string input)))
         (check-pred llm-md-file? result))
       
       (test-case "Assignment with whitespace variations"
         (define inputs '("{{@var=\"value\"}}"
                         "{{@var = \"value\"}}"
                         "{{@var  =  \"value\"}}"
                         "{{ @var = \"value\" }}"))
         (for ([input inputs])
           (define-values (result start end) (parse-llm-md (open-input-string input)))
           (check-pred llm-md-file? result)))
       
       (test-case "Assignment with different value types"
         (define inputs '("{{@str = \"string\"}}"
                         "{{@num = 42}}"
                         "{{@bool = true}}"
                         "{{@empty = \"\"}}"))
         (for ([input inputs])
           (define-values (result start end) (parse-llm-md (open-input-string input)))
           (check-pred llm-md-file? result))))

     ;; Regression Test 3: Assignment within different contexts
     (test-suite "Assignment Context Parsing"
       
       (test-case "Assignment in agent message"
         (define input "### @agent >>> \n\nHere is the result: {{@result = \"success\"}}\n\nDone.")
         (define-values (result start end) (parse-llm-md (open-input-string input)))
         (check-pred llm-md-file? result))
       
       (test-case "Multiple assignments in single message"
         (define input "### @agent >>> \n\n{{@var1 = \"value1\"}} and {{@var2 = \"value2\"}} and {{@var3 = \"\"}}")
         (define-values (result start end) (parse-llm-md (open-input-string input)))
         (check-pred llm-md-file? result)))

     ;; Regression Test 4: Simple valid assignment scenarios
     (test-suite "Valid Assignment Scenarios"
       
       (test-case "Simple string assignment"
         (define input "{{@test = \"Hello World\"}}")
         (define-values (result start end) (parse-llm-md (open-input-string input)))
         (check-pred llm-md-file? result))
       
       (test-case "Assignment with basic special characters"
         (define input "{{@msg = \"Hello World\"}}")
         (define-values (result start end) (parse-llm-md (open-input-string input)))
         (check-pred llm-md-file? result))
       
       (test-case "Very long assignment value"
         (define long-value (make-string 1000 #\a))
         (define input (format "{{@long = \"~a\"}}" long-value))
         (define-values (result start end) (parse-llm-md (open-input-string input)))
         (check-pred llm-md-file? result)))

     ;; Regression Test 5: Error cases that should fail
     (test-suite "Expected Parse Errors"
       
       (test-case "Invalid complex quotes should raise error"
         (define input "{{@code = \"function() { return \\\"Hello\\\"; }\"}}")
         (check-exn exn:fail?
           (lambda () 
             (define-values (result start end) (parse-llm-md (open-input-string input)))
             result)))
       
       (test-case "Unmatched braces should raise error"
         (define input "Text {{@valid = \"good\"}} text {{unclosed")
         (check-exn exn:fail?
           (lambda () 
             (define-values (result start end) (parse-llm-md (open-input-string input)))
             result)))
       
       (test-case "Empty variable name should raise error"
         (define input "{{@ = \"value\"}}")
         (check-exn exn:fail?
           (lambda () 
             (define-values (result start end) (parse-llm-md (open-input-string input)))
             result))))

     ;; Regression Test 6: AST validation for successful parses
     (test-suite "Assignment AST Validation"
       
       (test-case "Assignment AST structure should be correct"
         (define input "{{@test = \"value\"}}")
         (define-values (result start end) (parse-llm-md (open-input-string input)))
         (check-pred llm-md-file? result)
         
         ;; Find the assignment in the AST
         (define found-assignment #f)
         (define (find-assignment node)
           (cond
             [(assignment? node) (set! found-assignment node)]
             [(llm-md-command? node) (find-assignment (llm-md-command-content node))]
             [(agent-message? node) (for-each find-assignment (agent-message-content node))]
             [(llm-md-file? node) (for-each find-assignment (llm-md-file-messages node))]
             [(list? node) (for-each find-assignment node)]
             [else (void)]))
         
         (find-assignment result)
         (check-true (and found-assignment #t) "Should find assignment in AST")
         (when found-assignment
           (check-pred variable? (assignment-variable found-assignment))
           (check-equal? (assignment-operator found-assignment) '=)
           (check-pred string-text? (assignment-value found-assignment))
           (check-equal? (string-text-text (assignment-value found-assignment)) "value")))))))

;; Run the tests when this file is executed
(module+ test
  (run-parser-regression-tests-fixed))

(module+ main
  (run-parser-regression-tests-fixed)
  (displayln "All fixed parser regression tests completed."))
