#lang racket

(require racket/contract
         "environment.rkt"
         "types.rkt"
         "../llms/utils.rkt"
         "../llms/types.rkt"
         "../llms/api.rkt"
         "../llms/custom-providers.rkt"
         "../logging.rkt")

(provide (contract-out [register-agent-from-context (-> hash? environment? void?)]
                       [get-agent-definition (-> string? environment? (or/c hash? #f))]
                       [register-models-from-context (-> hash? environment? void?)]
                       [apply-model-parameters-from-context
                        (-> hash? environment? (or/c string? #f) (or/c string? #f) void?)]))

;; Register agents from context TOML data
(define (register-agent-from-context context-data env)
  (log-debug "Registering agents from context")

  ;; Check if we have an agents array in the context
  (define agents-data (hash-ref context-data 'agents #f))

  (when agents-data
    (log-debug "Found agents in context: ~a" agents-data)

    ;; Create the agents hash in the environment if it doesn't exist
    (define agents-hash
      (or (lookup-variable "agents" env)
          (let ([new-hash (make-hash)])
            (define-variable! "agents" new-hash env)
            new-hash)))

    ;; Process each agent definition
    (for ([agent-def agents-data])
      (define name (hash-ref agent-def 'name #f))
      (when name
        (log-info "Registering agent: ~a" name)

        ;; Check for provider_urn and parse it if present
        (define provider-urn (hash-ref agent-def 'provider_urn #f))
        (define-values (provider model)
          (if (and provider-urn (string? provider-urn) (string-prefix? provider-urn "urn:llm:"))
              (let ([parsed-urn (parse-llm-urn provider-urn)])
                (values (symbol->string (llm-urn-provider parsed-urn)) (llm-urn-model parsed-urn)))
              (values (hash-ref agent-def 'provider "anthropic")
                      (hash-ref agent-def 'model "claude-3-opus-20240229"))))

        ;; Store the agent definition
        (hash-set! agents-hash
                   name
                   (hash 'provider
                         provider
                         'model
                         model
                         'system_message
                         (hash-ref agent-def 'system_message "You are a helpful assistant.")
                         'parameters
                         (hash-ref agent-def 'parameters (make-hash))))))))

;; Get an agent definition from the environment
(define (get-agent-definition name env)
  (define agents-hash (lookup-variable "agents" env))
  (and agents-hash (hash-ref agents-hash name #f)))

;; @function register-models-from-context
;; @description Register model aliases and parameters from context TOML data
;; @param context-data The TOML context data hash
;; @param env The environment to update
;; @return void
(define (register-models-from-context context-data env)
  (log-debug "Registering models from context")

  ;; Process models array for aliases and parameters
  (define models-array (hash-ref context-data 'models '()))

  (when (and (list? models-array) (not (null? models-array)))
    (log-debug "Processing 'models' array from context for aliases and specific parameters.")
    (for ([model-def models-array])
      (when (hash? model-def)
        (with-handlers ([exn:fail?
                         (lambda (e)
                           (log-error "Error processing model definition from 'models' array: ~a"
                                      (exn-message e)))])
          (define model-alias-name (get-hash-value model-def "name" #f))
          (define model-urn-val (get-hash-value model-def "urn" #f))
          (define model-specific-params (get-hash-value model-def "parameters" #f))

          (when (and model-alias-name model-urn-val)
            (log-debug "Defining model alias in environment: ~a = ~s" model-alias-name model-urn-val)
            (define-variable! model-alias-name model-urn-val env)

            (when (and (hash? model-specific-params)
                       (not (hash-empty? model-specific-params))
                       (regexp-match? #rx"^urn:llm:" model-urn-val))
              (let ([match (regexp-match #rx"^urn:llm:([^:]+):(.*)$" model-urn-val)])
                (when match
                  (let ([model-id-for-params (list-ref match 2)])
                    (unless (string=? model-id-for-params "")
                      (log-info
                       "Associating 'parameters' from 'models' array entry for alias '~a' with model ~s (URN ~s)"
                       model-alias-name
                       model-id-for-params
                       model-urn-val)
                      (set-model-parameters! model-id-for-params model-specific-params))))))))))))

;; @function apply-model-parameters-from-context
;; @description Apply top-level parameters to models based on context and CLI settings
;; @param context-data The TOML context data hash
;; @param env The environment containing model settings
;; @param cli-model-urn The model URN specified via CLI (or #f)
;; @param effective-model-urn The effective model URN being used
;; @return void
(define (apply-model-parameters-from-context context-data env cli-model-urn effective-model-urn)
  (log-debug "Applying model parameters from context")

  (define file-top-level-parameters
    (or (get-hash-value context-data "parameters" #f) (get-hash-value context-data 'parameters #f)))

  (if cli-model-urn ; If CLI specified a model
      (log-info
       "CLI model '~s' is active. Top-level file 'parameters' will be ignored for it unless explicitly matched in a [[models]] entry with the same URN."
       cli-model-urn)
      (when (and effective-model-urn
                 (string? effective-model-urn) ; If no CLI model, file's default model is effective
                 (hash? file-top-level-parameters)
                 (not (hash-empty? file-top-level-parameters))
                 (regexp-match? #rx"^urn:llm:" effective-model-urn))
        (log-info "Applying top-level file 'parameters' to file-defined default model '~s'"
                  effective-model-urn)
        (let ([match (regexp-match #rx"^urn:llm:([^:]+):(.*)$" effective-model-urn)])
          (when match
            (let ([model-name-from-urn (list-ref match 2)])
              (unless (string=? model-name-from-urn "")
                (set-model-parameters! model-name-from-urn file-top-level-parameters))))))))

;; Helper function to get hash value with type checking
(define (get-hash-value hash-table key default)
  (if (hash? hash-table)
      (hash-ref hash-table key default)
      default))

(module+ test
  (require rackunit)

  (test-case "register-agent-from-context basic test"
    (define env (make-environment))
    (define context-data
      (hash 'agents
            (list (hash 'name
                        "TestAgent"
                        'provider
                        "anthropic"
                        'model
                        "claude-3-opus-20240229"
                        'system_message
                        "Test system message"))))

    (register-agent-from-context context-data env)
    (define agent-def (get-agent-definition "TestAgent" env))
    (check-true (hash? agent-def))
    (check-equal? (hash-ref agent-def 'provider) "anthropic")
    (check-equal? (hash-ref agent-def 'model) "claude-3-opus-20240229")
    (check-equal? (hash-ref agent-def 'system_message) "Test system message"))

  (test-case "register-agent-from-context with provider_urn"
    (define env (make-environment))
    (define context-data
      (hash 'agents
            (list (hash 'name
                        "UrnAgent"
                        'provider_urn
                        "urn:llm:openai:gpt-4-turbo-preview"
                        'system_message
                        "URN agent"))))

    (register-agent-from-context context-data env)
    (define agent-def (get-agent-definition "UrnAgent" env))
    (check-true (hash? agent-def))
    (check-equal? (hash-ref agent-def 'provider) "openai")
    (check-equal? (hash-ref agent-def 'model) "gpt-4-turbo-preview"))

  (test-case "register-models-from-context test"
    (define env (make-environment))
    (define context-data
      (hash
       'models
       (list (hash "name" "gpt4" "urn" "urn:llm:openai:gpt-4" "parameters" (hash 'temperature 0.9)))))

    ;; Clear any existing model parameters to ensure clean test
    (when (get-model-parameters "gpt-4")
      (set-model-parameters! "gpt-4" (make-hash)))

    (register-models-from-context context-data env)
    (check-equal? (lookup-variable "gpt4" env) "urn:llm:openai:gpt-4")

    ;; Verify parameters were set on the model
    (define model-params (get-model-parameters "gpt-4"))
    (check-true (hash? model-params))
    (when model-params
      (check-equal? (hash-ref model-params 'temperature #f) 0.9)))

  (test-case "apply-model-parameters-from-context test"
    (define env (make-environment))
    (define context-data (hash "parameters" (hash 'temperature 0.7 'max_tokens 1000)))

    ;; Clear any existing model parameters to ensure clean test
    (when (get-model-parameters "claude-3")
      (set-model-parameters! "claude-3" (make-hash)))

    ;; Test applying to effective model when no CLI model
    (apply-model-parameters-from-context context-data env #f "urn:llm:anthropic:claude-3")

    ;; Verify parameters were applied
    (define model-params (get-model-parameters "claude-3"))
    (check-true (hash? model-params))
    (when model-params
      (check-equal? (hash-ref model-params 'temperature #f) 0.7)
      (check-equal? (hash-ref model-params 'max_tokens #f) 1000))))
