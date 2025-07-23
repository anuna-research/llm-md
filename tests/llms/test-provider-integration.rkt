#lang racket

;; @title Provider Integration Tests
;; @description Tests the integration between custom providers, agent definitions, and agent chains
;; @author Anuna Research

(require rackunit
         (only-in "../../src/llms/custom-providers.rkt"
                  register-custom-provider!
                  list-custom-providers
                  register-custom-model!
                  list-custom-models
                  get-model-parameters
                  clear-custom-providers!)
         (only-in "../../src/llms/api.rkt"
                  conversation?
                  conversation-system-message
                  current-send-prompt-proc
                  conversation-messages)
         "../../src/llms/types.rkt"
         "../../src/llms/utils.rkt"
         (only-in "../../src/interpreter/agent-definitions.rkt"
                  resolve-agent-specification
                  current-get-agent-definition-proc
                  get-agent-definition)
         (only-in "../../src/interpreter/agent-chain.rkt" execute-agent-chain execute-agent-element)
         "../../src/interpreter/environment.rkt"
         "../../src/parser/ast.rkt"
         "../../src/logging.rkt")

;; Mock send-prompt function for testing
(define (mock-send-prompt provider-or-urn
                          conv
                          #:model [model #f]
                          #:streaming? [streaming? #f]
                          #:temperature [temperature #f]
                          #:max-tokens [max-tokens #f])
  (define provider
    (if (llm-urn? provider-or-urn)
        (llm-urn-provider provider-or-urn)
        provider-or-urn))

  (define effective-model
    (if (llm-urn? provider-or-urn)
        (llm-urn-model provider-or-urn)
        model))

  (define system-msg (conversation-system-message conv))
  (define user-msgs (filter (λ (m) (equal? (hash-ref m 'role) "user")) (conversation-messages conv)))

  (define last-user-msg
    (if (null? user-msgs)
        "No user message"
        (hash-ref (car (reverse user-msgs)) 'content)))

  (format "MOCK RESPONSE from ~a/~a:\nSystem: ~a\nUser: ~a"
          provider
          effective-model
          (if (string? system-msg)
              (substring system-msg 0 (min 20 (string-length system-msg)))
              "None")
          (if (string? last-user-msg)
              (substring last-user-msg 0 (min 20 (string-length last-user-msg)))
              "None")))
;; Mock get-agent-definition function for testing
(define (mock-get-agent-definition name env)
  (cond
    [(string=? name "test-agent")
     (hash 'provider
           'test-provider
           'model
           "test-model"
           'system_message
           "You are a test assistant."
           'parameters
           (hash 'temperature 0.7))]
    [else #f]))

;; Test suite
(module+ test
  ;; Test custom provider registration and usage
  (test-case "Register and use custom test provider"
    (clear-custom-providers!)
    ;; 1. Define and register the provider
    (define test-provider-config
      (hash 'name
            "test-provider"
            'endpoint
            "https://test-provider.example/api"
            'api_key_env
            "TEST_PROVIDER_API_KEY"
            'template
            "openai-like"))

    (define provider-sym (register-custom-provider! test-provider-config))
    (check-equal? provider-sym 'test-provider)
    (check-not-false (member provider-sym (list-custom-providers)))

    ;; 2. Define and register a model for this provider
    (define test-model-config
      (hash 'name
            "test-model"
            'provider
            "test-provider"
            'context_window
            8192
            'request_parameters
            (hash 'temperature 0.7 'max_tokens 1000)))

    (define model-name (register-custom-model! provider-sym test-model-config))
    (check-equal? model-name "test-model")
    (check-not-false (member model-name (list-custom-models provider-sym)))

    ;; 3. Create agent definition in environment
    (define env (make-environment #f))
    (define agents-hash (make-hash))
    (hash-set! agents-hash
               "test-agent"
               (hash 'provider
                     'test-provider
                     'model
                     "test-model"
                     'system_message
                     "You are a test assistant."
                     'parameters
                     (hash 'temperature 0.7)))
    (define-variable! "agents" agents-hash env)

    ;; 4. Verify agent definition
    (define agent-def (get-agent-definition "test-agent" env))
    (check-true (hash? agent-def))
    (check-equal? (hash-ref agent-def 'provider) 'test-provider)
    (check-equal? (hash-ref agent-def 'model) "test-model")

    ;; 5. Execute an agent chain with our test agent
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define chain (agent-chain (list (agent-element (agent (agent-id "test-agent")) #f #f))))

      (define result (execute-agent-chain chain "Test input message" env))
      (check-pred conversation? result)
      (define last-msg (last (conversation-messages result)))
      (define content (hash-ref last-msg 'content))
      (check-regexp-match #rx"MOCK RESPONSE from test-provider/test-model" content)))

  ;; Test agent resolution with custom provider
  (test-case "Agent resolution with custom provider"
    (clear-custom-providers!)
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
      (check-pred conversation? result)
      (define last-msg (last (conversation-messages result)))
      (define content (hash-ref last-msg 'content))
      (check-regexp-match #rx"MOCK RESPONSE from test-provider/test-model" content)))

  ;; Test agent chain with custom providers using fan-out/fan-in operations
  (test-case "Agent chain with custom providers using operations"
    (clear-custom-providers!)
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-definition])
      (define env (make-environment #f))

      ;; Create a chain with fan-out and fan-in operations
      (define chain
        (agent-chain (list (agent-element (agent (agent-id "test-agent")) #f #f)
                           (agent-element (agent (agent-id "test-agent")) (operation 'fan-out) #f)
                           (agent-element (agent (agent-id "test-agent")) #f #f)
                           (agent-element (agent (agent-id "test-agent")) (operation 'fan-in) #f))))

      (define result (execute-agent-chain chain "Complex chain test" env))
      (check-pred conversation? result)
      (define last-msg (last (conversation-messages result)))
      (define content (hash-ref last-msg 'content))
      (check-regexp-match #rx"MOCK RESPONSE from test-provider/test-model" content)))

  ;; Test model-specific parameters
  (test-case "Model-specific parameters"
    (clear-custom-providers!)
    ;; Register the test provider first
    (define test-provider-config
      (hash 'name
            "test-provider"
            'endpoint
            "https://test-provider.example/api"
            'api_key_env
            "TEST_PROVIDER_API_KEY"))
    (register-custom-provider! test-provider-config)

    ;; Register model with specific parameters
    (define model-with-params-config
      (hash 'name
            "test-model-with-params"
            'provider
            "test-provider"
            'context_window
            16384
            'request_parameters
            (hash 'temperature 0.5 'max_tokens 2000 'thinking (hash 'enabled #t 'max_tokens 500))))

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
               (hash 'provider
                     'test-provider
                     'model
                     "test-model-with-params"
                     'system_message
                     "You are a test assistant."
                     'parameters
                     (hash))) ; Empty hash to use model's parameters
    (define-variable! "agents" agents-hash env)

    ;; Execute an agent chain with this agent
    (parameterize
        ([current-send-prompt-proc
          (lambda (provider-or-urn
                   conv
                   #:model [model #f]
                   #:streaming? [streaming? #f]
                   #:temperature [temp #f]
                   #:max-tokens [max-tokens #f])
            ;; Return the parameters we received to verify they're passed correctly
            (format "PARAMS: temperature=~a max-tokens=~a model=~a" temp max-tokens model))])
      (define env-with-agent
        (make-test-environment (hash "agents"
                                     (let ([h (make-hash)])
                                       (hash-set! h
                                                  "test-agent-with-params"
                                                  (hash 'provider
                                                        'test-provider
                                                        'model
                                                        "test-model-with-params"
                                                        'system_message
                                                        "You are a test assistant."
                                                        'parameters
                                                        (hash)))
                                       h))))

      (define chain
        (agent-chain (list (agent-element (agent (agent-id "test-agent-with-params")) #f #f))))

      (define result (execute-agent-chain chain "Test input message" env-with-agent))
      (check-pred conversation? result)
      (define last-msg (last (conversation-messages result)))
      (define content (hash-ref last-msg 'content))
      (check-regexp-match #rx"PARAMS: temperature=0.5 max-tokens=2000" content))))

;; Helper function for creating test environments
(define (make-test-environment [variables (hash)])
  (define env (make-environment #f))
  (for ([(k v) (in-hash variables)])
    (define-variable! k v env))
  env)
