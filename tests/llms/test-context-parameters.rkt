#lang racket

;; @title Context Parameter Tests
;; @description Tests the application of parameters from context to models
;; @author Anuna Research

(require rackunit
         (only-in "../../src/llms/custom-providers.rkt"
                  register-custom-provider!
                  register-custom-model!
                  get-model-parameters
                  set-model-parameters!
                  set-model-parameters-from-urn!
                  clear-custom-providers!)
         (only-in "../../src/llms/api.rkt" current-send-prompt-proc make-conversation send-prompt)
         "../../src/llms/types.rkt"
         "../../src/interpreter/agent-definitions.rkt"
         "../../src/interpreter/environment.rkt"
         "../../src/parser/parser.rkt"
         "../../src/interpreter/evaluation.rkt"
         "../../src/logging.rkt")

;; Mock send-prompt function that captures the parameters it's called with
(struct captured-params (provider model temperature max-tokens other-params) #:transparent)

(define last-captured-params #f)

(define (mock-send-prompt provider-or-urn
                          conv
                          #:model [model #f]
                          #:streaming? [streaming? #f]
                          #:temperature [temperature #f]
                          #:max-tokens [max-tokens #f]
                          . rest)
  (define provider
    (if (llm-urn? provider-or-urn)
        (llm-urn-provider provider-or-urn)
        provider-or-urn))

  ;; Capture all parameters for later inspection
  (set! last-captured-params
        (captured-params provider model temperature max-tokens (apply append rest)))

  (format "Response with temp=~a max-tokens=~a" temperature max-tokens))
;; Module for testing
(module+ test
  ;; Test applying context parameters to models
  (test-case "Context parameters applied to models"
    (clear-custom-providers!)
    ;; Create a test environment
    (define env (make-environment #f))

    ;; Create context data with parameters
    (define context-data
      (hash 'parameters
            (hash 'temperature 0.8 'max_tokens 1500)
            'model
            "urn:llm:test-provider:test-model"))

    ;; Register the provider first
    (define test-provider-config
      (hash 'name
            "test-provider"
            'endpoint
            "https://test-provider.example/api"
            'api_key_env
            "TEST_PROVIDER_API_KEY"))

    (register-custom-provider! test-provider-config)

    ;; Clear any existing model parameters
    (when (get-model-parameters "test-model")
      (set-model-parameters! "test-model" (make-hash)))

    ;; Apply the parameters to the model
    (set-model-parameters-from-urn! context-data "urn:llm:test-provider:test-model")

    ;; Verify the parameters were applied
    (define model-params (get-model-parameters "test-model"))
    (check-true (hash? model-params))
    (check-equal? (hash-ref model-params 'temperature) 0.8)
    (check-equal? (hash-ref model-params 'max_tokens) 1500))

  ;; Test model parameters applied to send-prompt
  (test-case "Model parameters applied to send-prompt"
    (clear-custom-providers!)
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      ;; Register a provider
      (define test-provider-config
        (hash 'name
              "test-provider-2"
              'endpoint
              "https://test-provider-2.example/api"
              'api_key_env
              "TEST_PROVIDER_2_API_KEY"))

      (register-custom-provider! test-provider-config)

      ;; Register a model with custom parameters
      (define test-model-config
        (hash 'name
              "test-model-2"
              'provider
              "test-provider-2"
              'request_parameters
              (hash 'temperature 0.6 'max_tokens 2500)))

      (register-custom-model! 'test-provider-2 test-model-config)

      ;; Create a conversation
      (define conv
        (make-conversation (list (hash 'role "user" 'content "Test message"))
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
    (clear-custom-providers!)
    (define test-llm-md-content
      #<<EOF
### context >>>
model = "urn:llm:test-provider:test-model-3"
parameters = { temperature = 0.4, max_tokens = 3000, thinking = { enabled = true, max_tokens = 1000 } }

### user >>>
Test message
EOF
      )

    ;; Register the provider first
    (define test-provider-config
      (hash 'name
            "test-provider"
            'endpoint
            "https://test-provider.example/api"
            'api_key_env
            "TEST_PROVIDER_API_KEY"))

    (register-custom-provider! test-provider-config)

    ;; Parse the LLM-MD content
    (define-values (ast start end)
      (with-input-from-string test-llm-md-content (lambda () (parse-llm-md (current-input-port)))))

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
