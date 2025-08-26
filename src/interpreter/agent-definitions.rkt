#lang racket

(require racket/contract
         "../tools/web-fetch.rkt"
         "environment.rkt"
         "types.rkt"
         "utils.rkt"
         "../tools/file-utils.rkt"
         "constants.rkt"
         "agent-registry.rkt"
         "contracts.rkt"
         "../parser/ast.rkt"
         "../parser/parser.rkt"
         "../llms/utils.rkt"
         "../llms/types.rkt"
         "../llms/api.rkt"
         "../llms/custom-providers.rkt"
         "../logging.rkt"
         racket/string)

(provide (contract-out
          [get-agent-definition (-> string? environment? (or/c hash? #f))]
          [get-default-model-for-provider (-> symbol? string?)]
          [get-default-system-message-for-model (-> symbol? string? environment? string?)]
          [apply-model-parameters-from-context
           (-> hash? environment? (or/c string? #f) (or/c string? #f) (or/c string? #f) void?)]
          [current-evaluator-proc (parameter/c (or/c #f procedure?))]
          [current-get-agent-definition-proc (parameter/c (-> string? environment? (or/c hash? #f)))]
          [resolve-agent-specification
           (->* (any/c environment?)
                (exact-nonnegative-integer? (or/c string? boolean?))
                (or/c hash? #f))]))

;; ===== Constants =====

(define MAX-AGENT-RESOLUTION-DEPTH 5)

;; ===== Parameters for Testing =====

;; Parameters allow tests to mock external dependencies
(define current-evaluator-proc (make-parameter #f))

;; ===== Model and System Message Functions =====

;; @function{get-default-model-for-provider}
;; @description{Returns a default model name for a given LLM provider}
;; @param[provider]{symbol?} The provider symbol (e.g., 'openai, 'anthropic)
;; @returns{string?} A default model name for the provider
(define (get-default-model-for-provider provider)
  (case provider
    [(openai) "gpt-4-turbo"]
    [(anthropic) "claude-sonnet-4-20250514"]
    [(google) "gemini-1.5-pro"]
    [(mistral) "mistral-large"]
    [else
     (log-warning "Unknown provider: ~a, using anthropic's model as default" provider)
     "claude-3-opus-20240229"]))

;; @function{get-default-system-message-for-model}
;; @description{Returns a default system message for a given model}
;; @param[provider]{symbol?} The provider symbol
;; @param[model]{string?} The model name
;; @param[env]{environment?} The environment for context
;; @returns{string?} A default system message
(define (get-default-system-message-for-model provider model env)
  (let ([env-default (lookup-variable/default
                      "system_message"
                      env
                      (lookup-variable/default "system" env "You are a helpful assistant."))])
    (case provider
      [(openai) "You are a helpful assistant powered by OpenAI."]
      [(anthropic) "You are Claude, a helpful AI assistant created by Anthropic."]
      [(google) "You are Gemini, a helpful AI assistant created by Google."]
      [(mistral) "You are Mistral, a helpful AI assistant."]
      [else env-default])))

;; ===== URL and File Handling =====



;; ===== Agent Resolution =====

;; ---------------------------------------------------------------------------
;; resolve-llm-md-source
;; ---------------------------------------------------------------------------
;; Read a file/URL that contains an LLM-MD document, evaluate it (so that it
;; can in turn register models, providers, …) and return an agent-config hash.
;;
;; NOTE:  Requires ‘parse-llm-md’  ‘evaluate-llm-md’  ‘fetch-url-content’
;;        ‘resolve-file-path’  ‘make-environment’  and the env helpers that
;;        already exist in the project.
;; ---------------------------------------------------------------------------
(define (resolve-llm-md-source source-string ; file path or URL
                               parent-env ; environment we came from
                               is-url? ; #t => URL  #f => file
                               depth
                               [input-str #f]) ; text provided to @input
  (log-debug "Resolving LLM-MD source (~a) «~a» depth=~a"
             (if is-url? "URL" "file")
             source-string
             depth)

  ;; -- 1 --------------------------------------------------------------------
  ;; fetch the raw text ------------------------------------------------------
  (define content
    (cond
      [is-url? (fetch-url-simple source-string)]
      [else
       (define p (resolve-file-path source-string))
       (and p (file-exists? p) (with-input-from-file p port->string))]))

  (unless content
    (log-error "Could not read agent source: ~a" source-string)
    #f)

  ;; -- 2 --------------------------------------------------------------------
  ;; parse it ----------------------------------------------------------------
  (define-values (ast _start _end)
    (with-handlers ([exn:fail? (λ (e)
                                 (log-error "Failed to parse agent source «~a»: ~a"
                                            source-string
                                            (exn-message e))
                                 (values #f #f #f))])
      (with-input-from-string content (λ () (parse-llm-md (current-input-port))))))

  ;; If parsing failed, ast will be #f. We must stop and return #f.
  (if (not ast)
      #f
      ;; -- 3 --------------------------------------------------------------------
      ;; Check if this LLM-MD file contains executable agent chains ---------------\
      (let ([agent-messages (filter agent-message? (llm-md-file-messages ast))])

        (if (not (null? agent-messages))
            ;; This file contains executable agent chains - return nested chain config
            (begin
              (log-debug
               "LLM-MD file contains ~a executable agent message(s), treating as nested chain"
               (length agent-messages))
              (hash 'nested-chain-file ast 'source source-string 'input input-str))

            ;; This file only contains configuration - evaluate and extract config
            (let* ([_ (log-debug
                       "LLM-MD file contains only configuration, evaluating for agent config")]
                   ;; -- 3a ---------------------------------------------------------------
                   ;; evaluate it in a fresh child-environment -------------------------
                   [sub-env (make-environment parent-env)] ; Inherit from parent
                   [_ (when input-str
                        (define-variable! "input" input-str sub-env))]
                   [eval-proc (current-evaluator-proc)])
              (unless eval-proc
                (error 'resolve-llm-md-source "Evaluator procedure parameter is not set."))
              (define-values (conv _populated)
                (eval-proc ast sub-env #:input-content input-str)) ; keep conversation

              ;; -- 4 --------------------------------------------------------------------
              ;; extract data we need ----------------------------------------------------
              (let* ([provider-str (lookup-variable/default
                                    "llm-provider"
                                    _populated
                                    (lookup-variable/default "llm-provider" parent-env "anthropic"))]
                     [provider (if (symbol? provider-str)
                                   provider-str
                                   (string->symbol provider-str))]
                     [model-urn (lookup-variable "llm-model" _populated)]
                     [model-id
                      (cond
                        [(and model-urn (string? model-urn) (string-prefix? model-urn "urn:llm:"))
                         (let ([parsed-urn (parse-llm-urn model-urn)]) (llm-urn-model parsed-urn))]
                        [else model-urn])]
                     [base-system-msg
                      (lookup-variable/default
                       "system"
                       _populated
                       (lookup-variable/default "system" _populated "You are a helpful assistant."))]
                     ;; Extract TOML data from the sub-environment's context
                     [sub-toml-data (let ([contexts (filter context-message?
                                                            (llm-md-file-messages ast))])
                                      (if (and contexts (pair? contexts))
                                          (context-message-toml-data (first contexts))
                                          (make-hash)))]
                     ;; Apply patch mode if enabled in agent's context or parent environment
                     [system-msg
                      (apply-patch-mode-if-enabled base-system-msg sub-toml-data parent-env)]
                     [params (lookup-variable/default "parameters" _populated (make-hash))])

                (unless model-id
                  (log-error "Agent source «~a» does not define a model." source-string)
                  #f)

                ;; -- 5 --------------------------------------------------------------------
                ;; build configuration hash -------------------------------------------------
                (hash 'provider
                      provider
                      'model
                      model-id
                      'system
                      system-msg
                      'parameters
                      params
                      'conversation
                      conv)))))))

;; Get an agent definition from the environment
(define (get-agent-definition name env)
  (define agents-hash (lookup-variable "agents" env))
  (and agents-hash (hash-ref agents-hash name #f)))

(define current-get-agent-definition-proc (make-parameter get-agent-definition))

;; @function{resolve-agent-specification}
;; @description{Resolves an agent specification to a concrete configuration}
;; @param[spec]{any/c} The agent specification to resolve
;; @param[env]{environment?} The environment in which to resolve the specification
;; @param[depth]{exact-nonnegative-integer? = 0} The current resolution depth
;; @param[input]{(or/c string? #f) = #f} Optional input string for context
;; @returns{(or/c hash? #f)} The resolved configuration or #f if resolution fails
(define (resolve-agent-specification spec env [depth 0] [input #f])
  (log-info "Resolving agent specification: ~s (depth ~a) type: ~a"
             spec
             depth
             (cond
               [(agent? spec) 'agent]
               [(node-reference? spec) 'node-reference]
               [(agent-chain? spec) 'agent-chain]
               [(agent-loop-chain? spec) 'agent-loop-chain]
               [(string? spec) 'string]
               [(terminator? spec) 'terminator]
               [else 'unknown]))

  (cond
    [(> depth MAX-AGENT-RESOLUTION-DEPTH)
     (log-error "Maximum agent resolution depth (~a) exceeded for spec: ~s"
                MAX-AGENT-RESOLUTION-DEPTH
                spec)
     #f]
    ;; Add explicit handling for agent-loop-chain
    [(agent-loop-chain? spec)
     (log-debug "Found agent-loop-chain spec, should be handled at execute-agent-chain level")
     (hash 'agent-loop-chain spec)]
    [else
     ;; Ensure fresh resolution for each specification - don't reuse previous state
     (cond
       [(agent? spec)
        (let ([agent-name (agent-id-name (agent-identifier spec))])
          (log-debug "Resolving agent struct with name: ~a" agent-name)
          (resolve-agent-name agent-name env (+ depth 1) input))]

       [(node-reference? spec)
       (let* ([var-name (agent-id-name (node-reference-identifier spec))]
       ;; Use with-handlers to catch any circular reference errors
       [var-value
       (with-handlers ([exn:fail? (lambda (e)
       (log-error "Error looking up variable '@~a': ~a"
       var-name
       (exn-message e))
       #f)])
       (lookup-variable var-name env))])
       (log-info "Node reference resolution for '@~a': var-value=~a" var-name var-value)
       (log-info "Agent contracts in env: ~a" (lookup-variable/default "agent-contracts" env #f))
           (if var-value
              (begin
                (log-debug "Resolving agent from variable '@~a' which has value: ~s"
                           var-name
                           var-value)
                (if (string? var-value)
                    (resolve-agent-name var-value env (+ depth 1) input)
                    (resolve-agent-specification var-value env (+ depth 1) input)))
              ;; Check if this agent exists in contracts as fallback
               (let ([agent-contracts (lookup-variable/default "agent-contracts" env (make-hash))])
                 (define contract (hash-ref agent-contracts (string->symbol var-name) #f))
              (if contract
                     (begin
                       (log-debug "Found contract-defined agent '~a', using file's context model" var-name)
                       ;; Create default configuration using file's context
                       (let* ([main-provider-str (lookup-variable/default "llm-provider" env "openai")]
                              [main-provider (if (string? main-provider-str)
                                                 (string->symbol main-provider-str)
                                                 main-provider-str)]
                              [main-model (lookup-variable/default "llm-model" env 
                                                                   (get-default-model-for-provider main-provider))]
                              [base-system-message (lookup-variable/default "system" env "You are a helpful assistant.")]
                              [agent-description (agent-contract-description contract)]
                              [enhanced-system-message (if agent-description
                                                           (string-append base-system-message "\n\n" agent-description)
                                                           base-system-message)]
                              [patch-enabled? (lookup-variable/default "patch" env #f)]
                              [final-system-message (if patch-enabled?
                                                         (string-append enhanced-system-message "\n\n" patch-mode-directive)
                                                         enhanced-system-message)])
                         (hash 'provider main-provider
                               'model main-model 
                               'system final-system-message
                               'parameters (make-hash))))
                     (begin
                       (log-error "Variable '@~a' not found for agent specification." var-name)
                       #f)))))]

       [(agent-chain? spec)
        (log-debug "Found nested agent chain as spec: ~s" spec)
        (hash 'nested-chain spec)]

       ; Handle if spec is already a string
       [(string? spec) (resolve-agent-name spec env (+ depth 1) input)]

       [(terminator? spec)
        (log-debug "Found terminator spec.")
        #f]

       [else
        (log-warning "Unsupported agent specification type: ~s" spec)
        #f])]))

;; @function{apply-agent-contracts}
;; @description{Applies agent contracts to an existing agent configuration}
;; @param[config]{hash?} The agent configuration hash
;; @param[agent-name]{string?} The name of the agent
;; @param[env]{environment?} The environment containing contracts
;; @param[depth]{exact-nonnegative-integer? = 0} The current resolution depth
;; @param[input-str]{(or/c string? #f) = #f} Optional input string
;; @returns{hash?} The agent configuration with contract enhancements applied
(define (apply-agent-contracts config agent-name env [depth 0] [input-str #f])
  (log-debug "Applying contracts for agent: ~a" agent-name)
  (let* ([agent-contracts (lookup-variable/default "agent-contracts" env (make-hash))]
         [contract (hash-ref agent-contracts (string->symbol agent-name) #f)])
    (if contract
        (let* ([current-system (hash-ref config 'system "")]
               [contract-prompt (generate-contract-prompt contract)]
               [enhanced-system (string-append contract-prompt "\n\n" current-system)]
               [updated-config (hash-set config 'system enhanced-system)])
          (log-debug "Enhanced system message for ~a with contract" agent-name)
          ;; Handle agent based on its type
          (let ([agent-type (agent-contract-type contract)]
                [agent-config (agent-contract-config contract)])
            (case agent-type
              [(inline)
               ;; Inline agent definition - use config directly
               (log-debug "Using inline agent definition from contract for ~a" agent-name)
               (let* ([model (hash-ref agent-config 'model)]
                      [provider (or (hash-ref agent-config 'provider #f)
                                    (if (and model (string-prefix? model "urn:llm:"))
                                        (with-handlers ([exn:fail? (lambda (e) 'anthropic)])
                                          (llm-urn-provider (parse-llm-urn model)))
                                        'anthropic))]
                      [system-msg (hash-ref agent-config 'system "")]
                      [params (hash-ref agent-config 'parameters (make-hash))]
                      [final-system (if (string=? system-msg "")
                                        contract-prompt
                                        (string-append contract-prompt "\n\n" system-msg))])
                 (hash 'provider provider 'model model 'system final-system 'parameters params))]
              [(file)
               ;; File-based agent - resolve from source and apply contracts
               (let* ([source (hash-ref agent-config 'source)]
                      [resolved-config (resolve-llm-md-source source env #f depth input-str)])
                 (if resolved-config
                     (apply-agent-contracts resolved-config agent-name env (+ depth 1) input-str)
                     #f))]
              [(url)
               ;; URL-based agent - resolve from source and apply contracts
               (let* ([source (hash-ref agent-config 'source)]
                      [resolved-config (resolve-llm-md-source source env #t depth input-str)])
                 (if resolved-config
                     (apply-agent-contracts resolved-config agent-name env (+ depth 1) input-str)
                     #f))]
              [(urn)
               ;; URN-based agent - resolve URN and apply contracts
               (let* ([urn (hash-ref agent-config 'source)]
                      [resolved-config (with-handlers ([exn:fail? (lambda (e) #f)])
                                         (let* ([parsed-urn (parse-llm-urn urn)]
                                                [provider (llm-urn-provider parsed-urn)]
                                                [model (llm-urn-model parsed-urn)])
                                           (hash 'provider
                                                 provider
                                                 'model
                                                 model
                                                 'system
                                                 "You are a helpful assistant."
                                                 'parameters
                                                 (make-hash))))])
                 (if resolved-config
                     (apply-agent-contracts resolved-config agent-name env (+ depth 1) input-str)
                     #f))]
              ;; Default or legacy - just enhance system message
              [else updated-config])))
        (begin
          (log-debug "No contract found for agent: ~a" agent-name)
          config))))

;; @function{resolve-agent-name}
;; @description{Resolves an agent name (string) to a configuration}
;; @param[name]{string?} The agent name to resolve
;; @param[env]{environment?} The environment in which to resolve the name
;; @param[depth]{exact-nonnegative-integer?} The current resolution depth
;; @param[input-str]{(or/c string? #f)} Optional input string
;; @returns{(or/c hash? #f)} The resolved configuration or #f if resolution fails
(define (resolve-agent-name name env depth [input-str #f])
  (log-debug "resolve-agent-name called with name=~a, depth=~a" name depth)
  (log-debug "Environment has agent-contracts: ~a" (lookup-variable/default "agent-contracts" env #f))

  ;; Check for excessive recursion depth (indicates circular references)
  (when (> depth MAX-AGENT-RESOLUTION-DEPTH)
    (log-error "Maximum agent resolution depth (~a) exceeded for agent: ~a"
               MAX-AGENT-RESOLUTION-DEPTH
               name)
    (error 'resolve-agent-name "Circular reference or excessive depth for agent: ~a" name))

  (cond
    ;; Case 0: "user" agent signifies human input. It doesn't resolve to an LLM config.
    ;; Returning #f will cause execute-agent-element to pass the input through.
    [(string=? name "user")
     (log-debug "Resolving 'user' agent as pass-through (depth ~a)" depth)
     #f]

    ;; Case 0.5: "eval" agent (and "eval!") are special built-in agents.
    ;; Returning #f will cause execute-agent-element to handle them specially.
    [(or (string=? name "eval") (string=? name "eval!"))
     (log-debug "Resolving '~a' agent as special built-in (depth ~a)" name depth)
     #f]

    ;; Case 1: spec is "assistant" or empty string (default agent from main context)
    [(or (string=? name "") (string=? name "assistant"))
     (log-debug "Resolving to default 'assistant' agent (depth ~a)" depth)
     (let* ([main-provider-str (lookup-variable/default "llm-provider" env "anthropic")]
            [main-provider (if (string? main-provider-str)
                               (string->symbol main-provider-str)
                               main-provider-str)]
            [main-model (lookup-variable/default "llm-model" env #f)]
            [base-system-message
             (lookup-variable/default
              "system"
              env
              (lookup-variable/default "system" env "You are a helpful assistant."))]
            ;; Check if patch mode is enabled in environment
            [patch-enabled? (lookup-variable/default "patch" env #f)]
            [main-system-message (if patch-enabled?
                                     (string-append base-system-message "\n\n" patch-mode-directive)
                                     base-system-message)]
            [main-parameters (lookup-variable/default "parameters" env (make-hash))])
       (hash 'provider
             main-provider
             'model
             (or main-model (get-default-model-for-provider main-provider))
             'system
             main-system-message
             'parameters
             main-parameters))]

    ;; Case 2: spec is an LLM-MD URN (string)
    [(string-prefix? name "urn:llm:")
     (log-debug "Attempting to resolve URN: ~a (depth ~a)" name depth)
     (with-handlers ([exn:fail? (lambda (e)
                                  (log-error "Failed to parse URN '~a': ~a" name (exn-message e))
                                  #f)])
       (let* ([parsed-urn (parse-llm-urn name)]
              [provider (llm-urn-provider parsed-urn)]
              [model (llm-urn-model parsed-urn)]
              [base-system-msg (get-default-system-message-for-model provider model env)]
              ;; Check if patch mode is enabled in environment
              [patch-enabled? (lookup-variable/default "patch" env #f)]
              [final-system-msg (if patch-enabled?
                                    (string-append base-system-msg "\n\n" patch-mode-directive)
                                    base-system-msg)])
         (if (and provider model (not (string=? model "")))
             (begin
               (log-debug "Resolved agent from URN: ~a" name)
               (hash 'provider
                     provider
                     'model
                     model
                     'system
                     final-system-msg
                     'parameters
                     (make-hash)))
             (begin
               (log-error "Invalid URN for agent (missing model): ~a" name)
               #f))))]

    ;; Case 3: Agent name is explicitly defined in context (e.g., from [[agents]] table)
    [else
     ;; First check if it's a defined agent
     (let ([agent-def ((current-get-agent-definition-proc) name env)])
       (if agent-def
           ;; Case 3a: Agent is defined
           (begin
             (log-debug "Resolved agent '~a' from context definition (depth ~a)" name depth)
             (let* ([provider-val (hash-ref agent-def 'provider)]
                    [base-system-msg (hash-ref agent-def 'system "Default system prompt.")]
                    ;; Check if patch mode is enabled in the agent definition or environment
                    [patch-enabled? (or (hash-ref agent-def 'patch #f)
                                        (lookup-variable/default "patch" env #f))]
                    [final-system-msg (if patch-enabled?
                                          (string-append base-system-msg "\n\n" patch-mode-directive)
                                          base-system-msg)]
                    [final-hash (hash 'provider
                                      (if (string? provider-val)
                                          (string->symbol provider-val)
                                          provider-val)
                                      'model
                                      (hash-ref agent-def 'model)
                                      'system
                                      final-system-msg
                                      'parameters
                                      (hash-ref agent-def 'parameters (make-hash)))])
               final-hash))
           ;; Not a defined agent, check other cases
           (cond
           ;; Case 3.4: Agent name exists in contracts but not explicitly defined
           [(let ([agent-contracts (lookup-variable/default "agent-contracts" env (make-hash))])
                 (log-debug "Checking agent contracts for '~a': found ~a contracts" name (hash-count agent-contracts))
                 (hash-ref agent-contracts (string->symbol name) #f))
               =>
               (lambda (contract)
                 (log-debug "Found contract-defined agent '~a', using file's context model" name)
                 ;; Create default configuration using file's context
                 (let* ([main-provider-str (lookup-variable/default "llm-provider" env "openai")]
                        [main-provider (if (string? main-provider-str)
                                           (string->symbol main-provider-str)
                                           main-provider-str)]
                        [main-model (lookup-variable/default "llm-model" env 
                                                             (get-default-model-for-provider main-provider))]
                        [base-system-message (lookup-variable/default "system" env "You are a helpful assistant.")]
                        [agent-description (agent-contract-description contract)]
                        [enhanced-system-message (if agent-description
                                                     (string-append base-system-message "\n\n" agent-description)
                                                     base-system-message)]
                        [patch-enabled? (lookup-variable/default "patch" env #f)]
                        [final-system-message (if patch-enabled?
                                                   (string-append enhanced-system-message "\n\n" patch-mode-directive)
                                                   enhanced-system-message)])
                   (hash 'provider main-provider
                         'model main-model 
                         'system final-system-message
                         'parameters (make-hash))))]
              ;; Case 3.5: Agent name is a variable in the environment
              [(lookup-variable name env)
              =>
              (lambda (var-value)
                (cond
                  [(string? var-value)
                   (log-debug
                    "Resolving agent '~a' from environment variable with value: ~s (depth ~a)"
                    name
                    var-value
                    depth)
                   ;; Check if this is a file path or URL - preserve original name for contracts
                   (cond
                     [(is-url-string? var-value)
                      (log-debug
                       "Variable ~a points to URL ~a, preserving original name for contracts"
                       name
                       var-value)
                      (let ([config (resolve-llm-md-source var-value env #t depth input-str)])
                        (if config
                            (apply-agent-contracts config name env (+ depth 1) input-str)
                            #f))]
                     [(is-file-path-string? var-value)
                      (log-debug
                       "Variable ~a points to file ~a, preserving original name for contracts"
                       name
                       var-value)
                      (let ([config (resolve-llm-md-source var-value env #f depth input-str)])
                        (if config
                            (apply-agent-contracts config name env (+ depth 1) input-str)
                            #f))]
                     ;; For other string values, do recursive resolution
                     [else (resolve-agent-name var-value env (+ depth 1) input-str)])]
                  [else
                   (log-debug "Environment variable '~a' is not a string: ~s" name var-value)
                   #f]))]

             ;; Case 4: spec is a URL string
             [(is-url-string? name)
              (log-debug "Attempting to resolve agent from URL: ~a (depth ~a)" name depth)
              (resolve-llm-md-source name env #t depth input-str)]

             ;; Case 5: spec is a file path string
             [(is-file-path-string? name)
              (log-debug "Attempting to resolve agent from file path: ~a (depth ~a)" name depth)
              (resolve-llm-md-source name env #f depth input-str)]

             ;; Case 6: Fallback - treat 'name' as a model ID using default provider
             [else
              (log-warning
               "Agent specification '~s' (depth ~a) not found as defined agent, URN, file, or URL. Treating as model name."
               name
               depth)
              (let* (;; Try to infer provider from agent name
                     [inferred-provider
                      (cond
                        [(string-contains? name "openai") 'openai]
                        [(string-contains? name "anthropic") 'anthropic]
                        [(string-contains? name "claude") 'anthropic]
                        [(string-contains? name "gpt") 'openai]
                        [(string-contains? name "gemini") 'google]
                        [(string-contains? name "google") 'google]
                        [(string-contains? name "mistral") 'mistral]
                        [else
                         ;; Fallback to parent environment's provider
                         (let ([parent-provider-str
                                (lookup-variable/default "llm-provider" env "anthropic")])
                           (if (string? parent-provider-str)
                               (string->symbol parent-provider-str)
                               parent-provider-str))])]
                     [inferred-model (get-default-model-for-provider inferred-provider)]
                     [base-system-msg
                      (lookup-variable/default
                       "system"
                       env
                       (lookup-variable/default "system" env "You are a helpful assistant."))]
                     ;; Check if patch mode is enabled in environment
                     [patch-enabled? (lookup-variable/default "patch" env #f)]
                     [final-system-msg (if patch-enabled?
                                           (string-append base-system-msg "\n\n" patch-mode-directive)
                                           base-system-msg)])
                (let ([fallback-config (hash 'provider
                                             inferred-provider
                                             'model
                                             inferred-model ; Use inferred model instead of agent name
                                             'system
                                             final-system-msg
                                             'parameters
                                             (make-hash))])
                  ;; Apply contracts to fallback agents too
                  (apply-agent-contracts fallback-config name env (+ depth 1) input-str)))])))]))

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
