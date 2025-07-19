#lang racket

(require racket/contract
         racket/match
         racket/exn
         racket/string
         net/base64
         uri-old
         "../llms/utils.rkt"
         "../interpreter/utils.rkt"
         "../llms/types.rkt"
         "../logging.rkt"
         "types.rkt"
         "environment.rkt"
         "../parser/ast.rkt"
         "../parser/parser.rkt"
         "../llms/custom-providers.rkt")

(provide (contract-out [register-agent-from-context (-> hash? environment? void?)]
                       [register-models-from-context (-> hash? environment? void?)]))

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
