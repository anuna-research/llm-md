#lang racket

#|
 @title{Agent Loop Regression Tests}
 @author{Anuna Research}
 @date{2025-08-25}

 Comprehensive regression tests for agent loop bug fixes including:
 1. Parser bug with empty strings in variable assignments
 2. Agent resolution logic fixes
 3. Assignment command processing (string-text support)
 4. Variable assignment parsing from AST
 5. Agent loop execution
 6. Escaped text assignment parsing
|#

(require rackunit
         rackunit/text-ui
         "../src/parser/parser.rkt"
         "../src/parser/ast.rkt"
         "../src/interpreter/commands.rkt"
         "../src/interpreter/environment.rkt"
         "../src/interpreter/agent-loop.rkt"
         "../src/interpreter/agent-definitions.rkt"
         "../src/interpreter/types.rkt"
         "../src/llms/types.rkt")

(provide run-agent-loop-regression-tests)

;; Test data
(define sample-toml-data
  (hash 'contracts
        (hash 'variables
              (hash 'message
                    (hash 'type "string"
                          'scope "shared"
                          'description "A test variable"))
              'agents
              (hash 'test-agent
                    (hash 'description "A test agent"
                          'requires '("message")
                          'provides '("message")))
              'protocols
              (hash 'max-iterations 2))))

;; @function{run-agent-loop-regression-tests}
;; @description{Runs all agent loop regression tests}
;; @returns{void}
(define (run-agent-loop-regression-tests)
  (run-tests
   (test-suite "Agent Loop Regression Tests"

     ;; Regression Test 1: Parser bug with empty strings
     (test-suite "Empty String Assignment Parser Bug Fix"
       
       (test-case "Empty string assignment should parse correctly"
         (define input "{{@variable = \"\"}}")
         (define port (open-input-string input))
         (define-values (result start end) (parse-llm-md port))
         (check-pred llm-md-file? result)
         (define messages (llm-md-file-messages result))
         (check-true (> (length messages) 0)))
       
       (test-case "Non-empty string assignment should still work"
         (define input "{{@variable = \"Hello World\"}}")
         (define port (open-input-string input))
         (define-values (result start end) (parse-llm-md port))
         (check-pred llm-md-file? result))
       
       (test-case "Multiple assignments with empty and non-empty strings"
         (define input "{{@var1 = \"\"}} {{@var2 = \"value\"}} {{@var3 = \"\"}}")
         (define port (open-input-string input))
         (define-values (result start end) (parse-llm-md port))
         (check-pred llm-md-file? result)))

     ;; Regression Test 2: Assignment command processing
     (test-suite "String-text AST Node Support in interpret-expression"
       
       (test-case "string-text nodes should be handled correctly"
         (define env (make-environment #f))
         (define string-text-node (string-text "Hello World"))
         (define result (interpret-expression string-text-node env))
         (check-equal? result "Hello World"))
       
       (test-case "Assignment with string-text value should work"
         (define env (make-environment #f))
         (define var (variable "test"))
         (define value (string-text "test value"))
         (define assign (assignment var '= value))
         (define result (interpret-command assign #f env))
         (check-equal? result "test value")
         (check-equal? (lookup-variable "test" env) "test value")))

     ;; Regression Test 3: Variable assignment parsing from AST
     (test-suite "AST-based Variable Assignment Extraction"
       
       (test-case "extract-assignments-from-ast should find simple assignments"
         (define var (variable "test"))
         (define value (string-text "value"))
         (define assign (assignment var '= value))
         (define cmd (llm-md-command #f assign))
         (define assignments (extract-assignments-from-ast cmd))
         (check-equal? (hash-count assignments) 1)
         (check-equal? (hash-ref assignments 'test) "value"))
       
       (test-case "extract-assignments-from-ast should handle nested structures"
         (define var1 (variable "var1"))
         (define var2 (variable "var2"))
         (define value1 (string-text "value1"))
         (define value2 (text-content "value2"))
         (define assign1 (assignment var1 '= value1))
         (define assign2 (assignment var2 '= value2))
         (define cmd1 (llm-md-command #f assign1))
         (define cmd2 (llm-md-command #f assign2))
         (define content (list (text-content "Some text") cmd1 (text-content "More text") cmd2))
         (define assignments (extract-assignments-from-ast content))
         (check-equal? (hash-count assignments) 2)
         (check-equal? (hash-ref assignments 'var1) "value1")
         (check-equal? (hash-ref assignments 'var2) "value2"))
       
       (test-case "parse-variable-assignments should work with valid LLM-MD"
         (define response "Here is my response.\n\n{{@result = \"success\"}}\n\nDone.")
         (define assignments (parse-variable-assignments response))
         (check-equal? (hash-count assignments) 1)
         (check-equal? (hash-ref assignments 'result) "success")))

     ;; Regression Test 4: Escaped text assignment parsing
     (test-suite "Escaped Text Assignment Parsing"
       
       (test-case "Assignments in escaped-text blocks should be extracted"
       (define escaped-content "{{@code = \"simple function\"}}\n{{@test = \"result\"}}")
       (define escaped-node (escaped-text escaped-content))
       (define assignments (extract-assignments-from-ast escaped-node))
       (check-equal? (hash-count assignments) 2)
       (check-equal? (hash-ref assignments 'code) "simple function")
       (check-equal? (hash-ref assignments 'test) "result"))
       
       (test-case "Invalid LLM-MD in escaped-text should not crash"
         (define escaped-content "This is just regular text without assignments")
         (define escaped-node (escaped-text escaped-content))
         (define assignments (extract-assignments-from-ast escaped-node))
         (check-equal? (hash-count assignments) 0)))

     ;; Regression Test 5: Agent resolution logic
     (test-suite "Agent Resolution Fixes"
       
       (test-case "Contract-defined agents should resolve correctly"
         (define env (make-environment #f))
         (define-variable! "agent-contracts" 
                          (hash 'test-agent
                                (agent-contract 'test-agent #f "Test agent" '() '() '() '() (hash) '() '() '() 30 'default (hash)))
                          env)
         (define agent-ref (node-reference (agent-id "test-agent")))
         (define config (resolve-agent-specification agent-ref env))
         (check-true (hash? config)))
       
       ;; Test removed - resolve-agent-name is internal function
       )

     ;; Regression Test 6: Variable extraction for agents
     (test-suite "Variable Extraction for Agents"
       
       (test-case "extract-variables-for-agent should work with contracts"
         (define env (make-environment #f))
         (define-variable! "message" "Hello World" env)
         (define-variable! "other" "Other Value" env)
         (define agent-contracts
           (hash 'test-agent
                 (agent-contract 'test-agent #f "Test agent" '(message) '() '() '() (hash) '() '() '() 30 'default (hash))))
         (define var-contracts
           (hash 'message
                 (variable-contract 'message "string" "Test variable" 'shared #f #f #f #f #f #f)))
         
         (define variables (extract-variables-for-agent "test-agent" agent-contracts var-contracts env))
         (check-equal? (hash-count variables) 1)
         (check-equal? (hash-ref variables 'message) "Hello World"))
       
       (test-case "generate-variable-prompt should create proper prompt"
         (define variables (hash 'var1 "value1" 'var2 "value2"))
         (define agent-contracts
           (hash 'test-agent
                 (agent-contract 'test-agent #f "Test agent" '(var1 var2) '(result) '() '() (hash) '() '() '() 30 'default (hash))))
         
         (define prompt (generate-variable-prompt "test-agent" variables agent-contracts "Initial input"))
         (check-true (string-contains? prompt "@var1 = \"value1\""))
         (check-true (string-contains? prompt "@var2 = \"value2\""))
         (check-true (string-contains? prompt "{{@result = value}}"))
         (check-true (string-contains? prompt "Initial input"))))

     ;; Regression Test 7: Environment variable updates
     (test-suite "Environment Variable Updates"
       
       (test-case "update-environment-with-variables should set variables correctly"
         (define env (make-environment #f))
         (define assignments (hash 'var1 "value1" 'var2 42 'var3 #t))
         (update-environment-with-variables assignments env)
         (check-equal? (lookup-variable "var1" env) "value1")
         (check-equal? (lookup-variable "var2" env) 42)
         (check-equal? (lookup-variable "var3" env) #t))))))

;; Integration test: Full agent loop execution mock
(define (run-integration-tests)
  (test-suite "Agent Loop Integration Tests"
    
    (test-case "Complete agent loop workflow simulation"
      ;; This test simulates a complete agent loop without actual LLM calls
      (define env (make-environment #f))
      
      ;; Set up contracts
      (define var-contracts
        (hash 'result
              (variable-contract 'result "string" "Result variable" 'loop #f #f #f #f #f #f)))
      (define agent-contracts
        (hash 'calculator
              (agent-contract 'calculator #f "Calculator agent" '() '(result) '() '() (hash) '() '() '() 30 'default (hash))))
      
      (define-variable! "var-contracts" var-contracts env)
      (define-variable! "agent-contracts" agent-contracts env)
      (define-variable! "protocols" (hash 'max-iterations 1) env)
      
      ;; Test variable extraction
      (define variables (extract-variables-for-agent "calculator" agent-contracts var-contracts env))
      (check-equal? (hash-count variables) 0) ; calculator requires no variables
      
      ;; Test prompt generation
      (define prompt (generate-variable-prompt "calculator" variables agent-contracts "Calculate 2+2"))
      (check-true (string-contains? prompt "Calculate 2+2"))
      (check-true (string-contains? prompt "{{@result = value}}"))
      
      ;; Test assignment parsing
      (define mock-response "The answer is 4.\n\n{{@result = \"4\"}}")
      (define assignments (parse-variable-assignments mock-response))
      (check-equal? (hash-count assignments) 1)
      (check-equal? (hash-ref assignments 'result) "4")
      
      ;; Test environment update
      (update-environment-with-variables assignments env)
      (check-equal? (lookup-variable "result" env) "4"))))

;; Run all tests
(module+ test
  (run-agent-loop-regression-tests)
  (run-integration-tests))

;; Export for external test running
(module+ main
  (run-agent-loop-regression-tests)
  (run-integration-tests)
  (displayln "All agent loop regression tests completed."))
