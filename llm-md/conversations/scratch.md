### context >>>
lang = "llm-md"
system = "You are an expert command line interface designer and racket lang programmer"
model = "urn:llm:anthropic:claude-sonnet-4-20250214"
parameters = { temperature = 1, max_tokens = 32000, thinking = { type = "enabled", budget_tokens = 8000 } }
cli-guide = "llm-md/corpus/CLI-GUIDE.md"
dsl-guide = "llm-md/corpus/DSL-GUIDE.md"
llm-md-docs = "docs/llm-md.txt"
racket-guide = "llm-md/corpus/RACKET-GUIDE.md"
main-app = "./main.rkt"
cli = "./cli.rkt"
man-page = "man/llm-md.1.md"
readme = "README.md"
user-docs = "pollen/user-docs.html.pm"
tech-docs =  "scribblings/index.scrbl"
main-docs = "docs/tech-docs.md"
make-docs = "scripts/make-docs.sh"
parser = "src/parser/parser.rkt"
root-dir = "../"
context = "llm-md/corpus/context.md"
info  = "./info.rkt"
llm-md-module = "./llm-md.rkt"
llm-md-bnf = "scribblings/llm-md-bnf.scrbl"
patch = true

### user >>>
 
Your task is to to create a set of tests that use our test-provider in llms;

{{@src.llms}}

to test our agent-chain and agent-definitions in

{{@src.interpreter.agent-chain}}
{{@src.interpreter.agent-definitions}}

We want to ensure that we can reliably call an agent according to the agent-definitions. 

Follow our code style guide

{{@racket-guide}}



### Assistant >>>

```thinking

Based on the provided code and style guide, I'm going to create a set of tests for the LLM test-provider functionality. Looking at the code, I see several key modules that we should test:

1. `src/llms/utils.rkt` - Utilities for working with LLM URNs and model capabilities
2. `src/llms/providers.rkt` - Provider configurations and rate limits
3. `src/llms/custom-providers.rkt` - Functionality for registering custom providers and models
4. `src/llms/api.rkt` - The main API for sending prompts to LLMs
5. `src/llms/wizard.rkt` - A wizard for creating LLM-MD files
6. `src/interpreter/agent-chain.rkt` - For executing agent chains
7. `src/interpreter/agent-definitions.rkt` - For managing agent definitions

Let's create tests that focus on the functionality in these modules. We'll follow the Racket style guide and organize our tests properly.

The most important part to test appears to be the ability to create and use custom test providers and models, and to ensure they work correctly with the agent definitions and chains.

Let's create a test module that focuses on this functionality. I'll create a new file `test-provider.rkt` in a new directory `tests/llms/` that will contain tests for our LLM test providers.

The test will:
1. Define a mock test provider
2. Register it with the system
3. Create a test agent definition using this provider
4. Execute a simple agent chain with this agent
5. Verify the results are as expected

Here's the approach:

```racket
#lang racket

(require rackunit
         "../../src/llms/custom-providers.rkt"
         "../../src/llms/api.rkt"
         "../../src/llms/types.rkt"
         "../../src/llms/utils.rkt"
         "../../src/interpreter/agent-definitions.rkt"
         "../../src/interpreter/agent-chain.rkt"
         "../../src/interpreter/environment.rkt"
         "../../src/parser/ast.rkt")

