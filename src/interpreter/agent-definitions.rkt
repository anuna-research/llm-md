#lang racket

(require "environment.rkt"
         "../llms/utils.rkt"
         "../llms/types.rkt"
         "../logging.rkt")

(provide register-agent-from-context
         get-agent-definition)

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
    (check-equal? (hash-ref agent-def 'model) "gpt-4-turbo-preview")))
