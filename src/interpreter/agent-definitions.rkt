#lang racket

(require racket/contract
         "environment.rkt"
         "types.rkt"
         "../llms/utils.rkt"
         "../llms/types.rkt"
         "../llms/api.rkt"
         "../llms/custom-providers.rkt"
         "../logging.rkt")

(provide (contract-out
          [register-agent-from-context (-> hash? environment? void?)]
          [get-agent-definition (-> string? environment? (or/c hash? #f))]
          [register-models-from-context (-> hash? environment? void?)]
          [apply-model-parameters-from-context
           (-> hash? environment? (or/c string? #f) (or/c string? #f) (or/c string? #f) void?)]))

;; Register agents from context TOML data
(define (register-agent-from-context context-data env)
  (log-debug "Registering agents from context")

  ;; Check if we have an agents array in the context
  (define agents-data (hash-ref context-data 'agents #f))

  (when agents-data
    (log-debug "Found agents in context: ~a" agents-data)

    ;; Create the agents hash in the environment if it doesn't exist
    (define agents-hash
      (let ([existing (lookup-variable/default "agents" env #f)])
        (if (and (hash? existing) (not (immutable? existing)))
            existing ; Reuse if it's already a mutable hash
            (let ([new-hash (make-hash)])
              (define-variable! "agents" new-hash env) ; Define/overwrite with a mutable hash
              new-hash))))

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
  (define models-array
    (cond
      [(hash-has-key? context-data 'models) (hash-ref context-data 'models)]
      [(hash-has-key? context-data "models") (hash-ref context-data "models")]
      [else '()]))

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
              (with-handlers ([exn:fail? (lambda (e)
                                           (log-warning "Could not parse URN '~a': ~a"
                                                        model-urn-val
                                                        (exn-message e)))])
                (let* ([parsed-urn (parse-llm-urn model-urn-val)]
                       [model-id-for-params (llm-urn-model parsed-urn)])
                  (unless (string=? model-id-for-params "")
                    (log-info
                     "Associating 'parameters' from 'models' array entry for alias '~a' with model ~s (URN ~s)"
                     model-alias-name
                     model-id-for-params
                     model-urn-val)
                    (set-model-parameters! model-id-for-params model-specific-params)))))))))))

;; @function apply-model-parameters-from-context
;; @description Apply top-level parameters to models based on context and CLI settings
;; @param context-data The TOML context data hash
;; @param env The environment containing model settings
;; @param cli-model-urn The model URN specified via CLI (or #f)
;; @param effective-model-urn The effective model URN being used
;; @param file-model-urn The model URN specified in the file's context
;; @return void
(define (apply-model-parameters-from-context context-data
                                             env
                                             cli-model-urn
                                             effective-model-urn
                                             file-model-urn)
  (log-debug
   "apply-model-parameters-from-context: cli-model-urn=~a, effective-model-urn=~a, file-model-urn=~a"
   cli-model-urn
   effective-model-urn
   file-model-urn)

  (define file-top-level-parameters (get-hash-value context-data "parameters" #f))

  ;; Always apply file's top-level parameters to the file-defined model, if it exists.
  ;; This ensures the file's model is always configured, even if not the effective model for this run.
  (when (and file-model-urn
             (string? file-model-urn)
             (hash? file-top-level-parameters)
             (not (hash-empty? file-top-level-parameters))
             (regexp-match? #rx"^urn:llm:" file-model-urn))
    (log-info "Applying top-level file 'parameters' to file-defined default model '~s'"
              file-model-urn)
    (with-handlers ([exn:fail?
                     (lambda (e)
                       (log-warning "Could not parse URN '~a': ~a" file-model-urn (exn-message e)))])
      (let* ([parsed-urn (parse-llm-urn file-model-urn)]
             [model-name-from-urn (llm-urn-model parsed-urn)])
        (unless (string=? model-name-from-urn "")
          (set-model-parameters! model-name-from-urn file-top-level-parameters)))))

  ;; Process [[models]] entries to apply their parameters
  (define models-list
    (cond
      [(hash-has-key? context-data "models") (hash-ref context-data "models")]
      [(hash-has-key? context-data 'models) (hash-ref context-data 'models)]
      [else #f]))

  (log-debug "Found models list: ~a" models-list)

  (when (list? models-list)
    (for ([model-data models-list])
      (when (hash? model-data)
        (define model-name (get-hash-value model-data "name" #f))
        (define model-urn (get-hash-value model-data "urn" #f))
        (define model-params (get-hash-value model-data "parameters" #f))

        (when (and model-urn model-params)
          (with-handlers ([exn:fail?
                           (lambda (e)
                             (log-warning "Could not parse URN '~a': ~a" model-urn (exn-message e)))])
            (let* ([parsed-urn (parse-llm-urn model-urn)]
                   [extracted-model-name (llm-urn-model parsed-urn)])
              (log-debug "Extracted model name from URN ~a: ~a" model-urn extracted-model-name)
              (when (and extracted-model-name (not (string=? extracted-model-name "")))
                (log-debug "Applying parameters from [[models]] entry to model ~a: ~a"
                           extracted-model-name
                           model-params)
                (set-model-parameters! extracted-model-name model-params)

                ;; Also apply to the model name alias if different
                (when (and model-name (not (equal? model-name extracted-model-name)))
                  (log-debug "Also applying parameters to model alias ~a" model-name)
                  (set-model-parameters! model-name model-params))))))

        ;; Debug logging for CLI model parameter application
        (when cli-model-urn
          (log-debug "CLI model URN: ~a" cli-model-urn)
          (when (regexp-match? #rx"^urn:llm:" cli-model-urn)
            (with-handlers ([exn:fail? (lambda (e)
                                         (log-warning "Could not parse CLI model URN '~a': ~a"
                                                      cli-model-urn
                                                      (exn-message e)))])
              (let* ([parsed-urn (parse-llm-urn cli-model-urn)]
                     [cli-model-name (llm-urn-model parsed-urn)])
                (log-debug "Extracted CLI model name: ~a" cli-model-name)
                (define cli-params (get-model-parameters cli-model-name))
                (log-debug "CLI model parameters: ~a" cli-params))))))

      (when cli-model-urn
        (log-info
         "CLI model '~s' is active. Top-level file 'parameters' will be ignored for it unless explicitly matched in a [[models]] entry with the same URN."
         cli-model-urn)))))

;; Helper function to get hash value supporting string or symbol keys
(define (get-hash-value h k default)
  (if (not (hash? h))
      default
      (if (hash-has-key? h k)
          (hash-ref h k)
          (let ([other-k (cond
                           [(string? k) (string->symbol k)]
                           [(symbol? k) (symbol->string k)]
                           [else #f])])
            (if (and other-k (hash-has-key? h other-k))
                (hash-ref h other-k)
                default)))))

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

    ;; Test applying to file's default model
    (apply-model-parameters-from-context context-data
                                         env
                                         #f
                                         "urn:llm:anthropic:claude-3"
                                         "urn:llm:anthropic:claude-3")

    ;; Verify parameters were applied
    (define model-params (get-model-parameters "claude-3"))
    (check-true (hash? model-params))
    (when model-params
      (check-equal? (hash-ref model-params 'temperature #f) 0.7)
      (check-equal? (hash-ref model-params 'max_tokens #f) 1000))))
