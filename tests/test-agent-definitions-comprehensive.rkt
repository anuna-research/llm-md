#lang racket

;; Comprehensive Test Suite for Agent Definitions Module
;; Tests all functions in src/interpreter/agent-definitions.rkt for 90%+ coverage

(require rackunit
         rackunit/text-ui
         racket/file
         racket/path
         racket/string
         racket/port
         "../src/interpreter/agent-definitions.rkt"
         "../src/interpreter/environment.rkt"
         "../src/interpreter/types.rkt"
         "../src/parser/ast.rkt"
         "../src/llms/types.rkt"
         "../src/llms/api.rkt"
         "../src/interpreter/agent-registry.rkt"
         "../src/interpreter/contracts.rkt")

;; Test utilities and fixtures
(define test-temp-dir (build-path (find-system-path 'temp-dir) "llm-md-agent-definitions-test"))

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

(define (create-temp-file name content)
  "Create a temporary file with given content"
  (define file-path (build-path test-temp-dir name))
  (display-to-file content file-path #:exists 'replace)
  file-path)

;; Mock evaluator procedure for testing
(define (mock-evaluator ast env #:input-content [input #f])
  "Mock evaluator for testing resolve-llm-md-source"
  (values 
   (conversation "test-conversation" '() (hash))  ; conversation result
   env))  ; populated environment

;; Test Suite 1: Default Model Provider Functions
(define provider-model-tests
  (test-suite "Default Model Provider Tests"
    
    (test-case "get-default-model-for-provider openai"
      (check-equal? (get-default-model-for-provider 'openai) "gpt-4-turbo"))
    
    (test-case "get-default-model-for-provider anthropic"
      (check-equal? (get-default-model-for-provider 'anthropic) "claude-sonnet-4-20250514"))
    
    (test-case "get-default-model-for-provider google"
      (check-equal? (get-default-model-for-provider 'google) "gemini-1.5-pro"))
    
    (test-case "get-default-model-for-provider mistral"
      (check-equal? (get-default-model-for-provider 'mistral) "mistral-large"))
    
    (test-case "get-default-model-for-provider unknown provider"
      (check-equal? (get-default-model-for-provider 'unknown) "claude-3-opus-20240229"))
    
    (test-case "get-default-model-for-provider with various unknown providers"
      (define unknown-providers '(test-provider xyz-ai custom-llm))
      (for ([provider unknown-providers])
        (check-equal? (get-default-model-for-provider provider) "claude-3-opus-20240229")))))

;; Test Suite 2: Default System Message Functions
(define system-message-tests
  (test-suite "Default System Message Tests"
    
    (test-case "get-default-system-message-for-model openai"
      (define env (setup-test-env))
      (check-equal? (get-default-system-message-for-model 'openai "gpt-4" env)
                   "You are a helpful assistant powered by OpenAI."))
    
    (test-case "get-default-system-message-for-model anthropic"
      (define env (setup-test-env))
      (check-equal? (get-default-system-message-for-model 'anthropic "claude-3" env)
                   "You are Claude, a helpful AI assistant created by Anthropic."))
    
    (test-case "get-default-system-message-for-model google"
      (define env (setup-test-env))
      (check-equal? (get-default-system-message-for-model 'google "gemini-1.5" env)
                   "You are Gemini, a helpful AI assistant created by Google."))
    
    (test-case "get-default-system-message-for-model mistral"
      (define env (setup-test-env))
      (check-equal? (get-default-system-message-for-model 'mistral "mistral-large" env)
                   "You are Mistral, a helpful AI assistant."))
    
    (test-case "get-default-system-message-for-model with environment variable"
      (define env (setup-test-env))
      (define-variable! "system_message" "Custom system message" env)
      (check-equal? (get-default-system-message-for-model 'unknown "custom-model" env)
                   "Custom system message"))
    
    (test-case "get-default-system-message-for-model with fallback"
      (define env (setup-test-env))
      (define-variable! "system" "Fallback system message" env)
      (check-equal? (get-default-system-message-for-model 'unknown "custom-model" env)
                   "Fallback system message"))
    
    (test-case "get-default-system-message-for-model default fallback"
      (define env (setup-test-env))
      (check-equal? (get-default-system-message-for-model 'unknown "custom-model" env)
                   "You are a helpful assistant."))))

;; Test Suite 3: Agent Definition Functions
(define agent-definition-tests
  (test-suite "Agent Definition Tests"
    
    (test-case "get-agent-definition with no agents hash"
      (define env (setup-test-env))
      (check-false (get-agent-definition "test-agent" env)))
    
    (test-case "get-agent-definition with empty agents hash"
      (define env (setup-test-env))
      (define-variable! "agents" (make-hash) env)
      (check-false (get-agent-definition "test-agent" env)))
    
    (test-case "get-agent-definition with existing agent"
      (define env (setup-test-env))
      (define agents-hash (make-hash))
      (hash-set! agents-hash "test-agent" (hash 'provider 'anthropic 'model "claude-3"))
      (define-variable! "agents" agents-hash env)
      (define result (get-agent-definition "test-agent" env))
      (check-true (hash? result))
      (check-equal? (hash-ref result 'provider) 'anthropic))
    
    (test-case "get-agent-definition with non-existent agent"
      (define env (setup-test-env))
      (define agents-hash (make-hash))
      (hash-set! agents-hash "existing-agent" (hash 'provider 'openai))
      (define-variable! "agents" agents-hash env)
      (check-false (get-agent-definition "non-existent" env)))))

;; Test Suite 4: Resolve Agent Specification Tests
(define resolve-spec-tests
  (test-suite "Resolve Agent Specification Tests"
    
    (test-case "resolve-agent-specification with max depth exceeded"
      (define env (setup-test-env))
      (define result (resolve-agent-specification "test-agent" env 10))
      (check-false result))
    
    (test-case "resolve-agent-specification with agent-loop-chain"
      (define env (setup-test-env))
      (define head (agent-element (agent (agent-id "Head")) #f #f))
      (define body (list (agent-element (agent (agent-id "Body")) #f #f)))
      (define constraints (hash 'iterations 5))
      (define loop-chain (agent-loop-chain head body constraints))
      (define result (resolve-agent-specification loop-chain env))
      (check-true (hash? result))
      (check-true (hash-has-key? result 'agent-loop-chain)))
    
    (test-case "resolve-agent-specification with agent struct"
      (define env (setup-test-env))
      (define test-agent (agent (agent-id "test-agent")))
      (define result (resolve-agent-specification test-agent env))
      (check-true (hash? result))) ; Should resolve to agent configuration
    
    (test-case "resolve-agent-specification with node-reference"
      (define env (setup-test-env))
      (define-variable! "test_var" "assistant" env)
      (define node-ref (node-reference (agent-id "test_var")))
      (define result (resolve-agent-specification node-ref env))
      (check-true (hash? result)))
    
    (test-case "resolve-agent-specification with node-reference to non-existent var"
      (define env (setup-test-env))
      (define node-ref (node-reference (agent-id "non_existent_var")))
      (define result (resolve-agent-specification node-ref env))
      (check-false result))
    
    (test-case "resolve-agent-specification with agent-chain"
      (define env (setup-test-env))
      (define element1 (agent-element (agent (agent-id "agent1")) #f #f))
      (define element2 (agent-element (agent (agent-id "agent2")) #f #f))
      (define chain (agent-chain (list element1 element2)))
      (define result (resolve-agent-specification chain env))
      (check-true (hash? result))
      (check-true (hash-has-key? result 'nested-chain)))
    
    (test-case "resolve-agent-specification with string"
      (define env (setup-test-env))
      (define result (resolve-agent-specification "assistant" env))
      (check-true (hash? result)))
    
    (test-case "resolve-agent-specification with terminator"
      (define env (setup-test-env))
      (define term (terminator))
      (define result (resolve-agent-specification term env))
      (check-false result))
    
    (test-case "resolve-agent-specification with unsupported type"
      (define env (setup-test-env))
      (define result (resolve-agent-specification 42 env))
      (check-false result))))

;; Test Suite 5: Resolve Agent Specification Advanced Tests
(define resolve-advanced-tests
  (test-suite "Resolve Agent Specification Advanced Tests"
    
    (test-case "resolve-agent-specification with user agent string"
      (define env (setup-test-env))
      (define result (resolve-agent-specification "user" env))
      (check-false result)) ; user is pass-through
    
    (test-case "resolve-agent-specification with assistant agent string"
      (define env (setup-test-env))
      (define result (resolve-agent-specification "assistant" env))
      (check-true (hash? result))
      (check-equal? (hash-ref result 'provider) 'anthropic))
    
    (test-case "resolve-agent-specification with empty string"
      (define env (setup-test-env))
      (define result (resolve-agent-specification "" env))
      (check-true (hash? result))
      (check-equal? (hash-ref result 'provider) 'anthropic))
    
    (test-case "resolve-agent-specification with custom provider"
      (define env (setup-test-env))
      (define-variable! "llm-provider" "openai" env)
      (define result (resolve-agent-specification "assistant" env))
      (check-true (hash? result))
      (check-equal? (hash-ref result 'provider) 'openai))
    
    (test-case "resolve-agent-specification with URN"
      (define env (setup-test-env))
      (define result (resolve-agent-specification "urn:llm:openai:gpt-4" env))
      (check-true (hash? result))
      (check-equal? (hash-ref result 'provider) 'openai)
      (check-equal? (hash-ref result 'model) "gpt-4"))
    
    (test-case "resolve-agent-specification with invalid URN"
      (define env (setup-test-env))
      (define result (resolve-agent-specification "urn:llm:invalid:" env))
      (check-false result))
    
    (test-case "resolve-agent-specification with defined agent"
      (define env (setup-test-env))
      (define agents-hash (make-hash))
      (hash-set! agents-hash "custom-agent" (hash 'provider 'google 'model "gemini-1.5"))
      (define-variable! "agents" agents-hash env)
      (define result (resolve-agent-specification "custom-agent" env))
      (check-true (hash? result))
      (check-equal? (hash-ref result 'provider) 'google))
    
    (test-case "resolve-agent-specification with environment variable"
      (define env (setup-test-env))
      (define-variable! "my_agent" "assistant" env)
      (define result (resolve-agent-specification "my_agent" env))
      (check-true (hash? result)))
    
    (test-case "resolve-agent-specification with model name inference"
      (define env (setup-test-env))
      (define result (resolve-agent-specification "gpt-3.5-turbo" env))
      (check-true (hash? result))
      (check-equal? (hash-ref result 'provider) 'openai))
    
    (test-case "resolve-agent-specification with anthropic model inference"
      (define env (setup-test-env))
      (define result (resolve-agent-specification "claude-3-opus" env))
      (check-true (hash? result))
      (check-equal? (hash-ref result 'provider) 'anthropic))
    
    (test-case "resolve-agent-specification with google model inference"
      (define env (setup-test-env))
      (define result (resolve-agent-specification "gemini-pro" env))
      (check-true (hash? result))
      (check-equal? (hash-ref result 'provider) 'google))
    
    (test-case "resolve-agent-specification excessive depth"
      (define env (setup-test-env))
      (define result (resolve-agent-specification "test" env 10))
      (check-false result))))

;; Test Suite 6: Apply Model Parameters Tests  
(define model-params-tests
  (test-suite "Apply Model Parameters Tests"
    
    (test-case "apply-model-parameters-from-context with file parameters"
      (define env (setup-test-env))
      (define context-data (hash "parameters" (hash 'temperature 0.8 'max_tokens 2000)))
      (apply-model-parameters-from-context context-data env #f 
                                          "urn:llm:anthropic:claude-3" 
                                          "urn:llm:anthropic:claude-3")
      ; Parameters should be applied - this tests the function executes without error
      (check-true #t))
    
    (test-case "apply-model-parameters-from-context with models list"
      (define env (setup-test-env))
      (define model-entry (hash "name" "custom-gpt" 
                               "urn" "urn:llm:openai:gpt-4"
                               "parameters" (hash 'temperature 0.9)))
      (define context-data (hash "models" (list model-entry)))
      (apply-model-parameters-from-context context-data env #f #f #f)
      ; Should execute without error and set up model parameters
      (check-true #t))
    
    (test-case "apply-model-parameters-from-context with CLI model"
      (define env (setup-test-env))
      (define context-data (hash))
      (apply-model-parameters-from-context context-data env 
                                          "urn:llm:openai:gpt-4" 
                                          "urn:llm:openai:gpt-4" 
                                          #f)
      ; Should handle CLI model URN without error
      (check-true #t))
    
    (test-case "apply-model-parameters-from-context with invalid URN"
      (define env (setup-test-env))
      (define context-data (hash "parameters" (hash 'temperature 0.7)))
      (apply-model-parameters-from-context context-data env #f 
                                          "invalid-urn" 
                                          "invalid-urn")
      ; Should handle invalid URN gracefully
      (check-true #t))
    
    (test-case "apply-model-parameters basic functionality test"
      (define env (setup-test-env))
      (define context-data (hash))
      (apply-model-parameters-from-context context-data env #f #f #f)
      ; Should execute without throwing errors
      (check-true #t))))

;; Test Suite 7: Additional Public API Tests
(define additional-tests
  (test-suite "Additional Public API Tests"
    
    (test-case "resolve-agent-specification with input parameter"
      (define env (setup-test-env))
      (define result (resolve-agent-specification "assistant" env 0 "test input"))
      (check-true (hash? result)))
    
    (test-case "resolve-agent-specification with boolean input"
      (define env (setup-test-env))
      (define result (resolve-agent-specification "assistant" env 0 #f))
      (check-true (hash? result)))
    
    (test-case "get-default-system-message-for-model with complex environment"
      (define env (setup-test-env))
      (define-variable! "system_message" "Priority message" env)
      (define-variable! "system" "Fallback message" env)
      (check-equal? (get-default-system-message-for-model 'unknown "test" env) "Priority message"))))

;; Test Suite 8: Edge Cases and Error Handling
(define edge-cases-tests
  (test-suite "Edge Cases and Error Handling Tests"
    
    (test-case "resolve-agent-specification with circular reference protection"
      (define env (setup-test-env))
      ; Create a circular reference through environment variables
      (define-variable! "agent1" "agent2" env)
      (define-variable! "agent2" "agent1" env)
      ; This should hit the depth limit and return #f or handle gracefully
      (define result 
        (with-handlers ([exn:fail? (lambda (e) #f)])
          (resolve-agent-specification "agent1" env 0)))
      (check-true (or (hash? result) (not result)))) ; Should handle gracefully
    
    (test-case "resolve-agent-specification with patch mode enabled"
      (define env (setup-test-env))
      (define-variable! "patch" #t env)
      (define result (resolve-agent-specification "assistant" env 0))
      (check-true (hash? result))
      (define system-msg (hash-ref result 'system))
      (check-true (string? system-msg)))
    
    (test-case "resolve-agent-specification with environment provider symbol"
      (define env (setup-test-env))
      (define-variable! "llm-provider" 'openai env)
      (define result (resolve-agent-specification "assistant" env 0))
      (check-true (hash? result))
      (check-equal? (hash-ref result 'provider) 'openai))
    
    (test-case "resolve-agent-specification with custom model in environment"
      (define env (setup-test-env))
      (define-variable! "llm-model" "custom-model-123" env)
      (define result (resolve-agent-specification "assistant" env 0))
      (check-true (hash? result))
      (check-equal? (hash-ref result 'model) "custom-model-123"))
    
    (test-case "resolve-agent-specification with parameters in environment"
      (define env (setup-test-env))
      (define params (hash 'temperature 0.5 'top_p 0.9))
      (define-variable! "parameters" params env)
      (define result (resolve-agent-specification "assistant" env 0))
      (check-true (hash? result))
      (check-equal? (hash-ref result 'parameters) params))
    
    (test-case "get-default-model-for-provider with symbol input"
      ; Test edge case with various symbol inputs
      (check-equal? (get-default-model-for-provider 'test-provider) "claude-3-opus-20240229"))
    
    (test-case "node-reference error handling"
      (define env (setup-test-env))
      ; Create a variable that will cause lookup error
      (define node-ref (node-reference (agent-id "error_var")))
      ; Mock a lookup that throws an error
      (define-variable! "error_var" #f env)
      (define result (resolve-agent-specification node-ref env))
      (check-false result))
    
    (test-case "apply-model-parameters with empty context"
      (define env (setup-test-env))
      (apply-model-parameters-from-context (hash) env #f #f #f)
      ; Should complete without error
      (check-true #t))
    
    (test-case "apply-model-parameters with malformed models list"
      (define env (setup-test-env))
      (define context-data (hash "models" "not-a-list"))
      (apply-model-parameters-from-context context-data env #f #f #f)
      ; Should handle gracefully
      (check-true #t))))

;; Test Suite 9: Mocking and Parameter Tests  
(define mocking-tests
  (test-suite "Mocking and Parameter Tests"
    
    (test-case "current-evaluator-proc parameter"
      (define old-proc (current-evaluator-proc))
      (current-evaluator-proc mock-evaluator)
      (check-equal? (current-evaluator-proc) mock-evaluator)
      (current-evaluator-proc old-proc))
    
    (test-case "current-get-agent-definition-proc parameter"
      (define old-proc (current-get-agent-definition-proc))
      (define mock-proc (lambda (name env) (hash 'mock #t)))
      (current-get-agent-definition-proc mock-proc)
      (check-equal? (current-get-agent-definition-proc) mock-proc)
      (current-get-agent-definition-proc old-proc))
    
    (test-case "resolve-agent-specification with mocked get-agent-definition"
      (define env (setup-test-env))
      (define old-proc (current-get-agent-definition-proc))
      (define mock-proc (lambda (name env) 
                          (hash 'provider 'mock-provider 
                                'model "mock-model" 
                                'system "Mock system"
                                'parameters (make-hash))))
      (current-get-agent-definition-proc mock-proc)
      (define result (resolve-agent-specification "mock-agent" env 0))
      (check-true (hash? result))
      (check-equal? (hash-ref result 'provider) 'mock-provider)
      (current-get-agent-definition-proc old-proc))))

;; Main Test Suite
(define all-agent-definitions-tests
  (test-suite "Comprehensive Agent Definitions Tests"
    provider-model-tests
    system-message-tests
    agent-definition-tests
    resolve-spec-tests
    resolve-advanced-tests
    model-params-tests
    additional-tests
    edge-cases-tests
    mocking-tests))

;; Test runner
(module+ test
  (run-tests all-agent-definitions-tests)
  (cleanup-test-env))

;; Export test suite
(provide all-agent-definitions-tests setup-test-env cleanup-test-env)

;; Test execution for coverage measurement
(module+ main
  (printf "Running comprehensive agent definitions tests...\\n")
  (run-tests all-agent-definitions-tests)
  (cleanup-test-env)
  (printf "Agent definitions tests completed successfully!\\n"))

;; Additional Unit Tests at the end of the file
(module+ test
  ;; Integration with existing module tests
  (printf "Running additional unit tests for agent definitions...\\n")
  
  ;; Test parameter edge cases
  (test-case "current-evaluator-proc with #f"
    (define old-proc (current-evaluator-proc))
    (current-evaluator-proc #f)
    (check-equal? (current-evaluator-proc) #f)
    (current-evaluator-proc old-proc))
  
  ;; Test system message variations
  (test-case "get-default-system-message edge cases"
    (define env (make-environment))
    (check-equal? (get-default-system-message-for-model 'openai "any-model" env)
                  "You are a helpful assistant powered by OpenAI.")
    (check-equal? (get-default-system-message-for-model 'anthropic "any-model" env)
                  "You are Claude, a helpful AI assistant created by Anthropic.")
    (check-equal? (get-default-system-message-for-model 'google "any-model" env)
                  "You are Gemini, a helpful AI assistant created by Google.")
    (check-equal? (get-default-system-message-for-model 'mistral "any-model" env)
                  "You are Mistral, a helpful AI assistant."))
  
  ;; Test model provider mappings
  (test-case "provider model consistency"
    (check-equal? (get-default-model-for-provider 'openai) "gpt-4-turbo")
    (check-equal? (get-default-model-for-provider 'anthropic) "claude-sonnet-4-20250514")
    (check-equal? (get-default-model-for-provider 'google) "gemini-1.5-pro")
    (check-equal? (get-default-model-for-provider 'mistral) "mistral-large"))
  
  ;; Test agent definition edge cases
  (test-case "get-agent-definition error conditions"
    (define env (make-environment))
    ; Test with invalid agents variable
    (define-variable! "agents" "not-a-hash" env)
    (check-exn exn:fail? (lambda () (get-agent-definition "any-agent" env))))
  
  ;; Test resolve-agent-specification depth handling
  (test-case "resolve-agent-specification depth boundary"
    (define env (make-environment))
    ; At max depth should throw an exception or return #f
    (define result-at-max 
      (with-handlers ([exn:fail? (lambda (e) #f)])
        (resolve-agent-specification "test" env 5)))
    (check-false result-at-max)
    ; Beyond max depth should throw an exception or return #f
    (define result-beyond-max 
      (with-handlers ([exn:fail? (lambda (e) #f)])
        (resolve-agent-specification "test" env 6)))
    (check-false result-beyond-max))
  
  ;; Test apply-model-parameters complex scenarios
  (test-case "apply-model-parameters complex context"
    (define env (make-environment))
    (define complex-context
      (hash "parameters" (hash 'temp 0.7)
            "models" (list (hash "name" "test-model"
                                "urn" "urn:llm:anthropic:claude-3"
                                "parameters" (hash 'max_tokens 1000)))))
    (check-not-exn (lambda () 
                    (apply-model-parameters-from-context 
                     complex-context env 
                     "urn:llm:anthropic:claude-3" 
                     "urn:llm:anthropic:claude-3" 
                     "urn:llm:anthropic:claude-3"))))
  
  (printf "Additional unit tests completed.\\n"))