#lang racket

#|
@title{Agent Chain Interpreter}
@author{Anuna Research}
@date{2023}

This module provides functionality for executing agent chains,
resolving agent specifications, and executing individual agent elements.
|#

(require racket/contract
         racket/control
         "environment.rkt"
         "contracts.rkt"
         "../llms/api.rkt"
         "../llms/utils.rkt"
         "../llms/types.rkt"
         "../parser/ast.rkt"
         "../logging.rkt"
         "evaluation.rkt"
         "utils.rkt"
         "interpreter.rkt"
         "types.rkt"
         "commands.rkt"
         "../parser/parser.rkt"
         "agent-definitions.rkt"
         "constants.rkt"
         net/http-client
         net/url
         racket/exn
         racket/hash
         (prefix-in set: racket/set))

(provide (contract-out
          [execute-agent-chain (-> agent-chain? any/c environment? conversation?)]
          [resolve-agent-specification
           (->* (any/c environment?) (exact-nonnegative-integer? (or/c string? #f)) (or/c hash? #f))]
          [execute-agent-element (-> agent-element? any/c environment? conversation?)]
          [execute-agent-loop (-> agent-loop-chain? any/c environment? (or/c symbol? any/c))]
          [current-get-agent-definition-proc (parameter/c (-> string? environment? (or/c hash? #f)))]
          [current-execute-chain-proc
           (parameter/c (-> agent-chain? any/c environment? conversation?))]))

;; ===== Parameters for Testing =====

;; Parameters allow tests to mock external dependencies
(define current-send-prompt-proc (make-parameter send-prompt))
(define current-get-agent-definition-proc (make-parameter get-agent-definition))
(define current-execute-chain-proc (make-parameter #f))

;; ===== Constants =====

(define MAX-AGENT-RESOLUTION-DEPTH 5)

;; ===== Helper Functions =====

;; @function{content->string}
;; @description{Converts content to string representation}
;; @param[x]{any/c} The content to convert
;; @returns{string?} String representation of the content
(define (content->string x)
  (cond
    [(conversation? x)
     (string-join (for/list ([m (conversation-messages x)])
                    (format "~a: ~a" (hash-ref m 'role) (hash-ref m 'content)))
                  "\n")]
    [(list? x) (string-join (map content->string x) "\n")]
    [else (format "~a" x)]))

;; @function{apply-patch-mode-if-enabled}
;; @description{Applies patch mode directive if enabled in TOML data or environment}
;; @param[base-system-msg]{string?} The base system message
;; @param[toml-data]{hash?} TOML configuration data
;; @param[env]{environment?} The environment to check
;; @returns{string?} The system message with patch directive if enabled
(define (apply-patch-mode-if-enabled base-system-msg toml-data env)
  (let* ([patch-enabled-in-toml? (or (hash-ref toml-data 'patch #f) (hash-ref toml-data "patch" #f))]
         [patch-enabled-in-env? (lookup-variable/default "patch" env #f)])
    (if (or patch-enabled-in-toml? patch-enabled-in-env?)
        (string-append base-system-msg "\n\n" patch-mode-directive)
        base-system-msg)))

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

;; @function{fetch-url-content}
;; @description{Fetches content from a URL and returns it as a string}
;; @param[url-string]{string?} The URL to fetch
;; @returns{(or/c string? #f)} The content of the URL as a string, or #f if fetching fails
(define (fetch-url-content url-string)
  (log-debug "Fetching URL: ~a" url-string)
  (with-handlers ([exn:fail? (lambda (e)
                               (log-error "Failed to fetch URL '~a': ~a" url-string (exn-message e))
                               #f)])
    (let* ([uri (string->url url-string)]
           [port-no (url-port uri)]
           [actual-port (if port-no
                            (url-port uri)
                            (if (equal? (url-scheme uri) "https") 443 80))])
      (call-with-input-file* (lambda () (get-pure-port uri #:port actual-port)) port->string))))

;; @function{is-url-string?}
;; @description{Determines if a string is a URL}
;; @param[s]{any/c} The value to check
;; @returns{boolean?} #t if the string is a URL, #f otherwise
(define (is-url-string? s)
  (and (string? s) (or (string-prefix? s "http://") (string-prefix? s "https://"))))

;; @function{is-file-path-string?}
;; @description{Determines if a string is a file path that exists}
;; @param[s]{any/c} The value to check
;; @returns{boolean?} #t if the string is a file path that exists, #f otherwise
(define (is-file-path-string? s)
  (and (string? s)
       (not (is-url-string? s))
       (not (string-prefix? s "urn:llm:"))
       (let ([resolved (resolve-file-path s)]) (and resolved (file-exists? resolved)))))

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
      [is-url? (fetch-url-content source-string)]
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
                        (define-variable! "input" input-str sub-env))])
              (define-values (conv _populated)
                (evaluate-llm-md ast sub-env #:input-content input-str)) ; keep conversation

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

;; @function{resolve-agent-name}
;; @description{Resolves an agent name (string) to a configuration}
;; @param[name]{string?} The agent name to resolve
;; @param[env]{environment?} The environment in which to resolve the name
;; @param[depth]{exact-nonnegative-integer?} The current resolution depth
;; @param[input-str]{(or/c string? #f)} Optional input string
;; @returns{(or/c hash? #f)} The resolved configuration or #f if resolution fails
(define (resolve-agent-name name env depth [input-str #f])
  (log-debug "resolve-agent-name called with name=~a, depth=~a" name depth)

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
     (let ([agent-def ((current-get-agent-definition-proc) name env)])
       (cond
         [agent-def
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
            final-hash)]

         ;; Case 3.5: Agent name is a variable in the environment
         [(lookup-variable name env)
          =>
          (lambda (var-value)
            (cond
              [(string? var-value)
               (log-debug "Resolving agent '~a' from environment variable with value: ~s (depth ~a)"
                          name
                          var-value
                          depth)
               ;; Increment depth to detect circular references
               (resolve-agent-name var-value env (+ depth 1) input-str)]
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
          (let* ([default-provider-str (lookup-variable/default "llm-provider" env "anthropic")]
                 [default-provider (if (string? default-provider-str)
                                       (string->symbol default-provider-str)
                                       default-provider-str)]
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
            (hash 'provider
                  default-provider
                  'model
                  name ; Treat the name as the model ID
                  'system
                  final-system-msg
                  'parameters
                  (make-hash)))]))]))

;; @function{resolve-agent-specification}
;; @description{Resolves an agent specification to a concrete configuration}
;; @param[spec]{any/c} The agent specification to resolve
;; @param[env]{environment?} The environment in which to resolve the specification
;; @param[depth]{exact-nonnegative-integer? = 0} The current resolution depth
;; @param[input]{(or/c string? #f) = #f} Optional input string for context
;; @returns{(or/c hash? #f)} The resolved configuration or #f if resolution fails
(define (resolve-agent-specification spec env [depth 0] [input #f])
  (log-debug "Resolving agent specification: ~s (depth ~a) type: ~a"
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
          (if var-value
              (begin
                (log-debug "Resolving agent from variable '@~a' which has value: ~s"
                           var-name
                           var-value)
                (if (string? var-value)
                    (resolve-agent-name var-value env (+ depth 1) input)
                    (resolve-agent-specification var-value env (+ depth 1) input)))
              (begin
                (log-error "Variable '@~a' not found for agent specification." var-name)
                #f)))]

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

;; ===== Parameter Handling =====

;; @function{hash-try-ref}
;; @description{Tries to retrieve a value from a hash table using either a symbol or string key}
;; @param[h]{hash?} The hash table
;; @param[key-sym]{symbol?} The symbol key
;; @param[key-str]{string?} The string key
;; @param[default]{any/c} The default value if neither key exists
;; @returns{any/c} The value from the hash or the default
(define (hash-try-ref h key-sym key-str default)
  (hash-ref h key-sym (hash-ref h key-str default)))

;; @function{resolved-params->send-prompt-keywords}
;; @description{Converts a parameters hash to keyword arguments for send-prompt}
;; @param[params-hash]{hash?} The parameters hash
;; @returns{list?} A list of keyword arguments for send-prompt
(define (resolved-params->send-prompt-keywords params-hash)
  (define kws '())

  ;; helper
  (define (add kw key1 key2)
    (define v (hash-try-ref params-hash key1 key2 #f))
    (when v
      (set! kws (append kws (list kw v)))))

  (add '#:temperature 'temperature "temperature")
  (add '#:max-tokens 'max_tokens "max_tokens")
  (add '#:max-tokens 'max-tokens "max-tokens") ; alias

  ;; any unknown parameters are only warned about – unchanged code
  (hash-for-each
   params-hash
   (lambda (k v)
     (define s
       (if (symbol? k)
           (symbol->string k)
           k))
     (unless (member s '("temperature" "max_tokens" "max-tokens"))
       (log-warning "Agent parameter '~a' with value '~a' is not passed to send-prompt" k v))))

  kws)

;; ===== Agent Execution =====
;; @function{extract-variables-for-agent}
;; @description{Extracts required variables from environment for a specific agent}
;; @param[agent-name]{string?} The name of the agent
;; @param[agent-contracts]{hash?} Hash of agent contracts
;; @param[var-contracts]{hash?} Hash of variable contracts
;; @param[env]{environment?} The environment to extract variables from
;; @returns{hash?} A hash of variable name to value mappings
(define (extract-variables-for-agent agent-name agent-contracts var-contracts env)
  (define agent-contract (hash-ref agent-contracts (string->symbol agent-name) #f))
  (if agent-contract
      (let ([required-vars (agent-contract-requires agent-contract)])
        (for/hash ([var-name required-vars])
          (define var-value (lookup-variable/default (symbol->string var-name) env #f))
          (values var-name var-value)))
      (hash)))

;; @function{generate-variable-prompt}
;; @description{Generates a prompt with variable values and instructions}
;; @param[agent-name]{string?} The name of the agent
;; @param[variables]{hash?} Hash of variable name to value mappings
;; @param[agent-contracts]{hash?} Hash of agent contracts
;; @param[initial-input]{string?} The initial input message
;; @returns{string?} The formatted prompt
(define (generate-variable-prompt agent-name variables agent-contracts initial-input)
  (define agent-contract (hash-ref agent-contracts (string->symbol agent-name) #f))
  (define variable-section
    (if (hash-empty? variables)
        ""
        (string-append
         "Variables available to you:\n"
         (string-join
          (for/list ([(var-name var-value) (in-hash variables)])
            (format "- @~a = ~s" var-name var-value))
          "\n")
         "\n\n")))
  
  (define provides-section
    (if (and agent-contract (not (null? (agent-contract-provides agent-contract))))
        (string-append
         "You should set these variables using the assignment operator:\n"
         (string-join
          (for/list ([var-name (agent-contract-provides agent-contract)])
            (format "- Use {{@~a = value}} to set ~a" var-name var-name))
          "\n")
         "\n\n")
        ""))
  
  (string-append variable-section provides-section initial-input))

;; @function{parse-variable-assignments}
;; @description{Parses LLM response to extract variable assignments}
;; @param[response]{string?} The LLM response
;; @returns{hash?} A hash of variable name to value mappings
(define (parse-variable-assignments response)
  (define assignment-pattern #rx"\\{\\{@([a-zA-Z_][a-zA-Z0-9_-]*) = ([^}]+)\\}\\}")
  (define matches (regexp-match* assignment-pattern response #:match-select values))
  (for/hash ([match matches])
    (define var-name (string->symbol (second match)))
    (define var-value-str (string-trim (third match)))
    ;; Try to parse the value appropriately
    (define var-value
      (cond
        [(string-prefix? var-value-str "\"") 
         ;; String value, remove quotes
         (substring var-value-str 1 (sub1 (string-length var-value-str)))]
        [(string->number var-value-str) 
         ;; Number value
         (string->number var-value-str)]
        [(or (string=? var-value-str "true") (string=? var-value-str "#t"))
         ;; Boolean true
         #t]
        [(or (string=? var-value-str "false") (string=? var-value-str "#f"))
         ;; Boolean false
         #f]
        [else
         ;; Default to string
         var-value-str]))
    (values var-name var-value)))

;; @function{update-environment-with-variables}
;; @description{Updates environment with variable assignments}
;; @param[assignments]{hash?} Hash of variable name to value mappings
;; @param[env]{environment?} The environment to update
;; @returns{void?}
(define (update-environment-with-variables assignments env)
  (for ([(var-name var-value) (in-hash assignments)])
    (set-variable! (symbol->string var-name) var-value env)))


;; @function{execute-agent-loop}
;; @description{Executes an agent loop (`!>>`) operation.}
;; @param[loop-ast]{agent-loop-chain?} The AST node for the loop.
;; @param[initial-input]{any/c} The input to the first iteration's HEAD.
;; @param[parent-env]{environment?} The environment in which the loop is executed.
;; @returns{conversation?} The final conversation from the loop execution.
(define (execute-agent-loop loop-ast initial-input parent-env)
  (log-info "Executing agent loop (!>>)")

  ;; Create a unique prompt tag for this loop instance. This defines the boundary
  ;; for non-local exits like 'break, 'return, or budget exhaustion.
  (define loop-prompt-tag (make-continuation-prompt-tag 'agent-loop))

  ;; Store the initial conversation to track the full history, and a box for the final state
  (define initial-input-str (content->string initial-input))
  (define initial-conversation 
    (make-conversation (list (hash 'role "user" 'content initial-input-str)) ""))

  (define final-conversation-state (box initial-conversation))

  ;; `call-with-continuation-prompt` establishes the control boundary.
  ;; Any `abort-current-continuation` call targeting `loop-prompt-tag`
  ;; will immediately jump here and return the aborted value.
  (define loop-result
    (call-with-continuation-prompt
     (lambda ()
       (log-debug "Agent loop prompt set.")

       ;; 1. Initialization with contracts
       (define loop-env-L (make-environment parent-env))

       ;; 1.1 Extract and parse contracts from TOML data in the parent environment
       (define toml-data (lookup-variable/default "context_toml" parent-env (hash)))
       (define var-contracts (parse-variable-contracts toml-data))
       (define agent-contracts (parse-agent-contracts toml-data))
       (define protocols
         (cond
           ;; Try different possible locations for protocols
           [(hash-ref toml-data 'contracts.protocols #f)]
           [(hash-ref toml-data "contracts.protocols" #f)]
           [(and (hash-ref toml-data 'contracts #f)
                 (hash-ref (hash-ref toml-data 'contracts) 'protocols #f))]
           [(and (hash-ref toml-data "contracts" #f)
                 (hash-ref (hash-ref toml-data "contracts") "protocols" #f))]
           [else (hash)]))

       ;; 1.2 Store contracts in loop environment for later access
       (define-variable! "var-contracts" var-contracts loop-env-L)
       (define-variable! "agent-contracts" agent-contracts loop-env-L)
       (define-variable! "protocols" protocols loop-env-L)

       ;; 1.3 Initialize shared variables according to contracts
       (initialize-variables-from-contracts var-contracts loop-env-L)

       ;; 1.4 Set up auto-variables for tracking
       (define-variable! "iteration_count" 0 loop-env-L)
       (define-variable! "total_tokens" 0 loop-env-L)
       (define loop-budget
         ;; Try to get from protocols
         (or (hash-ref protocols 'max-iterations (hash-ref protocols "max-iterations" #f))
             ;; Fall back to loop constraints
             (let ([constraints (agent-loop-chain-constraints loop-ast)])
               (cond
                 [(hash? constraints) (hash-ref constraints 'loop-budget 100)]
                 [(not constraints) 100] ; Handle #f constraints
                 [else 100])))) ; Default fallback

       (log-debug "Loop budget set to: ~a" loop-budget)

       ;; Recursive helper function to handle each iteration.
       (let run-iteration ([k 0]
                           [current-input initial-input-str])
         (log-info "Loop iteration ~a/~a" (+ k 1) loop-budget)

         ;; Check budget before starting the iteration.
         (when (>= k loop-budget)
           (log-warning "Loop budget exhausted. Terminating.")
           (abort-current-continuation loop-prompt-tag 'budget-exhausted))

         ;; 2. Create the ephemeral iteration environment `Ik`.
         (define iter-env-Ik (make-environment loop-env-L))
         ;; Initialize the command queue for `eval!`.
         (define-variable! "__eval_queue" '() iter-env-Ik)

         ;; Ensure contract-related functions are available with defaults
         (define (safe-enhance-system-prompts-with-contracts contracts env)
           (with-handlers ([exn:fail? (lambda (e)
                                        (log-debug "Contract enhancement failed: ~a"
                                                   (exn-message e)))])
             (enhance-system-prompts-with-contracts contracts env)))

         (define (safe-initialize-loop-scoped-variables contracts env)
           (with-handlers ([exn:fail? (lambda (e)
                                        (log-debug "Loop variable initialization failed: ~a"
                                                   (exn-message e)))])
             (initialize-loop-scoped-variables contracts env)))

         (define (safe-check-protocol-condition protocols condition env)
           (with-handlers ([exn:fail? (lambda (e)
                                        (log-debug "Protocol condition check failed: ~a"
                                                   (exn-message e))
                                        #f)])
             (check-protocol-condition protocols condition env)))

         (define (safe-update-total-tokens! env)
           (with-handlers ([exn:fail? (lambda (e)
                                        (log-debug "Token update failed: ~a" (exn-message e)))])
             (update-total-tokens! env)))

         ;; Initialize loop-scoped variables for this iteration
         (safe-initialize-loop-scoped-variables var-contracts iter-env-Ik)

         ;; Enhance system prompts with contract information
         (safe-enhance-system-prompts-with-contracts agent-contracts iter-env-Ik)

         (log-debug "Created iteration environment Ik for k=~a" k)

          ;; i. Execute HEAD in `Ik` with contract-based variable passing.
          (define head-element (agent-loop-chain-head loop-ast))
          (define head-agent (agent-element-agent head-element))
          (define head-agent-name
            (cond
              [(agent? head-agent) (agent-id-name (agent-identifier head-agent))]
              [(node-reference? head-agent) (agent-id-name (node-reference-identifier head-agent))]
              [else "unknown"]))
          
          (log-debug "Loop iteration ~a - executing HEAD agent: ~a" k head-agent-name)
          
          ;; Extract variables required by HEAD agent
          (define head-variables (extract-variables-for-agent head-agent-name agent-contracts var-contracts iter-env-Ik))
          
          ;; Generate prompt with variables
          (define head-prompt (generate-variable-prompt head-agent-name head-variables agent-contracts current-input))
         
          ;; Execute HEAD agent with variable-based input
          (define head-input-conv (make-conversation (list (hash 'role "user" 'content head-prompt)) ""))
          (define head-result-conv (execute-agent-element head-element head-input-conv iter-env-Ik))
          
          ;; Extract variable assignments from HEAD response
          (define head-response (hash-ref (last (conversation-messages head-result-conv)) 'content))
          (define head-assignments (parse-variable-assignments head-response))
          
          ;; Update environment with new variables
          (update-environment-with-variables head-assignments iter-env-Ik)
          
          (log-debug "HEAD executed. Variable assignments: ~a" head-assignments)

         ;; ii. Check for loop termination signals from HEAD's output.
          (when (regexp-match? #rx"\\{\\{@(break|return|eof)\\}\\}" head-response)
            (log-info "Loop terminating with signal from HEAD")
            (abort-current-continuation loop-prompt-tag 'terminated))

          ;; iii. Execute TAIL agents in `Ik`, using contract-based variable passing.
          (define tail-elements (agent-loop-chain-body loop-ast))
          (define tail-responses '())
          
          ;; Execute each tail agent
          (for ([tail-element tail-elements])
            (define tail-agent (agent-element-agent tail-element))
            (define tail-agent-name
              (cond
                [(agent? tail-agent) (agent-id-name (agent-identifier tail-agent))]
                [(node-reference? tail-agent) (agent-id-name (node-reference-identifier tail-agent))]
                [else "unknown"]))
            
            (log-debug "Loop iteration ~a - executing TAIL agent: ~a" k tail-agent-name)
            
            ;; Extract variables required by TAIL agent
            (define tail-variables (extract-variables-for-agent tail-agent-name agent-contracts var-contracts iter-env-Ik))
            
            ;; Generate prompt with variables
            (define tail-prompt (generate-variable-prompt tail-agent-name tail-variables agent-contracts current-input))
           
            ;; Execute TAIL agent with variable-based input
            (define tail-input-conv (make-conversation (list (hash 'role "user" 'content tail-prompt)) ""))
            (define tail-result-conv (execute-agent-element tail-element tail-input-conv iter-env-Ik))
            
            ;; Extract variable assignments from TAIL response
            (define tail-response (hash-ref (last (conversation-messages tail-result-conv)) 'content))
            (define tail-assignments (parse-variable-assignments tail-response))
            
            ;; Update environment with new variables
            (update-environment-with-variables tail-assignments iter-env-Ik)
            
            (set! tail-responses (cons tail-response tail-responses))
            
            (log-debug "TAIL agent ~a executed. Variable assignments: ~a" tail-agent-name tail-assignments))
          
          ;; Update the final conversation state with all responses
          (define current-messages (conversation-messages (unbox final-conversation-state)))
          (define new-messages
            (append (list (hash 'role (format "@~a" head-agent-name) 'content head-response))
                    (for/list ([resp (reverse tail-responses)]
                               [tail-element tail-elements])
                      (define tail-agent (agent-element-agent tail-element))
                      (define tail-agent-name
                        (cond
                          [(agent? tail-agent) (agent-id-name (agent-identifier tail-agent))]
                          [(node-reference? tail-agent) (agent-id-name (node-reference-identifier tail-agent))]
                          [else "unknown"]))
                      (hash 'role (format "@~a" tail-agent-name) 'content resp))))
          (define updated-conv
            (make-conversation
             (append current-messages new-messages)
             ""))
          (set-box! final-conversation-state updated-conv)
          
         ;; Update auto-managed variables after iteration
         (set-variable! "iteration_count" (+ k 1) loop-env-L)
         (safe-update-total-tokens! loop-env-L)

         ;; Check if we've reached the budget after this iteration
         (when (>= (add1 k) loop-budget)
           (log-info "Loop completed after ~a iterations (budget: ~a)" (+ k 1) loop-budget)
           (abort-current-continuation loop-prompt-tag 'completed))

         ;; Check success/stop conditions from protocols
         (when (safe-check-protocol-condition protocols 'success-condition iter-env-Ik)
           (log-info "Success condition met. Terminating loop.")
           (abort-current-continuation loop-prompt-tag 'success))

         (when (safe-check-protocol-condition protocols 'stop-condition iter-env-Ik)
           (log-info "Stop condition met. Terminating loop.")
           (abort-current-continuation loop-prompt-tag 'stop))

         ;; The current input remains the same for the next iteration
         ;; (variables are passed through the environment)
         (run-iteration (+ k 1) current-input)))
         
     loop-prompt-tag
     (lambda (aborted-value) aborted-value))) ; Handler function for aborted values

    ;; Return the final conversation state from the box.
  (let ([final-conv (unbox final-conversation-state)])
    (log-debug "Agent loop completed. Final conversation has ~a messages."
               (length (conversation-messages final-conv)))
    final-conv))

;; @function{execute-agent-element}
;; @description{Executes a single agent element with the provided input}
;; @param[element-ast]{agent-element?} The agent element AST to execute
;; @param[input]{any/c} The input to provide to the agent
;; @param[env]{environment?} The environment in which to execute the agent
;; @returns{conversation?} The output from the agent
(define (execute-agent-element element-ast input env)
  (log-debug "execute-agent-element called with element: ~s" element-ast)
  (with-handlers ([exn:fail?
                   (lambda (e)
                     (log-error "Error executing agent element: ~a" (exn->string e))
                     ;; Return a conversation object with error message
                     (if (conversation? input)
                         (make-conversation
                          (append
                           (conversation-messages input)
                           (list (hash 'role "error" 'content (format "Error: ~a" (exn-message e)))))
                          (conversation-system-message input))
                         (make-conversation
                          (list (hash 'role "user" 'content (content->string input))
                                (hash 'role "error" 'content (format "Error: ~a" (exn-message e))))
                          "")))])
    (define agent-ast (agent-element-agent element-ast))
    (log-debug "Agent AST type: ~a"
               (cond
                 [(agent? agent-ast) 'agent]
                 [(node-reference? agent-ast) 'node-reference]
                 [(string? agent-ast) 'string]
                 [else (format "unknown: ~s" agent-ast)]))

    (when (agent? agent-ast)
      (define id (agent-identifier agent-ast))
      (log-debug "Agent identifier: ~s" id)
      (log-debug "Agent id type: ~a" (if (agent-id? id) 'agent-id 'other))
      (when (agent-id? id)
        (log-debug "Agent id name: ~s" (agent-id-name id))))

    (if (and (agent? agent-ast) (string=? "user" (agent-id-name (agent-identifier agent-ast))))
        (begin
          (log-debug "Handling 'user' agent: passing input through.")
          ;; If input is already a conversation, just return it.
          ;; Otherwise, create a new one.
          (if (conversation? input)
              input
              (make-conversation (list (hash 'role "user" 'content (content->string input))) "")))
        ;; ELSE, PROCEED WITH THE EXISTING LOGIC
        (begin

          ;; Set the current agent in the environment for contract enforcement
          (when (agent? agent-ast)
            (define agent-name (agent-id-name (agent-identifier agent-ast)))
            (define-variable! "__current_agent" agent-name env))

          ;; Special handling for the `eval!` agent
          (cond
            [(and (agent? agent-ast) (string=? (agent-id-name (agent-identifier agent-ast)) "eval!"))
             (log-info "Executing built-in 'eval!' agent.")
             (let* ([queue (lookup-variable/default "__eval_queue" env '())]
                    [commands-to-run (reverse queue)]) ; Execute in FIFO order
               (log-debug "'eval!' found ~a commands in queue." (length commands-to-run))

               ;; Clear the queue in the environment
               (set-variable! "__eval_queue" '() env)

               ;; Create a response with the results of the commands
               (if (null? commands-to-run)
                   (make-conversation
                    (list (hash 'role "assistant" 'content "No commands to execute."))
                    "")
                   ;; Execute each command with the force flag set
                   (let ([results (for/list ([cmd commands-to-run])
                                    (interpret-command cmd #t env))])
                     (make-conversation
                      (list (hash 'role
                                  "assistant"
                                  'content
                                  (format "Executed ~a commands: ~s" (length results) results)))
                      ""))))]

            [else
             ;; Standard agent handling
             (define agent-config
               (resolve-agent-specification agent-ast env 0 (content->string input)))

             (if (not agent-config)
                 (begin
                   (log-warning "Could not resolve agent specification, skipping: ~s" agent-ast)
                   ;; Return a conversation object instead of input directly
                   (if (conversation? input)
                       input
                       (make-conversation (list (hash 'role "user" 'content (content->string input)))
                                          "")))

                 (if (hash-ref agent-config 'agent-loop-chain #f)
                     ;; This is an agent loop chain
                     (let ([loop-chain (hash-ref agent-config 'agent-loop-chain)])
                       (log-debug "Executing agent loop from element")
                       (execute-agent-loop loop-chain input env))

                     (if (hash-ref agent-config 'nested-chain #f)
                         (let ([nested-chain (hash-ref agent-config 'nested-chain)])
                           (log-debug "Executing nested agent chain")
                           (execute-agent-chain nested-chain input env))

                         (if (hash-ref agent-config 'nested-chain-file #f)
                             ;; This is a nested LLM-MD file with executable agent chains
                             (let* ([nested-ast (hash-ref agent-config 'nested-chain-file)]
                                    [source-path (hash-ref agent-config 'source)]
                                    [agent-input (hash-ref agent-config 'input #f)]
                                    ;; Create environment for nested file, inheriting from current
                                    [nested-env (make-environment env)])

                               ;; Pass down the original agent name so it can be used as the role
                               (let ([invoking-agent-name
                                      (let
                                          ([raw-name
                                            (cond
                                              [(agent? agent-ast) (agent-id-name (agent-identifier agent-ast))]
                                              [(node-reference? agent-ast) (agent-id-name (node-reference-identifier agent-ast))]
                                               [(string? agent-ast) agent-ast]
                                               [else #f])])
                                        (and raw-name
                                             (let ([clean-name
                                                    (if (string-prefix? raw-name "@")
                                                        (substring raw-name 1) raw-name)])
                                                        (format "@~a" clean-name))))])
                                 (when invoking-agent-name
                                   (log-debug "Setting __invoking_agent_name to ~s in nested environment"
                                              invoking-agent-name)
                                   (define-variable! "__invoking_agent_name" invoking-agent-name nested-env)))

                               (log-debug "Executing nested LLM-MD file: ~a" source-path)
                               
                               ;; Set up input variable if provided
                               (when agent-input
                                 (define-variable! "input" agent-input nested-env))

                               ;; Also make current input available to nested file
                               (define-variable! "current_input" (content->string input) nested-env)

                               ;; Evaluate the nested file to populate its environment
                               (define-values (initial-conv populated-env)
                                 (evaluate-llm-md nested-ast
                                                  nested-env
                                                  #:input-content (content->string input)))

                               ;; Execute each agent message in the nested file
                               (define agent-messages
                                 (filter agent-message? (llm-md-file-messages nested-ast)))
                               (log-debug "Found ~a agent messages in nested file ~a"
                                          (length agent-messages)
                                          source-path)
                               (for ([msg agent-messages]
                                     [i (in-naturals)])
                                 (log-debug "Agent message ~a: ~s" i msg)
                                 (log-debug "  - Agent chain: ~s" (agent-message-agent-chain msg))
                                 (log-debug "  - Chain type: ~a"
                                            (let ([chain (agent-message-agent-chain msg)])
                                              (cond
                                                [(agent-loop-chain? chain) 'agent-loop-chain]
                                                [(agent-chain? chain) 'agent-chain]
                                                [else 'unknown]))))

                               (if (null? agent-messages)
                                   ;; No agent messages to execute - return current input as conversation
                                   (if (conversation? input)
                                       input
                                       (make-conversation
                                        (list (hash 'role "user" 'content (content->string input)))
                                        ""))

                                   ;; Execute agent messages sequentially
                                   (let loop ([messages agent-messages]
                                              [current-conv (if (conversation? input)
                                                                input
                                                                (make-conversation
                                                                 (list (hash 'role
                                                                             "user"
                                                                             'content
                                                                             (content->string input)))
                                                                 ""))])
                                     (if (null? messages)
                                         current-conv
                                         (let* ([msg (car messages)]
                                                [msg-chain (agent-message-agent-chain msg)]
                                                [msg-content (agent-message-content msg)]
                                                ;; Interpret the message content in the populated environment
                                                [interpreted-content (interpret-content-list->string
                                                                      msg-content
                                                                      populated-env)]
                                                ;; Create input for this message
                                                [msg-input
                                                 (if (string=? interpreted-content "")
                                                     current-conv
                                                     (make-conversation
                                                      (append (conversation-messages current-conv)
                                                              (list (hash 'role
                                                                          "user"
                                                                          'content
                                                                          interpreted-content)))
                                                      (conversation-system-message current-conv)))]
                                                ;; Execute the agent chain
                                                [result-conv (execute-agent-chain msg-chain
                                                                                  msg-input
                                                                                  populated-env)])
                                           (loop (cdr messages) result-conv))))))

                             (let* ([agent-provider (hash-ref agent-config 'provider)]
                                    [agent-model (hash-ref agent-config 'model)]
                                    ;; Parse model if it's a URN string
                                    [parsed-model (if (and (string? agent-model)
                                                           (string-prefix? agent-model "urn:llm:"))
                                                      (llm-urn-model (parse-llm-urn agent-model))
                                                      agent-model)]

                                    ;; Check if we need to enhance the system prompt with contract information
                                    [agent-contracts
                                     (lookup-variable/default "agent-contracts" env (hash))]
                                    [agent-name
                                     (if (agent? agent-ast)
                                         (string->symbol (agent-id-name (agent-identifier agent-ast)))
                                         (if (node-reference? agent-ast)
                                             (string->symbol (agent-id-name (node-reference-identifier
                                                                             agent-ast)))
                                             'unknown))]
                                    [agent-contract (hash-ref agent-contracts agent-name #f)]
                                    [contract-prefix (if agent-contract
                                                         (with-handlers ([exn:fail? (lambda (e) "")])
                                                           (generate-contract-prompt agent-contract))
                                                         "")]

                                    [agent-system-prompt (hash-ref agent-config 'system)]
                                    [enhanced-system-prompt
                                     (if (string? contract-prefix)
                                         (string-append contract-prefix "\n\n" agent-system-prompt)
                                         agent-system-prompt)]
                                    [agent-parameters (hash-ref agent-config 'parameters (make-hash))]
                                    ;; ------------------------------------------------------------
                                    ;; Conversation bookkeeping
                                    ;; ------------------------------------------------------------
                                    ;;  base-conversation    : history with original roles (@joker …)
                                    ;;  display-conversation : history + updated system prompt
                                    ;;  provider-conversation: roles mapped to \"assistant\" for the API
                                    [base-conversation
                                     (cond
                                       [(hash-has-key? agent-config 'conversation)
                                        (hash-ref agent-config 'conversation)]
                                       [(conversation? input) input]
                                       [else
                                        (make-conversation
                                         (list (hash 'role "user" 'content (content->string input)))
                                         "")])]
                                    [display-conversation
                                     (make-conversation
                                      (conversation-messages base-conversation)
                                      enhanced-system-prompt)]
                                    
                                    [agent-display-name
                                     (or (lookup-variable/default "__invoking_agent_name" env #f)
                                        (let* ([raw-name
                                                (cond
                                                  [(agent? agent-ast) (agent-id-name (agent-identifier agent-ast))]
                                                  [(node-reference? agent-ast) (agent-id-name (node-reference-identifier agent-ast))]
                                                  [(string? agent-ast) agent-ast]
                                                  [else #f])]
                                               [clean-name (and raw-name
                                                                (if (string-prefix? raw-name "@")
                                                                    (substring raw-name 1)
                                                                    raw-name))])
                                          (cond
                                            [(or (not clean-name)
                                                 (string=? clean-name "")
                                                 (string=? clean-name "assistant")
                                                 (and (string? clean-name) (string-prefix? clean-name "urn:")))
                                             "assistant"]
                                            [else (format "@~a" clean-name)])))]

                                    [provider-conversation
                                     (let* ([llm-messages
                                             (map
                                              (lambda (msg)
                                                (define role (hash-ref msg 'role))
                                                (define new-role
                                                  (if (equal? role "user")
                                                      "user"
                                                      "assistant"))
                                                (if (equal? role new-role)
                                                    msg
                                                    ;; Create a new hash to avoid mutating the original
                                                    (hash 'role new-role 'content (hash-ref msg 'content))))
                                              (conversation-messages display-conversation))])
                                       (make-conversation llm-messages enhanced-system-prompt))]

                                    [param-keywords (resolved-params->send-prompt-keywords
                                                     agent-parameters)])

                               (log-debug "Final agent display name: ~s" agent-display-name)

                               (log-info
                                "Sending prompt to agent: ~a (~a/~a) with effective params: ~s"
                                (cond
                                  [(agent? agent-ast) (agent-id-name (agent-identifier agent-ast))]
                                  [(node-reference? agent-ast)
                                   (format "@~a"
                                           (agent-id-name (node-reference-identifier agent-ast)))]
                                  [else (format "~s" agent-ast)])
                                agent-provider
                                parsed-model
                                agent-parameters)

                               ;; Convert agent parameters to hash for easier manipulation
                               (define agent-params-hash
                                 (with-handlers ([exn:fail?
                                                  (lambda (e)
                                                    (error 'execute-agent-element
                                                           "malformed param-keywords list: ~a"
                                                           param-keywords))])
                                   (apply hash param-keywords)))

                               ;; Default parameters (agent params take precedence if specified)
                               (define default-params-hash (hash '#:model parsed-model))

                               ;; Merge using hash-union with agent params taking precedence
                               (define final-params-hash
                                 (hash-union default-params-hash
                                             agent-params-hash
                                             #:combine (lambda (default-val agent-val) agent-val)))

                               ;; Convert back to parallel lists for keyword-apply
                               (define final-params-pairs (hash->list final-params-hash))
                               (define final-kw-list (map car final-params-pairs))
                               (define final-val-list (map cdr final-params-pairs))

                               ;; Sort keywords as required by keyword-apply
                               (define sorted-kw-indices
                                 (sort (range (length final-kw-list))
                                       (lambda (i j)
                                         (keyword<? (list-ref final-kw-list i)
                                                    (list-ref final-kw-list j)))))
                               (define sorted-kw-list
                                 (map (lambda (i) (list-ref final-kw-list i)) sorted-kw-indices))
                               (define sorted-val-list
                                 (map (lambda (i) (list-ref final-val-list i)) sorted-kw-indices))

                               (log-debug "execute-agent-element kw-list: ~a\n  val-list: ~a"
                                          sorted-kw-list
                                          sorted-val-list)

                               (log-debug "About to call keyword-apply...")

                               ;; Finally call the provider
                               (let ([result (keyword-apply (current-send-prompt-proc)
                                                            sorted-kw-list
                                                            sorted-val-list
                                                            (list agent-provider
                                                                  provider-conversation))])
                                 ;; Update token usage if we have auto tracking
                                 (let ([total-tokens (lookup-variable/default "total_tokens" env #f)])
                                   (when total-tokens
                                     (set-variable! "total_tokens" (+ total-tokens 100) env)))

                                 ;; Return an updated conversation with the new response
                                 ;; For the LLM call, we sent "assistant" role, but for the
                                 ;; conversation result, we use the specific agent name
                                 (make-conversation
                                  (append (conversation-messages display-conversation)
                                          (list (hash 'role agent-display-name 'content result)))
                                  enhanced-system-prompt)))))))])))))

;; @function{combine-responses}
;; @description{Combines multiple responses into a single string}
;; @param[list-of-responses]{(listof any/c)} List of responses to combine
;; @returns{string?} Combined responses
(define (combine-responses list-of-responses)
  (string-join (for/list ([response (in-list list-of-responses)])
                 (if (conversation? response)
                     (content->string (hash-ref (last (conversation-messages response)) 'content))
                     (content->string response)))
               "\n\n---\n\n"))

;; @function{execute-agent-chain}
;; @description{Executes an agent chain with the provided input}
;; @param[chain-ast]{agent-chain?} The agent chain AST to execute
;; @param[initial-input]{any/c} The initial input to provide to the chain
;; @param[env]{environment?} The environment in which to execute the chain
;; @returns{conversation?} The final conversation after the chain has run
(define (execute-agent-chain chain-ast initial-input env)

  (log-debug "Executing agent chain: ~s" chain-ast)
  (log-debug "Chain type: ~a"
             (cond
               [(agent-loop-chain? chain-ast) 'agent-loop-chain]
               [(agent-chain? chain-ast) 'agent-chain]
               [else 'unknown]))

  (with-handlers
    ([exn:fail:user? (lambda (e)
                       (log-error "User error in agent element execution: ~a" (exn-message e))
                       (make-conversation
                        (list (hash 'role "error" 'content (format "Error: ~a" (exn-message e))))
                        ""))]
     [exn:fail:network?
      (lambda (e)
        (log-error "Network error in agent element execution: ~a" (exn-message e))
        (make-conversation
         (list (hash 'role "error" 'content (format "Network Error: ~a" (exn-message e))))
         ""))]
     [exn:fail? (lambda (e)
                  (log-error "Error executing agent element: ~a" (exn->string e))
                  (make-conversation
                   (list (hash 'role "error" 'content (format "Error: ~a" (exn-message e))))
                   ""))])

    (define elements-wrapper (agent-chain-elements chain-ast))
    ;; Flatten in case parser returned nested lists (multiple agents in TEXT)
    (define elements (flatten elements-wrapper))

    (log-debug "Chain elements (before flattening): ~s" elements-wrapper)
    (log-debug "Chain elements (after flattening): ~s" elements)

    ;; Log agent element details for debugging
    (for ([elem elements]
          [i (in-naturals)])
      (when (agent-element? elem)
        (define agent-ast (agent-element-agent elem))
        (log-debug "Element ~a agent type: ~a"
                   i
                   (cond
                     [(agent? agent-ast) 'agent]
                     [(node-reference? agent-ast) 'node-reference]
                     [else 'other]))
        (when (agent? agent-ast)
          (log-debug "  Agent name: ~a" (agent-id-name (agent-identifier agent-ast))))
        (when (node-reference? agent-ast)
          (log-debug "  Node ref name: ~a" (agent-id-name (node-reference-identifier agent-ast))))))

    ;; Special case: If this is a loop chain, dispatch to the loop executor
    (if (agent-loop-chain? chain-ast)
        (begin
          (log-debug "Detected agent loop chain, dispatching to loop executor")
          (log-debug "Loop head: ~s" (agent-loop-chain-head chain-ast))
          (log-debug "Loop body: ~s" (agent-loop-chain-body chain-ast))
          (log-debug "Loop constraints: ~s" (agent-loop-chain-constraints chain-ast))

          (execute-agent-loop chain-ast initial-input env))
        (begin
          (unless (andmap agent-element? elements)
            (log-error "Agent chain AST has non-agent-element items after flattening: ~s" elements)
            (error 'execute-agent-chain "Invalid agent chain structure after flattening."))

          ;; Check if we have a single "user" agent - if so, implicitly add "assistant"
          (let ([effective-elements
                 (if (and (= (length elements) 1)
                          (agent-element? (car elements))
                          (agent? (agent-element-agent (car elements)))
                          (string=?
                           (agent-id-name (agent-identifier (agent-element-agent (car elements))))
                           "user"))
                     ;; Add an implicit assistant agent to respond to the user
                     (begin
                       (log-debug "Single 'user' agent detected, adding implicit 'assistant' agent")
                       (list (car elements) ; Keep the user element
                             (agent-element (agent (agent-id "assistant")) #f #f))) ; Add assistant
                     elements)])

            (if (null? effective-elements)
                (if (conversation? initial-input)
                    initial-input
                    (make-conversation (list (hash 'role "user" 'content initial-input)) ""))

                (let* ([first-element (car effective-elements)]
                       [rest-elements (cdr effective-elements)]
                       [first-result-conv (execute-agent-element first-element initial-input env)])

                  (if (null? rest-elements)
                      first-result-conv

                      (let process-rest ([current-conv first-result-conv]
                                         [remaining-elements rest-elements]
                                         [fan-out-mode? #f]
                                         [fan-out-results '()]
                                         [fan-out-input-conv
                                          #f]) ; Track original conversation for fan-out

                        (if (null? remaining-elements)
                            (if fan-out-mode?
                                (let* ([combined-text (combine-responses
                                                       (append fan-out-results (list current-conv)))]
                                       [fan-in-conv
                                        (make-conversation
                                         (append (conversation-messages (or fan-out-input-conv
                                                                            current-conv))
                                                 (list (hash 'role "user" 'content combined-text)))
                                         (conversation-system-message current-conv))])
                                  fan-in-conv)
                                current-conv)

                            (let* ([current-element (car remaining-elements)]
                                   [next-elements (cdr remaining-elements)]
                                   [operation-struct (agent-element-operation current-element)]
                                   [operation (if operation-struct
                                                  (operation-type operation-struct)
                                                  'sequential)])

                              (log-debug "Processing element ~s with operation: ~a, fan-out-mode: ~a"
                                         (agent-element-agent current-element)
                                         operation
                                         fan-out-mode?)

                              (case operation
                                [(sequential)
                                 (let ([next-conv
                                        (execute-agent-element current-element current-conv env)])
                                   (if fan-out-mode?
                                       (process-rest next-conv
                                                     next-elements
                                                     #t
                                                     (append fan-out-results (list next-conv))
                                                     fan-out-input-conv)
                                       (process-rest next-conv next-elements #f '() #f)))]

                                [(fan-out)
                                 (let* ([input-for-fan-out
                                         (if fan-out-mode? fan-out-input-conv current-conv)]
                                        [next-conv (execute-agent-element current-element
                                                                          input-for-fan-out
                                                                          env)])
                                   (process-rest next-conv
                                                 next-elements
                                                 #t
                                                 (if fan-out-mode?
                                                     (append fan-out-results (list next-conv))
                                                     (list next-conv))
                                                 (or fan-out-input-conv current-conv)))]

                                [(fan-in)
                                 (if fan-out-mode?
                                     (let* ([all-results (append fan-out-results (list current-conv))]
                                            [merged-input (combine-responses all-results)]
                                            [merged-conv
                                             (if fan-out-input-conv
                                                 (make-conversation
                                                  (append
                                                   (conversation-messages fan-out-input-conv)
                                                   (list (hash 'role "user" 'content merged-input)))
                                                  (conversation-system-message fan-out-input-conv))
                                                 (make-conversation
                                                  (list (hash 'role "user" 'content merged-input))
                                                  ""))]
                                            [next-conv
                                             (execute-agent-element current-element merged-conv env)])
                                       (process-rest next-conv next-elements #f '() #f))
                                     (begin
                                       (log-warning
                                        "Fan-in operation with no prior fan-out. Using current input.")
                                       (let ([next-conv (execute-agent-element current-element
                                                                               current-conv
                                                                               env)])
                                         (process-rest next-conv next-elements #f '() #f))))]

                                [else
                                 (log-error "Unknown operation: ~a" operation)
                                 (process-rest current-conv
                                               next-elements
                                               fan-out-mode?
                                               fan-out-results
                                               fan-out-input-conv)]))))))))))))

;; Initialize the parameter after the function is defined
(current-execute-chain-proc execute-agent-chain)

;; ===== Tests =====
(module+ test
  (require rackunit
           racket/set
           racket/string
           "environment.rkt"
           "../parser/ast.rkt")

  ;; Helper functions for testing
  (define (make-test-environment [variables (hash)])
    (define env (make-environment #f))
    (for ([(k v) (in-hash variables)])
      (define-variable! k v env))
    env)

  (define (mock-send-prompt provider
                            conv
                            #:model [model #f]
                            #:temperature [temperature #f]
                            #:max-tokens [max-tokens #f]
                            . rest)
    (format "Response from ~a using model ~a" provider model))

  (define (mock-get-agent-definition name env)
    (cond
      [(string=? name "defined-agent")
       (hash 'provider
             'openai
             'model
             "gpt-4"
             'system
             "Test system message"
             'parameters
             (hash 'temperature 0.7))]
      [(string=? name "joker")
       (hash 'provider
             'anthropic
             'model
             "claude-3-opus"
             'system
             "I'm a joker agent"
             'parameters
             (hash 'temperature 0.9))]
      [(string=? name "sad-ai")
       (hash 'provider
             'openai
             'model
             "gpt-4"
             'system
             "I'm a sad AI agent"
             'parameters
             (hash 'temperature 0.5))]
      [else #f]))

  ;; Basic agent resolution tests
  (test-case "resolve-agent-specification for basic agent"
    (define env (make-environment #f))
    (define agent-spec (agent (agent-id "test-agent")))
    (define result (resolve-agent-specification agent-spec env))
    (check-true (hash? result))
    (check-equal? (hash-ref result 'model) "test-agent"))

  ;; Regression test for multi-message conversation agent selection bug
  (test-case "multi-message conversation should use last user message agent chain"
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-definition])
      (define env (make-environment #f))

      ;; Create first agent element for @joker
      (define joker-element (agent-element (agent (agent-id "joker")) #f #f))
      (define joker-result (execute-agent-element joker-element "How are you?" env))
      (check-pred conversation? joker-result)
      (define joker-last-msg (last (conversation-messages joker-result)))
      (check-equal? (hash-ref joker-last-msg 'content)
                    "Response from anthropic using model claude-3-opus")

      ;; Create second agent element for @sad-ai - this should NOT use joker's config
      (define sad-ai-element (agent-element (agent (agent-id "sad-ai")) #f #f))
      (define sad-ai-result (execute-agent-element sad-ai-element "How about you?" env))

      ;; The bug would be if this returns joker's response instead of sad-ai's
      (check-pred conversation? sad-ai-result)
      (define sad-ai-last-msg (last (conversation-messages sad-ai-result)))
      (check-equal? (hash-ref sad-ai-last-msg 'content) "Response from openai using model gpt-4")
      (check-not-equal? (hash-ref sad-ai-last-msg 'content)
                        "Response from anthropic using model claude-3-opus")))

  (test-case "agent selection should be independent across multiple messages"
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-definition])
      (define env (make-environment #f))

      ;; Simulate processing multiple user messages with different agents
      (define messages-and-expected
        (list (cons "joker" "Response from anthropic using model claude-3-opus")
              (cons "sad-ai" "Response from openai using model gpt-4")
              (cons "joker" "Response from anthropic using model claude-3-opus")
              (cons "sad-ai" "Response from openai using model gpt-4")))

      (for ([msg-pair messages-and-expected]
            [i (in-naturals)])

        (define agent-name (car msg-pair))
        (define expected-response (cdr msg-pair))

        (define element (agent-element (agent (agent-id agent-name)) #f #f))
        (define result (execute-agent-element element (format "Message ~a" i) env))

        (check-pred conversation? result)
        (define last-msg (last (conversation-messages result)))
        (check-equal? (hash-ref last-msg 'content)
                      expected-response
                      (format "Message ~a to agent ~a should get correct response" i agent-name)))))

  (test-case "resolve-agent-specification for agent reference"
    (define env (make-test-environment (hash "agent-var" "claude-3-opus-20240229")))
    (define agent-ref (node-reference (agent-id "agent-var")))
    (define result (resolve-agent-specification agent-ref env))
    (check-true (hash? result))
    (check-equal? (hash-ref result 'model) "claude-3-opus-20240229"))

  (test-case "resolve-agent-specification for URN"
    (define env (make-environment #f))
    (define result (resolve-agent-specification "urn:llm:openai:gpt-4" env))
    (check-true (hash? result))
    (check-equal? (hash-ref result 'provider) 'openai)
    (check-equal? (hash-ref result 'model) "gpt-4"))

  ;; Agent chain execution tests
  (test-case "execute-agent-element basic test"
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-definition])
      (define env (make-environment #f))
      (define element (agent-element (agent (agent-id "test-agent")) #f #f))
      (define result (execute-agent-element element "Test input" env))
      (check-pred conversation? result)
      (define last-msg (last (conversation-messages result)))
      (check-equal? (hash-ref last-msg 'content) "Response from anthropic using model test-agent")))

  (test-case "execute-agent-chain with sequential agents"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      (define chain
        (agent-chain (list (agent-element (agent (agent-id "agent1")) #f #f)
                           (agent-element (agent (agent-id "agent2")) #f #f))))
      (define result (execute-agent-chain chain "Initial input" env))
      (check-pred conversation? result)
      (define last-msg (last (conversation-messages result)))
      (check-equal? (hash-ref last-msg 'content) "Response from anthropic using model agent2")))

  (test-case "execute-agent-chain with fan-out and fan-in"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      (define chain
        (agent-chain
         (list (agent-element (agent (agent-id "agent1")) #f #f)
               (agent-element (agent (agent-id "agent2")) (operation 'fan-out) #f)
               (agent-element (agent (agent-id "agent3")) #f #f) ; Input to agent3 is output of agent2
               (agent-element (agent (agent-id "agent4"))
                              (operation 'fan-in)
                              #f)))) ; Input to agent4 is combination of agent2 & agent3 outputs
      (define result (execute-agent-chain chain "Initial input" env))
      (check-pred conversation? result)
      ;; The final result comes from agent4, which processes the combined output
      ;; of the fan-out branches (agent2's output and agent3's output).
      (define last-msg (last (conversation-messages result)))
      (check-equal? (hash-ref last-msg 'content) "Response from anthropic using model agent4")))

  (test-case "execute-agent-chain with nested chain"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      (define nested-chain
        (agent-chain (list (agent-element (agent (agent-id "nested1")) #f #f)
                           (agent-element (agent (agent-id "nested2")) #f #f))))

      (define outer-chain
        (agent-chain (list (agent-element (agent (agent-id "outer1")) #f #f)
                           (agent-element nested-chain #f #f)
                           (agent-element (agent (agent-id "outer2")) #f #f))))

      (define result (execute-agent-chain outer-chain "Initial input" env))
      (check-pred conversation? result)
      (define last-msg (last (conversation-messages result)))
      (check-equal? (hash-ref last-msg 'content) "Response from anthropic using model outer2")))

  ;; New tests for missing functions
  (test-case "get-default-model-for-provider returns expected models"
    (check-equal? (get-default-model-for-provider 'openai) "gpt-4-turbo")
    (check-equal? (get-default-model-for-provider 'anthropic) "claude-sonnet-4-20250514")
    (check-equal? (get-default-model-for-provider 'google) "gemini-1.5-pro")
    (check-equal? (get-default-model-for-provider 'mistral) "mistral-large")
    (check-equal? (get-default-model-for-provider 'unknown) "claude-3-opus-20240229"))

  ;; Test with realistic LLM-MD conversation patterns
  (test-case "llm-md style multi-turn conversation"
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-definition])
      (let ([env (make-environment #f)])
        ;; Simulate an LLM-MD document with multiple agents in conversation:
        ;; user: "Tell me a joke"
        ;; @joker
        ;; user: "Now something sad"
        ;; @sad-ai

        ;; Each message is processed independently as would happen in LLM-MD
        (let* ([turn1-user-element (agent-element (agent (agent-id "user")) #f #f)]
               [turn1-joker-element (agent-element (agent (agent-id "joker")) #f #f)]
               [turn2-user-element (agent-element (agent (agent-id "user")) #f #f)]
               [turn2-sad-ai-element (agent-element (agent (agent-id "sad-ai")) #f #f)])

          ;; Process turn 1: user input passes through
          (let ([user1-result (execute-agent-element turn1-user-element "Tell me a joke" env)])
            (check-pred conversation? user1-result)
            (check-equal? (hash-ref (first (conversation-messages user1-result)) 'content)
                          "Tell me a joke"))

          ;; Process turn 1: joker responds
          (let ([joker-result (execute-agent-element turn1-joker-element "Tell me a joke" env)])
            (check-pred conversation? joker-result)
            (define joker-last-msg (last (conversation-messages joker-result)))
            (check-equal? (hash-ref joker-last-msg 'content)
                          "Response from anthropic using model claude-3-opus"))

          ;; Process turn 2: user input passes through
          (let ([user2-result (execute-agent-element turn2-user-element "Now something sad" env)])
            (check-pred conversation? user2-result)
            (check-equal? (hash-ref (first (conversation-messages user2-result)) 'content)
                          "Now something sad"))

          ;; Process turn 2: sad-ai responds (should not use joker's config)
          (let ([sad-ai-result (execute-agent-element turn2-sad-ai-element "Now something sad" env)])
            (check-pred conversation? sad-ai-result)
            (define sad-ai-last-msg (last (conversation-messages sad-ai-result)))
            (check-equal? (hash-ref sad-ai-last-msg 'content)
                          "Response from openai using model gpt-4"))))))
  (test-case "llm-md style agent chain execution"
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-definition])
      (let ([env (make-environment #f)])
        ;; Simulate a chain like: user: "input" -> @joker -> @sad-ai
        (let* ([chain-elements (list (agent-element (agent (agent-id "user")) #f #f)
                                     (agent-element (agent (agent-id "joker")) #f #f)
                                     (agent-element (agent (agent-id "sad-ai")) #f #f))]
               [conversation-chain (agent-chain chain-elements)])

          (let ([final-result (execute-agent-chain conversation-chain "What's up?" env)])
            (check-pred conversation? final-result)
            ;; Final result should be from sad-ai (last in chain)
            (define last-msg (last (conversation-messages final-result)))
            (check-equal? (hash-ref last-msg 'content) "Response from openai using model gpt-4"))))))

  (test-case "get-default-system-message-for-model returns appropriate messages"
    (define env (make-environment #f))
    (check-equal? (get-default-system-message-for-model 'openai "gpt-4" env)
                  "You are a helpful assistant powered by OpenAI.")
    (check-equal? (get-default-system-message-for-model 'anthropic "claude-3" env)
                  "You are Claude, a helpful AI assistant created by Anthropic.")
    (check-equal? (get-default-system-message-for-model 'unknown "unknown-model" env)
                  "You are a helpful assistant."))

  ;; Tests for patch mode functionality
  (test-case "patch mode applied to assistant agent when enabled in environment"
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-definition])
      (define env (make-environment #f))
      (define-variable! "patch" #t env)
      (define agent-spec (agent (agent-id "assistant")))
      (define result (resolve-agent-specification agent-spec env))
      (check-true (hash? result))
      (check-true (string-contains? (hash-ref result 'system) patch-mode-directive))))

  (test-case "patch mode applied to defined agent when enabled in definition"
    (define (mock-get-agent-with-patch name env)
      (if (string=? name "patch-agent")
          (hash 'provider
                'openai
                'model
                "gpt-4"
                'system
                "Test system message"
                'patch
                #t
                'parameters
                (hash))
          #f))
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-with-patch])
      (define env (make-environment #f))
      (define agent-spec (agent (agent-id "patch-agent")))
      (define result (resolve-agent-specification agent-spec env))
      (check-true (hash? result))
      (check-true (string-contains? (hash-ref result 'system) patch-mode-directive))))

  (test-case "patch mode not applied when disabled"
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-definition])
      (define env (make-environment #f))
      (define agent-spec (agent (agent-id "joker")))
      (define result (resolve-agent-specification agent-spec env))
      (check-true (hash? result))
      (check-false (string-contains? (hash-ref result 'system) "When suggesting changes"))))

  (test-case "patch mode cascades from environment to agent without own system message"
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-definition])
      (define env (make-environment #f))
      (define-variable! "patch" #t env)
      ;; Using a URN which creates a default system message
      (define result (resolve-agent-specification "urn:llm:openai:gpt-4" env))
      (check-true (hash? result))
      (check-true (string-contains? (hash-ref result 'system) patch-mode-directive))))

  (test-case "patch mode applied to fallback model specification"
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-definition])
      (define env (make-environment #f))
      (define-variable! "patch" #t env)
      ;; This will fall back to treating "unknown-model" as a model ID
      (define agent-spec (agent (agent-id "unknown-model")))
      (define result (resolve-agent-specification agent-spec env))
      (check-true (hash? result))
      (check-true (string-contains? (hash-ref result 'system) patch-mode-directive))))

  ;; Test for circular reference detection
  (test-case "circular reference detection in agent resolution"
    (define env (make-environment #f))
    ;; Create a circular reference: agent1 -> agent2 -> agent1
    (define-variable! "agent1" "agent2" env)
    (define-variable! "agent2" "agent1" env)

    (check-exn exn:fail?
               (lambda () (resolve-agent-specification (agent (agent-id "agent1")) env))
               "Should detect circular reference"))

  (test-case "self-referencing agent detection"
    (define env (make-environment #f))
    ;; Create a self-reference
    (define-variable! "self-ref" "self-ref" env)

    (check-exn exn:fail?
               (lambda () (resolve-agent-specification (agent (agent-id "self-ref")) env))
               "Should detect self-reference"))

  ;; Regression test for agent loop response role naming
  (test-case "agent loop should preserve agent names in conversation roles"
    (parameterize
        ([current-send-prompt-proc
          (lambda (provider
                   conv
                   #:model [model #f]
                   #:temperature [temperature #f]
                   #:max-tokens [max-tokens #f]
                   . rest)
            ;; Mock responses based on agent name in system message
            (let ([sys-msg (conversation-system-message conv)])
              (cond
                [(string-contains? sys-msg "joker")
                 "Why did the dog refuse to play fetch? Because it was tired of being a good boy!"]
                [(string-contains? sys-msg "critic") "Cats"]
                [else "Generic response"])))]
         [current-get-agent-definition-proc (lambda (name env)
                                              (cond
                                                [(string=? name "joker")
                                                 (hash 'provider
                                                       'anthropic
                                                       'model
                                                       "claude-3-opus"
                                                       'system
                                                       "I'm a joker agent"
                                                       'parameters
                                                       (hash))]
                                                [(string=? name "critic")
                                                 (hash 'provider
                                                       'anthropic
                                                       'model
                                                       "claude-3-opus"
                                                       'system
                                                       "I'm a critic agent"
                                                       'parameters
                                                       (hash))]
                                                [else #f]))])

      ;; Set up environment with agent definitions and contracts
      (define env (make-environment #f))
      (define-variable! "context_toml" (hash) env)
      (define-variable! "var-contracts" (hash) env)
      (define-variable! "agent-contracts" (hash) env)
      (define-variable! "protocols" (hash 'max-iterations 2) env)

      ;; Create an agent loop: @joker !>> @critic
      (define joker-element (agent-element (agent (agent-id "joker")) #f #f))
      (define critic-element (agent-element (agent (agent-id "critic")) #f #f))
      (define loop-chain (agent-loop-chain joker-element (list critic-element) (hash)))

      ;; Execute the loop
      (define result-conv (execute-agent-loop loop-chain "Create a funny joke about dogs." env))

      ;; Verify that conversation messages have correct agent roles
      (check-pred conversation? result-conv)
      (define messages (conversation-messages result-conv))
      (check-true (> (length messages) 0) "Should have at least one message")

      ;; Check that we have messages with agent-specific roles, not generic "assistant"
      (define agent-messages
        (filter (lambda (msg)
                  (let ([role (hash-ref msg 'role)]) (and (string? role) (string-prefix? role "@"))))
                messages))
      (check-true (> (length agent-messages) 0)
                  "Should have messages with agent-specific roles like @joker, @critic")

      ;; Check that we don't have generic "assistant" messages (except possibly initial user message)
      (define assistant-messages
        (filter (lambda (msg) (equal? (hash-ref msg 'role) "assistant")) messages))
      (check-equal? (length assistant-messages)
                    0
                    "Should not have generic 'assistant' messages in agent loop")))

  (test-case "agent loop preserves agent names in response roles"
    (parameterize ([current-send-prompt-proc
                    (lambda (provider
                             conv
                             #:model [model #f]
                             #:temperature [temperature #f]
                             #:max-tokens [max-tokens #f]
                             . rest)
                      ;; Return different responses based on system message content
                      (cond
                        [(string-contains? (conversation-system-message conv) "joker")
                         "Why did the dog refuse to play fetch?"]
                        [(string-contains? (conversation-system-message conv) "critic") "Cats"]
                        [else "Default response"]))]
                   [current-get-agent-definition-proc (lambda (name env)
                                                        (cond
                                                          [(string=? name "joker")
                                                           (hash 'provider
                                                                 'anthropic
                                                                 'model
                                                                 "claude-3-opus"
                                                                 'system
                                                                 "I'm a joker agent"
                                                                 'parameters
                                                                 (hash))]
                                                          [(string=? name "critic")
                                                           (hash 'provider
                                                                 'anthropic
                                                                 'model
                                                                 "claude-3-opus"
                                                                 'system
                                                                 "I'm a critic agent"
                                                                 'parameters
                                                                 (hash))]
                                                          [else #f]))])

      (define test-env (make-environment #f))
      (define-variable! "context_toml" (hash) test-env)
      (define-variable! "var-contracts" (hash) test-env)
      (define-variable! "agent-contracts" (hash) test-env)
      (define-variable! "protocols" (hash 'max-iterations 2) test-env)

      ;; Test individual agent execution preserves name
      (define joker-element (agent-element (agent (agent-id "joker")) #f #f))
      (define result-conv (execute-agent-element joker-element "Tell me a joke" test-env))

      (check-pred conversation? result-conv)
      (define messages (conversation-messages result-conv))
      (check-true (> (length messages) 0))

      ;; Verify that the last message has the correct agent role
      (define last-msg (last messages))
      (define role (hash-ref last-msg 'role))
      (check-equal? role "@joker" "Agent role should be preserved as @joker"))))