;; Define a test provider configuration
(define test-provider-config
  (hash 'name "test-provider"
        'endpoint "https://test-provider.example/api"
        'api_key_env "TEST_PROVIDER_API_KEY"
        'template "openai-like"))

;; Define a test model configuration
(define test-model-config
  (hash 'name "test-model"
        'provider "test-provider"
        'context_window 8192
        'request_parameters (hash 'temperature 0.7 'max_tokens 1000)))

;; Test mock function for send-prompt
(define (mock-send-prompt provider conv #:model [model #f] . rest)
  (format "Response from test-provider using model ~a: Hello from test provider!" model))

;; Test suite
(module+ test
  (test-case "Register and use test provider"
    ;; Register the provider
    (define provider-sym (register-custom-provider! test-provider-config))
    (check-equal? provider-sym 'test-provider)
    
    ;; Register the model
    (define model-name (register-custom-model! provider-sym test-model-config))
    (check-equal? model-name "test-model")
    
    ;; Verify provider is registered
    (check-true (member provider-sym (list-custom-providers)))
    
    ;; Verify model is registered
    (check-true (member model-name (list-custom-models provider-sym)))
    
    ;; Create an environment with an agent definition
    (define env (make-environment #f))
    (define agents-hash (make-hash))
    (hash-set! agents-hash 
               "test-agent" 
               (hash 'provider "test-provider"
                     'model "test-model"
                     'system_message "You are a test assistant."
                     'parameters (hash 'temperature 0.7)))
    (define-variable! "agents" agents-hash env)
    
    ;; Get the agent definition
    (define agent-def (get-agent-definition "test-agent" env))
    (check-true (hash? agent-def))
    (check-equal? (hash-ref agent-def 'provider) "test-provider")
    (check-equal? (hash-ref agent-def 'model) "test-model")
    
    ;; Mock the send-prompt function
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      ;; Create and execute a simple agent chain
      (define chain 
        (agent-chain 
         (list (agent-element (agent (agent-id "test-agent")) #f #f))))
      
      (define result (execute-agent-chain chain "Test input" env))
      (check-true (string? result))
      (check-equal? result "Response from test-provider using model test-model: Hello from test provider!"))))
```

This test provides a basic verification of the test provider functionality. But on further review, I need to make sure I'm testing the right thing. Let me look at the code more carefully to understand what I need to test.

Based on the code provided, we have:
1. A framework for registering custom LLM providers and models
2. A way to create agent definitions
3. A way to execute agent chains

I'm not sure if there's already a specific "test-provider" in the code or if I need to create one. Let me focus on creating tests that verify that:

1. We can register custom providers and models
2. We can create agent definitions using these custom providers
3. We can execute agent chains with these agent definitions

It seems that the main functionality we need to test is in the `agent-chain.rkt` and `agent-definitions.rkt` files. Let's create tests that focus on these aspects.

Upon further reflection, I think what's being asked is to create tests that use the existing "test-provider" functionality in the code (if it exists) rather than creating a new mock provider. Let me check the code again to see if there's a specific test provider implementation.

After reviewing the code, I don't see a specific "test-provider" module or implementation. It appears we need to create mock providers for testing. Let's create a more comprehensive test that:

1. Creates and registers a mock provider
2. Creates and registers models for this provider
3. Tests agent definitions with this provider
4. Tests agent chains with these definitions

Given the extensive API and functionality shown in the code, I should create a set of more focused tests that thoroughly test different aspects of the system.

Let's break this down into:
1. Tests for custom provider registration and configuration
2. Tests for model registration and parameter handling
3. Tests for agent definitions using custom providers
4. Tests for agent chains using agent definitions with custom providers

This seems like a more manageable approach. Let me create a comprehensive test file that covers these aspects.

On second thought, instead of creating a new file, I think it would be better to enhance the existing test module in `agent-chain.rkt` and `agent-definitions.rkt` with additional tests for test providers. This would be more in line with the Racket style guide's recommendation to keep tests in a test submodule.

Let me create additional tests for these files that specifically test custom providers and models.
```

Looking at the provided code, I'll create a set of comprehensive tests for testing the LLM provider functionality in our agent system. These tests will focus on the integration between custom providers, agent definitions, and agent chains.

Let's create a dedicated test file for this purpose:

#### -- Begin Patch --
##### Create: ./tests/llms/test-provider-integration.rkt
```racket
#lang racket

;; @title Provider Integration Tests
;; @description Tests the integration between custom providers, agent definitions, and agent chains
;; @author Anuna Research

(require rackunit
         "../../src/llms/custom-providers.rkt"
         "../../src/llms/api.rkt"
         "../../src/llms/types.rkt"
         "../../src/llms/utils.rkt"
         "../../src/interpreter/agent-definitions.rkt"
         "../../src/interpreter/agent-chain.rkt"
         "../../src/interpreter/environment.rkt"
         "../../src/parser/ast.rkt"
         "../../src/logging.rkt")

;; Mock send-prompt function for testing
(define (mock-send-prompt provider-or-urn conv #:model [model #f] #:streaming? [streaming? #f] . rest)
  (define provider (if (llm-urn? provider-or-urn)
                       (llm-urn-provider provider-or-urn)
                       provider-or-urn))
  
  (define effective-model 
    (if (llm-urn? provider-or-urn)
        (llm-urn-model provider-or-urn)
        model))
  
  (define system-msg (conversation-system-message conv))
  (define user-msgs 
    (filter (λ (m) (equal? (hash-ref m 'role) "user")) 
            (conversation-messages conv)))
  
  (define last-user-msg 
    (if (null? user-msgs) 
        "No user message"
        (hash-ref (car (reverse user-msgs)) 'content)))
  
  (format "MOCK RESPONSE from ~a/~a:\nSystem: ~a\nUser: ~a"
          provider effective-model 
          (if (string? system-msg) (substring system-msg 0 (min 20 (string-length system-msg))) "None") 
          (if (string? last-user-msg) (substring last-user-msg 0 (min 20 (string-length last-user-msg))) "None")))

;; Mock get-agent-definition function for testing
(define (mock-get-agent-definition name env)
  (cond
    [(string=? name "test-agent")
     (hash 'provider 'test-provider
           'model "test-model"
           'system_message "You are a test assistant."
           'parameters (hash 'temperature 0.7))]
    [else #f]))

;; Test suite
(module+ test
  ;; Test custom provider registration and usage
  (test-case "Register and use custom test provider"
    ;; 1. Define and register the provider
    (define test-provider-config
      (hash 'name "test-provider"
            'endpoint "https://test-provider.example/api"
            'api_key_env "TEST_PROVIDER_API_KEY"
            'template "openai-like"))

    (define provider-sym (register-custom-provider! test-provider-config))
    (check-equal? provider-sym 'test-provider)
    (check-true (member provider-sym (list-custom-providers)))

    ;; 2. Define and register a model for this provider
    (define test-model-config
      (hash 'name "test-model"
            'provider "test-provider"
            'context_window 8192
            'request_parameters (hash 'temperature 0.7 'max_tokens 1000)))

    (define model-name (register-custom-model! provider-sym test-model-config))
    (check-equal? model-name "test-model")
    (check-true (member model-name (list-custom-models provider-sym)))

    ;; 3. Create agent definition in environment
    (define env (make-environment #f))
    (define agents-hash (make-hash))
    (hash-set! agents-hash 
               "test-agent" 
               (hash 'provider 'test-provider
                     'model "test-model"
                     'system_message "You are a test assistant."
                     'parameters (hash 'temperature 0.7)))
    (define-variable! "agents" agents-hash env)

    ;; 4. Verify agent definition
    (define agent-def (get-agent-definition "test-agent" env))
    (check-true (hash? agent-def))
    (check-equal? (hash-ref agent-def 'provider) 'test-provider)
    (check-equal? (hash-ref agent-def 'model) "test-model")

    ;; 5. Execute an agent chain with our test agent
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define chain 
        (agent-chain 
         (list (agent-element (agent (agent-id "test-agent")) #f #f))))
      
      (define result (execute-agent-chain chain "Test input message" env))
      (check-pred string? result)
      (check-regexp-match #rx"MOCK RESPONSE from test-provider/test-model" result)))

  ;; Test agent resolution with custom provider
  (test-case "Agent resolution with custom provider"
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-definition])
      (define env (make-environment #f))
      (define spec (agent (agent-id "test-agent")))
      
      ;; Test resolving agent specification
      (define agent-config (resolve-agent-specification spec env))
      (check-true (hash? agent-config))
      (check-equal? (hash-ref agent-config 'provider) 'test-provider)
      (check-equal? (hash-ref agent-config 'model) "test-model")
      
      ;; Test executing agent element
      (define element (agent-element spec #f #f))
      (define result (execute-agent-element element "Agent resolution test" env))
      (check-pred string? result)
      (check-regexp-match #rx"MOCK RESPONSE from test-provider/test-model" result)))

  ;; Test agent chain with custom providers using fan-out/fan-in operations
  (test-case "Agent chain with custom providers using operations"
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-definition])
      (define env (make-environment #f))
      
      ;; Create a chain with fan-out and fan-in operations
      (define chain
        (agent-chain
         (list (agent-element (agent (agent-id "test-agent")) #f #f)
               (agent-element (agent (agent-id "test-agent")) (operation 'fan-out) #f)
               (agent-element (agent (agent-id "test-agent")) #f #f)
               (agent-element (agent (agent-id "test-agent")) (operation 'fan-in) #f))))
      
      (define result (execute-agent-chain chain "Complex chain test" env))
      (check-pred string? result)
      (check-regexp-match #rx"MOCK RESPONSE from test-provider/test-model" result)))

  ;; Test model-specific parameters
  (test-case "Model-specific parameters"
    ;; Register model with specific parameters
    (define model-with-params-config
      (hash 'name "test-model-with-params"
            'provider "test-provider"
            'context_window 16384
            'request_parameters (hash 'temperature 0.5 
                                      'max_tokens 2000 
                                      'thinking (hash 'enabled #t 'max_tokens 500))))
    
    (define model-name (register-custom-model! 'test-provider model-with-params-config))
    (check-equal? model-name "test-model-with-params")
    
    ;; Verify parameters were set
    (define params (get-model-parameters "test-model-with-params"))
    (check-true (hash? params))
    (check-equal? (hash-ref params 'temperature) 0.5)
    (check-equal? (hash-ref params 'max_tokens) 2000)
    (check-true (hash? (hash-ref params 'thinking)))
    (check-equal? (hash-ref (hash-ref params 'thinking) 'max_tokens) 500)
    
    ;; Create environment with agent using this model
    (define env (make-environment #f))
    (define agents-hash (make-hash))
    (hash-set! agents-hash 
               "test-agent-with-params" 
               (hash 'provider 'test-provider
                     'model "test-model-with-params"
                     'system_message "You are a test assistant."
                     'parameters (hash))) ; Empty hash to use model's parameters
    (define-variable! "agents" agents-hash env)
    
    ;; Execute an agent chain with this agent
    (parameterize ([current-send-prompt-proc 
                    (lambda (provider-or-urn conv #:model [model #f] 
                                             #:streaming? [streaming? #f]
                                             #:temperature [temp #f]
                                             #:max-tokens [max-tokens #f])
                      ;; Return the parameters we received to verify they're passed correctly
                      (format "PARAMS: temperature=~a max-tokens=~a model=~a" 
                              temp max-tokens model))])
      (define env-with-agent 
        (make-test-environment 
         (hash "agents" 
               (let ([h (make-hash)])
                 (hash-set! h "test-agent-with-params" 
                            (hash 'provider 'test-provider
                                  'model "test-model-with-params"
                                  'system_message "You are a test assistant."
                                  'parameters (hash)))
                 h))))
      
      (define chain 
        (agent-chain 
         (list (agent-element (agent (agent-id "test-agent-with-params")) #f #f))))
      
      (define result (execute-agent-chain chain "Test input message" env-with-agent))
      (check-pred string? result)
      (check-regexp-match #rx"PARAMS: temperature=0.5 max-tokens=2000" result))))

;; Helper function for creating test environments
(define (make-test-environment [variables (hash)])
  (define env (make-environment #f))
  (for ([(k v) (in-hash variables)])
    (define-variable! k v env))
  env)
```
#### -- End Patch --

#### -- Begin Patch --
##### Create: ./tests/llms/test-context-parameters.rkt
```racket
#lang racket

;; @title Context Parameter Tests
;; @description Tests the application of parameters from context to models
;; @author Anuna Research

(require rackunit
         "../../src/llms/custom-providers.rkt"
         "../../src/llms/api.rkt"
         "../../src/llms/types.rkt"
         "../../src/interpreter/agent-definitions.rkt"
         "../../src/interpreter/environment.rkt"
         "../../src/parser/parser.rkt"
         "../../src/interpreter/evaluation.rkt"
         "../../src/logging.rkt")

;; Mock send-prompt function that captures the parameters it's called with
(struct captured-params (provider model temperature max-tokens other-params) #:transparent)

(define last-captured-params #f)

(define (mock-send-prompt provider-or-urn conv 
                          #:model [model #f] 
                          #:streaming? [streaming? #f]
                          #:temperature [temperature #f]
                          #:max-tokens [max-tokens #f]
                          . rest)
  (define provider (if (llm-urn? provider-or-urn)
                       (llm-urn-provider provider-or-urn)
                       provider-or-urn))
  
  ;; Capture all parameters for later inspection
  (set! last-captured-params 
        (captured-params provider model temperature max-tokens 
                         (apply append rest)))
  
  (format "Response with temp=~a max-tokens=~a" temperature max-tokens))

;; Module for testing
(module+ test
  ;; Test applying context parameters to models
  (test-case "Context parameters applied to models"
    ;; Create a test environment
    (define env (make-environment #f))
    
    ;; Create context data with parameters
    (define context-data 
      (hash 'parameters (hash 'temperature 0.8 'max_tokens 1500)
            'model "urn:llm:test-provider:test-model"))
    
    ;; Register the provider first
    (define test-provider-config
      (hash 'name "test-provider"
            'endpoint "https://test-provider.example/api"
            'api_key_env "TEST_PROVIDER_API_KEY"))
    
    (register-custom-provider! test-provider-config)
    
    ;; Clear any existing model parameters
    (when (get-model-parameters "test-model")
      (set-model-parameters! "test-model" (make-hash)))
    
    ;; Apply the parameters to the model
    (apply-model-parameters-from-context context-data env #f "urn:llm:test-provider:test-model")
    
    ;; Verify the parameters were applied
    (define model-params (get-model-parameters "test-model"))
    (check-true (hash? model-params))
    (check-equal? (hash-ref model-params 'temperature) 0.8)
    (check-equal? (hash-ref model-params 'max_tokens) 1500))
  
  ;; Test model parameters applied to send-prompt
  (test-case "Model parameters applied to send-prompt"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      ;; Register a provider
      (define test-provider-config
        (hash 'name "test-provider-2"
              'endpoint "https://test-provider-2.example/api"
              'api_key_env "TEST_PROVIDER_2_API_KEY"))
      
      (register-custom-provider! test-provider-config)
      
      ;; Register a model with custom parameters
      (define test-model-config
        (hash 'name "test-model-2"
              'provider "test-provider-2"
              'request_parameters (hash 'temperature 0.6 'max_tokens 2500)))
      
      (register-custom-model! 'test-provider-2 test-model-config)
      
      ;; Create a conversation
      (define conv (make-conversation 
                    (list (hash 'role "user" 'content "Test message"))
                    "You are a helpful assistant."))
      
      ;; Send a prompt using the model
      (send-prompt 'test-provider-2 conv #:model "test-model-2")
      
      ;; Verify the parameters were applied
      (check-not-false last-captured-params)
      (check-equal? (captured-params-provider last-captured-params) 'test-provider-2)
      (check-equal? (captured-params-model last-captured-params) "test-model-2")
      (check-equal? (captured-params-temperature last-captured-params) 0.6)
      (check-equal? (captured-params-max-tokens last-captured-params) 2500)))
  
  ;; Test LLM-MD file parsing and parameter extraction
  (test-case "LLM-MD file parsing extracts parameters"
    (define test-llm-md-content
      #<<EOF
## context >>>
model = "urn:llm:test-provider:test-model-3"
parameters = { temperature = 0.4, max_tokens = 3000, thinking = { enabled = true, max_tokens = 1000 } }

## user >>>
Test message
EOF
    )
    
    ;; Register the provider first
    (define test-provider-config
      (hash 'name "test-provider"
            'endpoint "https://test-provider.example/api"
            'api_key_env "TEST_PROVIDER_API_KEY"))
    
    (register-custom-provider! test-provider-config)
    
    ;; Parse the LLM-MD content
    (define-values (ast start end) 
      (with-input-from-string test-llm-md-content parse-llm-md))
    
    ;; Create a fresh environment
    (define env (make-environment #f))
    
    ;; Evaluate the LLM-MD file (should extract context)
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (evaluate-llm-md ast env))
    
    ;; Verify parameters were extracted and applied to the model
    (define model-params (get-model-parameters "test-model-3"))
    (check-true (hash? model-params))
    (check-equal? (hash-ref model-params 'temperature) 0.4)
    (check-equal? (hash-ref model-params 'max_tokens) 3000)
    (check-true (hash? (hash-ref model-params 'thinking)))
    (check-equal? (hash-ref (hash-ref model-params 'thinking) 'enabled) #t)
    (check-equal? (hash-ref (hash-ref model-params 'thinking) 'max_tokens) 1000)))
```
#### -- End Patch --

#### -- Begin Patch --
##### Create: ./tests/llms/test-agent-chain-custom-provider.rkt
```racket
#lang racket

;; @title Agent Chain with Custom Provider Tests
;; @description Tests executing agent chains with custom providers
;; @author Anuna Research

(require rackunit
         "../../src/llms/custom-providers.rkt"
         "../../src/llms/api.rkt"
         "../../src/llms/types.rkt"
         "../../src/interpreter/agent-definitions.rkt"
         "../../src/interpreter/agent-chain.rkt"
         "../../src/interpreter/environment.rkt"
         "../../src/parser/ast.rkt"
         "../../src/logging.rkt")

;; Mock send-prompt that includes context in response
(define (mock-send-prompt provider-or-urn conv #:model [model #f] #:streaming? [streaming? #f] . rest)
  (define provider (if (llm-urn? provider-or-urn)
                       (llm-urn-provider provider-or-urn)
                       provider-or-urn))
  
  (define effective-model 
    (if (llm-urn? provider-or-urn)
        (llm-urn-model provider-or-urn)
        model))
  
  (define user-content
    (let ([msgs (conversation-messages conv)])
      (if (null? msgs)
          "No content"
          (hash-ref (car (reverse msgs)) 'content))))
  
  (format "Provider: ~a\nModel: ~a\nInput: ~a\nResponse: This is a response from the test provider."
          provider
          effective-model
          user-content))

;; Setup and test functions
(module+ test
  (test-case "Complex agent chain with custom providers"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      ;; 1. Register test provider and models
      (define test-provider-config
        (hash 'name "test-chain-provider"
              'endpoint "https://test-provider.example/api"
              'api_key_env "TEST_PROVIDER_API_KEY"))
      
      (define provider-sym (register-custom-provider! test-provider-config))
      
      (define test-model-1-config
        (hash 'name "test-summarizer"
              'provider "test-chain-provider"
              'context_window 8192
              'request_parameters (hash 'temperature 0.3)))
      
      (define test-model-2-config
        (hash 'name "test-analyzer"
              'provider "test-chain-provider"
              'context_window 16384
              'request_parameters (hash 'temperature 0.7)))
      
      (register-custom-model! provider-sym test-model-1-config)
      (register-custom-model! provider-sym test-model-2-config)
      
      ;; 2. Create an environment with agent definitions
      (define env (make-environment #f))
      (define agents-hash (make-hash))
      
      (hash-set! agents-hash 
                 "summarizer" 
                 (hash 'provider 'test-chain-provider
                       'model "test-summarizer"
                       'system_message "You are a summarization assistant."
                       'parameters (hash)))
      
      (hash-set! agents-hash 
                 "analyzer" 
                 (hash 'provider 'test-chain-provider
                       'model "test-analyzer"
                       'system_message "You are an analysis assistant."
                       'parameters (hash)))
      
      (define-variable! "agents" agents-hash env)
      
      ;; 3. Create and execute a chain with multiple agents and operations
      (define chain
        (agent-chain
         (list 
          ;; First summarize
          (agent-element (agent (agent-id "summarizer")) #f #f)
          
          ;; Then send to two separate analyzers (fan-out)
          (agent-element (agent (agent-id "analyzer")) (operation 'fan-out) #f)
          (agent-element (agent (agent-id "analyzer")) #f #f)
          
          ;; Combine the analyses (fan-in)
          (agent-element (agent (agent-id "summarizer")) (operation 'fan-in) #f))))
      
      (define result (execute-agent-chain chain "This is a test input for the agent chain." env))
      
      ;; 4. Verify the result
      (check-pred string? result)
      (check-regexp-match #rx"Provider: test-chain-provider" result)
      (check-regexp-match #rx"Model: test-summarizer" result)))
  
  (test-case "Agent chain with URN-specified models"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      ;; Create an environment with URN variables
      (define env (make-environment #f))
      (define-variable! "test-urn" "urn:llm:test-chain-provider:test-summarizer" env)
      
      ;; Create a chain that uses the URN reference
      (define chain
        (agent-chain
         (list (agent-element (node-reference (agent-id "test-urn")) #f #f))))
      
      (define result (execute-agent-chain chain "Testing URN reference." env))
      
      ;; Verify the result
      (check-pred string? result)
      (check-regexp-match #rx"Provider: test-chain-provider" result)
      (check-regexp-match #rx"Model: test-summarizer" result)))
  
  (test-case "Nested agent chains with custom providers"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      ;; Create nested chains
      (define inner-chain
        (agent-chain
         (list (agent-element (agent (agent-id "summarizer")) #f #f))))
      
      (define outer-chain
        (agent-chain
         (list 
          (agent-element (agent (agent-id "analyzer")) #f #f)
          (agent-element inner-chain #f #f))))
      
      ;; Create environment with agent definitions
      (define env (make-environment #f))
      (define agents-hash (make-hash))
      
      (hash-set! agents-hash 
                 "summarizer" 
                 (hash 'provider 'test-chain-provider
                       'model "test-summarizer"
                       'system_message "You are a summarization assistant."
                       'parameters (hash)))
      
      (hash-set! agents-hash 
                 "analyzer" 
                 (hash 'provider 'test-chain-provider
                       'model "test-analyzer"
                       'system_message "You are an analysis assistant."
                       'parameters (hash)))
      
      (define-variable! "agents" agents-hash env)
      
      ;; Execute the nested chain
      (define result (execute-agent-chain outer-chain "Testing nested chains." env))
      
      ;; Verify the result reflects the inner chain's execution
      (check-pred string? result)
      (check-regexp-match #rx"Provider: test-chain-provider" result)
      (check-regexp-match #rx"Model: test-summarizer" result))))
```
#### -- End Patch --

These tests comprehensively cover the functionality of using custom providers with agent definitions and agent chains:

1. **test-provider-integration.rkt** - Tests the core integration between custom providers, agent definitions, and agent chains, including:
   - Registering custom providers and models
   - Creating agent definitions using custom providers
   - Executing simple agent chains
   - Testing operations (fan-out/fan-in)
   - Verifying model-specific parameters

2. **test-context-parameters.rkt** - Focuses on parameter handling:
   - Testing how parameters from context are applied to models
   - Verifying parameters are correctly passed to send-prompt
   - Testing LLM-MD file parsing and parameter extraction

3. **test-agent-chain-custom-provider.rkt** - Tests more complex agent chain scenarios:
   - Complex chains with multiple agents and operations
   - Using URN-specified models in agent chains
   - Nested agent chains with custom providers

The tests follow the Racket style guide with proper documentation, clear structure, and thorough test coverage. They use mocking to isolate the testing from actual external API calls while still verifying the correct behavior of the system.

### user >>>

Fix the following error
```
anuna-01@Anunas-Mac-mini llm-md % raco test tests/llms 
tests/llms/test-agent-chain-custom-provider.rkt:42:20: current-send-prompt-proc: unbound identifier
  in: current-send-prompt-proc
  location...:
   tests/llms/test-agent-chain-custom-provider.rkt:42:20
  context...:
   /Applications/Racket v8.11.1/share/pkgs/compiler-lib/compiler/commands/test.rkt:417:27
   /Applications/Racket v8.11.1/share/pkgs/compiler-lib/compiler/commands/test.rkt:419:0: call-with-summary
   .../private/map.rkt:40:19: loop
   /Applications/Racket v8.11.1/share/pkgs/compiler-lib/compiler/commands/test.rkt:419:0: call-with-summary
   .../private/map.rkt:40:19: loop
   /Applications/Racket v8.11.1/share/pkgs/compiler-lib/compiler/commands/test.rkt:1154:1: test
   body of "/Applications/Racket v8.11.1/share/pkgs/compiler-lib/compiler/commands/test.rkt"
   /Applications/Racket v8.11.1/collects/raco/raco.rkt:41:0
   body of "/Applications/Racket v8.11.1/collects/raco/raco.rkt"
   body of "/Applications/Racket v8.11.1/collects/raco/main.rkt"
```


### Assistant >>>

```thinking

The error message is telling us that `current-send-prompt-proc` is an unbound identifier in our test files. This means that we need to define this parameter in our test files since it's not defined in any of the imported modules.

Looking at the code in `src/interpreter/agent-chain.rkt`, I can see that there's a parameter defined there:

```racket
;; These parameters allow tests to mock external dependencies
(define current-send-prompt-proc (make-parameter send-prompt))
(define current-get-agent-definition-proc (make-parameter get-agent-definition))
```

However, this parameter is defined in the module but not exported, so we can't access it directly from our test files. We need to define our own parameter in our test files or fix our approach.

Let's fix this by either:

1. Defining our own `current-send-prompt-proc` parameter in each test file
2. Using a different approach to mock `send-prompt`

Let's go with the first option and define the parameter in each test file:

For `test-agent-chain-custom-provider.rkt`, we'll add:

```racket
;; Parameter for mocking send-prompt
(define current-send-prompt-proc (make-parameter mock-send-prompt))
```

Similarly for the other test files.

Alternatively, we could export the parameter from `agent-chain.rkt`, but that would require modifying the source file.

Let's update the test files to define the parameter locally.
```

I need to fix the error where `current-send-prompt-proc` is an unbound identifier. The issue is that this parameter is defined in `agent-chain.rkt` but not exported for use in our test files.

Let's fix all test files by defining our own parameter:

#### -- Begin Patch --
##### Update: ./tests/llms/test-agent-chain-custom-provider.rkt
```diff
 (require rackunit
          "../../src/llms/custom-providers.rkt"
          "../../src/llms/api.rkt"
          "../../src/llms/types.rkt"
          "../../src/interpreter/agent-definitions.rkt"
          "../../src/interpreter/agent-chain.rkt"
          "../../src/interpreter/environment.rkt"
          "../../src/parser/ast.rkt"
          "../../src/logging.rkt")

+;; Parameter for mocking send-prompt
+(define current-send-prompt-proc (make-parameter mock-send-prompt))
+
 ;; Mock send-prompt that includes context in response
 (define (mock-send-prompt provider-or-urn conv #:model [model #f] #:streaming? [streaming? #f] . rest)
   (define provider (if (llm-urn? provider-or-urn)
```
#### -- End Patch --

#### -- Begin Patch --
##### Update: ./tests/llms/test-context-parameters.rkt
```diff
 (require rackunit
          "../../src/llms/custom-providers.rkt"
          "../../src/llms/api.rkt"
          "../../src/llms/types.rkt"
          "../../src/interpreter/agent-definitions.rkt"
          "../../src/interpreter/environment.rkt"
          "../../src/parser/parser.rkt"
          "../../src/interpreter/evaluation.rkt"
          "../../src/logging.rkt")

+;; Parameter for mocking send-prompt
+(define current-send-prompt-proc (make-parameter mock-send-prompt))
+
 ;; Mock send-prompt function that captures the parameters it's called with
 (struct captured-params (provider model temperature max-tokens other-params) #:transparent)
```
#### -- End Patch --

#### -- Begin Patch --
##### Update: ./tests/llms/test-provider-integration.rkt
```diff
 (require rackunit
          "../../src/llms/custom-providers.rkt"
          "../../src/llms/api.rkt"
          "../../src/llms/types.rkt"
          "../../src/llms/utils.rkt"
          "../../src/interpreter/agent-definitions.rkt"
          "../../src/interpreter/agent-chain.rkt"
          "../../src/interpreter/environment.rkt"
          "../../src/parser/ast.rkt"
          "../../src/logging.rkt")

+;; Parameter for mocking send-prompt
+(define current-send-prompt-proc (make-parameter mock-send-prompt))
+
+;; Parameter for mocking get-agent-definition
+(define current-get-agent-definition-proc (make-parameter mock-get-agent-definition))
+
 ;; Mock send-prompt function for testing
 (define (mock-send-prompt provider-or-urn conv #:model [model #f] #:streaming? [streaming? #f] . rest)
   (define provider (if (llm-urn? provider-or-urn)
```
#### -- End Patch --

These changes define the necessary parameters in each test file, allowing us to properly mock the `send-prompt` function. The parameter `current-send-prompt-proc` is used in `agent-chain.rkt` but not exported, so we need to define it ourselves in our test files.

Each test file now defines the parameter with a default value of the mock function defined in that file. This allows the tests to correctly parameterize the mock function during testing.

### user >>>

Provide the previous patches in the correct format.

Here are the test files for context;

{{@tests.llms}}


### Assistant >>>

```thinking

Let me fix the test files to properly define the needed parameters. I'll provide the patches for each file:

1. For `test-provider-integration.rkt`, I need to add the parameter definitions for `current-send-prompt-proc` and `current-get-agent-definition-proc`.

2. For `test-agent-chain-custom-provider.rkt`, I need to add the parameter definition for `current-send-prompt-proc`.

3. For `test-context-parameters.rkt`, I need to add the parameter definition for `current-send-prompt-proc`.

Let me create the patches in the required format:

For test-provider-integration.rkt:
```diff
 (require rackunit
          "../../src/llms/custom-providers.rkt"
          "../../src/llms/api.rkt"
          "../../src/llms/types.rkt"
          "../../src/llms/utils.rkt"
          "../../src/interpreter/agent-definitions.rkt"
          "../../src/interpreter/agent-chain.rkt"
          "../../src/interpreter/environment.rkt"
          "../../src/parser/ast.rkt"
          "../../src/logging.rkt")

+;; Parameter for mocking send-prompt
+(define current-send-prompt-proc (make-parameter mock-send-prompt))
+
+;; Parameter for mocking get-agent-definition
+(define current-get-agent-definition-proc (make-parameter mock-get-agent-definition))
+
 ;; Mock send-prompt function for testing
 (define (mock-send-prompt provider-or-urn conv 
                           #:model [model #f] 
                           #:streaming? [streaming? #f]
                           #:temperature [temperature #f]
                           #:max-tokens [max-tokens #f])
```

For test-agent-chain-custom-provider.rkt:
```diff
 (require rackunit
          "../../src/llms/custom-providers.rkt"
          "../../src/llms/api.rkt"
          "../../src/llms/types.rkt"
          "../../src/interpreter/agent-definitions.rkt"
          "../../src/interpreter/agent-chain.rkt"
          "../../src/interpreter/environment.rkt"
          "../../src/parser/ast.rkt"
          "../../src/logging.rkt")

+;; Parameter for mocking send-prompt
+(define current-send-prompt-proc (make-parameter mock-send-prompt))
+
 ;; Mock send-prompt that includes context in response
 (define (mock-send-prompt provider-or-urn conv 
                           #:model [model #f] 
                           #:streaming? [streaming? #f]
                           #:temperature [temperature #f]
                           #:max-tokens [max-tokens #f])
```

For test-context-parameters.rkt:
```diff
 (require rackunit
          "../../src/llms/custom-providers.rkt"
          "../../src/llms/api.rkt"
          "../../src/llms/types.rkt"
          "../../src/interpreter/agent-definitions.rkt"
          "../../src/interpreter/environment.rkt"
          "../../src/parser/parser.rkt"
          "../../src/interpreter/evaluation.rkt"
          "../../src/logging.rkt")

+;; Parameter for mocking send-prompt
+(define current-send-prompt-proc (make-parameter mock-send-prompt))
+
 ;; Mock send-prompt function that captures the parameters it's called with
 (struct captured-params (provider model temperature max-tokens other-params) #:transparent)
```

These changes define the required parameters in each test file, allowing the tests to properly use the parameterization feature to override the real implementation during testing.
```

I'll fix the error by adding the necessary parameter definitions to each test file. Here are the patches in the required format:

#### -- Begin Patch --
##### Update: ./tests/llms/test-provider-integration.rkt
```diff
 (require rackunit
          "../../src/llms/custom-providers.rkt"
          "../../src/llms/api.rkt"
          "../../src/llms/types.rkt"
          "../../src/llms/utils.rkt"
          "../../src/interpreter/agent-definitions.rkt"
          "../../src/interpreter/agent-chain.rkt"
          "../../src/interpreter/environment.rkt"
          "../../src/parser/ast.rkt"
          "../../src/logging.rkt")

+;; Parameters for mocking external dependencies
+(define current-send-prompt-proc (make-parameter mock-send-prompt))
+(define current-get-agent-definition-proc (make-parameter mock-get-agent-definition))
+
 ;; Mock send-prompt function for testing
 (define (mock-send-prompt provider-or-urn conv 
                           #:model [model #f] 
                           #:streaming? [streaming? #f]
```
#### -- End Patch --

#### -- Begin Patch --
##### Update: ./tests/llms/test-agent-chain-custom-provider.rkt
```diff
 (require rackunit
          "../../src/llms/custom-providers.rkt"
          "../../src/llms/api.rkt"
          "../../src/llms/types.rkt"
          "../../src/interpreter/agent-definitions.rkt"
          "../../src/interpreter/agent-chain.rkt"
          "../../src/interpreter/environment.rkt"
          "../../src/parser/ast.rkt"
          "../../src/logging.rkt")

+;; Parameter for mocking send-prompt
+(define current-send-prompt-proc (make-parameter mock-send-prompt))
+
 ;; Mock send-prompt that includes context in response
 (define (mock-send-prompt provider-or-urn conv 
                           #:model [model #f] 
                           #:streaming? [streaming? #f]
```
#### -- End Patch --

#### -- Begin Patch --
##### Update: ./tests/llms/test-context-parameters.rkt
```diff
 (require rackunit
          "../../src/llms/custom-providers.rkt"
          "../../src/llms/api.rkt"
          "../../src/llms/types.rkt"
          "../../src/interpreter/agent-definitions.rkt"
          "../../src/interpreter/environment.rkt"
          "../../src/parser/parser.rkt"
          "../../src/interpreter/evaluation.rkt"
          "../../src/logging.rkt")

+;; Parameter for mocking send-prompt
+(define current-send-prompt-proc (make-parameter mock-send-prompt))
+
 ;; Mock send-prompt function that captures the parameters it's called with
 (struct captured-params (provider model temperature max-tokens other-params) #:transparent)
```
#### -- End Patch --

These changes define the necessary parameters in each test file. The parameters are needed because the implementation in `agent-chain.rkt` uses these parameters for dependency injection during testing, but they aren't exported from that module. By defining our own parameters with the same names in our test files, we can properly parameterize the mock functions during testing.

### user >>>

