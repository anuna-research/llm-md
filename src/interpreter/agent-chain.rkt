#lang racket

#|
 @title{Agent Chain Interpreter}
 @author{Anuna Research}
 @date{2023}

 This module provides functionality for executing agent chains,
 resolving agent specifications, and executing individual agent elements.
|#

(require racket/contract
         "environment.rkt"
         "../llms/api.rkt"
         "../llms/utils.rkt" ; For parse-llm-urn
         "../llms/types.rkt"
         "../parser/ast.rkt"
         "../logging.rkt"
         "../interpreter/evaluation.rkt" ; For evaluate-llm-md
         "../interpreter/utils.rkt" ; For resolve-file-path
         "../interpreter/types.rkt"
         "../parser/parser.rkt" ; For parse-llm-md
         "agent-definitions.rkt" ; For get-agent-definition
         net/http-client ; For fetching URLs
         net/url) ; For parsing URL strings

(provide (contract-out [execute-agent-chain (-> agent-chain? any/c environment? any/c)]
                       [resolve-agent-specification
                        (->* (any/c environment?) (exact-nonnegative-integer?) (or/c hash? #f))]
                       [execute-agent-element (-> agent-element? any/c environment? any/c)]))

;; ===== Constants =====

(define MAX-AGENT-RESOLUTION-DEPTH 5)

;; ===== Default Model & System Message Functions =====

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
  (define env-default
    (lookup-variable/default "system_message"
                             env
                             (lookup-variable/default "system" env "You are a helpful assistant.")))
  (case provider
    [(openai) "You are a helpful assistant powered by OpenAI."]
    [(anthropic) "You are Claude, a helpful AI assistant created by Anthropic."]
    [(google) "You are Gemini, a helpful AI assistant created by Google."]
    [(mistral) "You are Mistral, a helpful AI assistant."]
    [else env-default]))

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

;; @function{resolve-llm-md-source}
;; @description{Resolves an LLM-MD source (file or URL) to a configuration}
;; @param[source-string]{string?} The source to resolve
;; @param[env]{environment?} The environment in which to resolve the source
;; @param[is-url?]{boolean?} Whether the source is a URL (#t) or a file path (#f)
;; @param[depth]{exact-nonnegative-integer?} The current resolution depth
;; @returns{(or/c hash? #f)} The resolved configuration or #f if resolution fails
(define (resolve-llm-md-source source-string env is-url? depth)
  (log-debug "Resolving LLM-MD source (~a): ~s (depth ~a)"
             (if is-url? "URL" "File")
             source-string
             depth)

  (define content
    (if is-url?
        (fetch-url-content source-string)
        (let ([resolved-path (resolve-file-path source-string)])
          (if (and resolved-path (file-exists? resolved-path))
              (with-input-from-file resolved-path port->string)
              (begin
                (log-warning "File not found for agent source: ~a (resolved to ~s)"
                             source-string
                             resolved-path)
                #f)))))

  (unless content
    (log-error "Could not ~a content for agent source: ~a" (if is-url? "fetch" "read") source-string)
    #f)

  (with-handlers
      ([exn:fail? (lambda (e)
                    (log-error "Failed to parse LLM-MD source '~a': ~a" source-string (exn-message e))
                    #f)])
    (define-values (ast _ __)
      (with-input-from-string content (lambda () (parse-llm-md (current-input-port)))))

    (let* ([sub-agent-env (make-environment #f)]
           [parent-default-sys-msg (lookup-variable/default
                                    "system_message"
                                    env
                                    "You are an agent defined from an external source.")]
           [parent-default-provider-str (lookup-variable/default "llm-provider" env "anthropic")]
           [parent-default-provider (if (string? parent-default-provider-str)
                                        (string->symbol parent-default-provider-str)
                                        parent-default-provider-str)])

      (evaluate-llm-md ast sub-agent-env) ; Populates sub-agent-env

      (let* ([provider-str (lookup-variable/default "llm-provider" sub-agent-env #f)]
             [provider (if provider-str
                           (string->symbol provider-str)
                           parent-default-provider)]
             [model (lookup-variable/default "llm-model" sub-agent-env #f)]
             [system-message
              (lookup-variable/default
               "system_message"
               sub-agent-env
               (lookup-variable/default "system" sub-agent-env parent-default-sys-msg))]
             [parameters (lookup-variable/default "parameters" sub-agent-env (make-hash))])
        (if model
            (hash 'provider
                  provider
                  'model
                  model
                  'system_message
                  system-message
                  'parameters
                  parameters)
            (begin
              (log-error "LLM-MD source '~a' does not define an 'llm-model' in its context."
                         source-string)
              #f))))))

;; @function{resolve-agent-name}
;; @description{Resolves an agent name (string) to a configuration}
;; @param[name]{string?} The agent name to resolve
;; @param[env]{environment?} The environment in which to resolve the name
;; @param[depth]{exact-nonnegative-integer?} The current resolution depth
;; @returns{(or/c hash? #f)} The resolved configuration or #f if resolution fails
(define (resolve-agent-name name env depth)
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
            [main-system-message
             (lookup-variable/default
              "system_message"
              env
              (lookup-variable/default "system" env "You are a helpful assistant."))]
            [main-parameters (lookup-variable/default "parameters" env (make-hash))])
       (hash 'provider
             main-provider
             'model
             (or main-model (get-default-model-for-provider main-provider))
             'system_message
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
              [model (llm-urn-model parsed-urn)])
         (if (and provider model (not (string=? model "")))
             (begin
               (log-debug "Resolved agent from URN: ~a" name)
               (hash 'provider
                     provider
                     'model
                     model
                     'system_message
                     (get-default-system-message-for-model provider model env)
                     'parameters
                     (make-hash)))
             (begin
               (log-error "Invalid URN for agent (missing model): ~a" name)
               #f))))]

    ;; Case 3: Agent name is explicitly defined in context (e.g., from [[agents]] table)
    [(let ([agent-def (get-agent-definition name env)])
       (and agent-def
            (begin
              (log-debug "Resolved agent '~a' from context definition (depth ~a)" name depth)
              (let ([provider-val (hash-ref agent-def 'provider)])
                (hash 'provider
                      (if (string? provider-val)
                          (string->symbol provider-val)
                          provider-val)
                      'model
                      (hash-ref agent-def 'model)
                      'system_message
                      (hash-ref agent-def 'system_message "Default system prompt.")
                      'parameters
                      (hash-ref agent-def 'parameters (make-hash)))))))]

    ;; Case 4: spec is a URL string
    [(is-url-string? name)
     (log-debug "Attempting to resolve agent from URL: ~a (depth ~a)" name depth)
     (resolve-llm-md-source name env #t depth)]

    ;; Case 5: spec is a file path string
    [(is-file-path-string? name)
     (log-debug "Attempting to resolve agent from file path: ~a (depth ~a)" name depth)
     (resolve-llm-md-source name env #f depth)]

    ;; Case 6: Fallback - treat 'name' as a model ID using default provider
    [else
     (log-warning
      "Agent specification '~s' (depth ~a) not found as defined agent, URN, file, or URL. Treating as model name."
      name
      depth)
     (let* ([default-provider-str (lookup-variable/default "llm-provider" env "anthropic")]
            [default-provider (if (string? default-provider-str)
                                  (string->symbol default-provider-str)
                                  default-provider-str)])
       (hash 'provider
             default-provider
             'model
             name ; Treat the name as the model ID
             'system_message
             (lookup-variable/default
              "system_message"
              env
              (lookup-variable/default "system" env "You are a helpful assistant."))
             'parameters
             (make-hash)))]))

;; @function{resolve-agent-specification}
;; @description{Resolves an agent specification to a concrete configuration}
;; @param[spec]{any/c} The agent specification to resolve
;; @param[env]{environment?} The environment in which to resolve the specification
;; @param[depth]{exact-nonnegative-integer? = 0} The current resolution depth
;; @returns{(or/c hash? #f)} The resolved configuration or #f if resolution fails
(define (resolve-agent-specification spec env [depth 0])
  (log-debug "Resolving agent specification: ~s (depth ~a)" spec depth)

  (when (> depth MAX-AGENT-RESOLUTION-DEPTH)
    (log-error "Maximum agent resolution depth (~a) exceeded for spec: ~s"
               MAX-AGENT-RESOLUTION-DEPTH
               spec)
    #f)

  (cond
    [(agent? spec)
     (let ([agent-name (agent-id-name (agent-identifier spec))])
       (log-debug "Resolving agent struct with name: ~a" agent-name)
       (resolve-agent-name agent-name env (+ depth 1)))]

    [(node-reference? spec)
     (let* ([var-name (agent-id-name (node-reference-identifier spec))]
            [var-value (lookup-variable var-name env)])
       (if var-value
           (begin
             (log-debug "Resolving agent from variable '@~a' which has value: ~s" var-name var-value)
             (if (string? var-value)
                 (resolve-agent-name var-value env (+ depth 1))
                 (resolve-agent-specification var-value env (+ depth 1))))
           (begin
             (log-error "Variable '@~a' not found for agent specification." var-name)
             #f)))]

    [(agent-chain? spec)
     (log-debug "Found nested agent chain as spec: ~s" spec)
     (hash 'nested-chain spec)]

    ; Handle if spec is already a string
    [(string? spec) (resolve-agent-name spec env (+ depth 1))]

    [(terminator? spec)
     (log-debug "Found terminator spec.")
     #f]

    [else
     (log-warning "Unsupported agent specification type: ~s" spec)
     #f]))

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
  (define keywords '())

  ;; Standard parameters accepted by send-prompt
  (when (hash-try-ref params-hash 'temperature "temperature" #f)
    (set! keywords
          (list* '#:temperature (hash-try-ref params-hash 'temperature "temperature" #f) keywords)))

  (when (hash-try-ref params-hash 'max_tokens "max_tokens" #f)
    (set! keywords
          (list* '#:max-tokens (hash-try-ref params-hash 'max_tokens "max_tokens" #f) keywords)))

  (when (hash-try-ref params-hash 'max-tokens "max-tokens" #f) ; common alias
    (set! keywords
          (list* '#:max-tokens (hash-try-ref params-hash 'max-tokens "max-tokens" #f) keywords)))

  ;; Log warning for unsupported parameters
  (hash-for-each
   params-hash
   (lambda (key value)
     (let ([key-str (if (symbol? key)
                        (symbol->string key)
                        key)])
       (unless (member key-str '("temperature" "max_tokens" "max-tokens"))
         (log-warning
          "Agent parameter '~s' with value '~s' is not directly passed to send-prompt by default."
          key
          value)))))

  (reverse keywords))

;; ===== Agent Execution =====

;; @function{execute-agent-element}
;; @description{Executes a single agent element with the provided input}
;; @param[element-ast]{agent-element?} The agent element AST to execute
;; @param[current-input-for-agent]{any/c} The input to provide to the agent
;; @param[env]{environment?} The environment in which to execute the agent
;; @returns{any/c} The output from the agent
(define (execute-agent-element element-ast current-input-for-agent env)
  (define agent-ast (agent-element-agent element-ast))
  (define agent-config (resolve-agent-specification agent-ast env 0))

  (if (not agent-config)
      (begin
        (log-warning "Could not resolve agent specification, skipping: ~s" agent-ast)
        current-input-for-agent)

      (if (hash-ref agent-config 'nested-chain #f)
          (let ([nested-chain (hash-ref agent-config 'nested-chain)])
            (log-debug "Executing nested agent chain")
            (execute-agent-chain nested-chain current-input-for-agent env))

          (let* ([agent-provider (hash-ref agent-config 'provider)]
                 [agent-model (hash-ref agent-config 'model)]
                 [agent-system-prompt (hash-ref agent-config 'system_message)]
                 [agent-parameters (hash-ref agent-config 'parameters (make-hash))]

                 [agent-conversation
                  (make-conversation (list (hash 'role "user" 'content current-input-for-agent))
                                     agent-system-prompt)]

                 [send-prompt-keywords (resolved-params->send-prompt-keywords agent-parameters)])

            (log-info "Sending prompt to agent: ~a (~a/~a) with effective params: ~s"
                      (cond
                        [(agent? agent-ast) (agent-id-name (agent-identifier agent-ast))]
                        [(node-reference? agent-ast)
                         (format "@~a" (agent-id-name (node-reference-identifier agent-ast)))]
                        [else (format "~s" agent-ast)])
                      agent-provider
                      agent-model
                      agent-parameters)

            (apply send-prompt
                   agent-provider
                   agent-conversation
                   #:model agent-model
                   send-prompt-keywords)))))

;; @function{combine-responses}
;; @description{Combines multiple responses into a single string}
;; @param[list-of-responses]{(listof any/c)} List of responses to combine
;; @returns{string?} Combined responses
(define (combine-responses list-of-responses)
  (string-join (filter string? list-of-responses) "\n\n---\n\n"))

;; @function execute-agent-chain
;; @description Executes an agent chain with the provided input
;; @param chain-ast [agent-chain?] The agent chain AST to execute
;; @param initial-input [any/c] The initial input to provide to the chain
;; @param env [environment?] The environment in which to execute the chain
;; @returns [any/c] The final output from the chain
(define (execute-agent-chain chain-ast initial-input env)
  (log-debug "Executing agent chain: ~s with initial input: ~s" chain-ast initial-input)

  (define elements-wrapper (agent-chain-elements chain-ast))
  ;; Flatten in case parser returned nested lists (multiple agents in TEXT)
  (define elements (flatten elements-wrapper))

  (log-debug "Flattened elements for chain: ~s" elements)

  (unless (andmap agent-element? elements)
    (log-error "Agent chain AST has non-agent-element items after flattening: ~s" elements)
    (error 'execute-agent-chain "Invalid agent chain structure after flattening."))

  ;; Check if we have a single "user" agent - if so, implicitly add "assistant"
  (define effective-elements
    (if (and (= (length elements) 1)
             (agent-element? (car elements))
             (agent? (agent-element-agent (car elements)))
             (string=? (agent-id-name (agent-identifier (agent-element-agent (car elements))))
                       "user"))
        ;; Add an implicit assistant agent to respond to the user
        (begin
          (log-debug "Single 'user' agent detected, adding implicit 'assistant' agent")
          (list (car elements) ; Keep the user element
                (agent-element (agent (agent-id "assistant")) #f #f))) ; Add assistant
        elements))

  (if (null? effective-elements)
      initial-input

      (let* ([first-element (car effective-elements)]
             [rest-elements (cdr effective-elements)]
             [first-result (execute-agent-element first-element initial-input env)])

        (if (null? rest-elements)
            first-result

            (let process-rest ([current-input first-result]
                               [remaining-elements rest-elements]
                               [fan-out-mode? #f]
                               [fan-out-results '()])

              (if (null? remaining-elements)
                  (if fan-out-mode?
                      (combine-responses (append fan-out-results (list current-input)))
                      current-input)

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
                       (define result (execute-agent-element current-element current-input env))
                       (if fan-out-mode?
                           (process-rest result
                                         next-elements
                                         #t
                                         (append fan-out-results (list result)))
                           (process-rest result next-elements #f '()))]

                      [(fan-out)
                       (define result (execute-agent-element current-element current-input env))
                       (process-rest result
                                     next-elements
                                     #t
                                     (if fan-out-mode?
                                         (append fan-out-results (list result))
                                         (list result)))]

                      [(fan-in)
                       (if fan-out-mode?
                           (let* ([all-results (append fan-out-results (list current-input))]
                                  [merged-input (combine-responses all-results)]
                                  [result (execute-agent-element current-element merged-input env)])
                             (process-rest result next-elements #f '()))
                           (begin
                             (log-warning
                              "Fan-in operation with no prior fan-out. Using current input.")
                             (let ([result (execute-agent-element current-element current-input env)])
                               (process-rest result next-elements #f '()))))]

                      [else
                       (log-error "Unknown operation: ~a" operation)
                       (process-rest current-input
                                     next-elements
                                     fan-out-mode?
                                     fan-out-results)]))))))))

;; ===== Tests =====
(module+ test
  (require rackunit
           "environment.rkt" ; Provides make-environment, define-variable
           "../parser/ast.rkt" ; Provides agent, agent-id, node-reference, etc.
           "../llms/api.rkt" ; For current-send-prompt-proc (parameter)
           "agent-definitions.rkt" ; For current-get-agent-definition-proc (parameter)
           ;; For current-log-level parameter used in parameterize:
           "../logging.rkt" ; << This is where current-log-level is expected
           )

  ;; Helper functions for testing
  (define (make-test-environment [variables (hash)])
    (define env (make-environment #f))
    (for ([(k v) (in-hash variables)]) ; Ensure racket/for is required
      (define-variable! k v env)) ; Ensure environment.rkt is required
    env)

  (define (mock-send-prompt provider conv #:model [model #f] . rest)
    (format "Response from ~a using model ~a" provider model))

  (define (mock-get-agent-definition name env)
    (cond
      [(string=? name "defined-agent")
       (hash 'provider
             'openai
             'model
             "gpt-4"
             'system_message
             "Test system message"
             'parameters
             (hash 'temperature 0.7))]
      [else #f]))

  ;; Basic agent resolution tests
  (test-case "resolve-agent-specification for basic agent"
    (define env (make-environment #f))
    (define agent-spec (agent (agent-id "test-agent")))
    (define result (resolve-agent-specification agent-spec env))
    (check-true (hash? result))
    (check-equal? (hash-ref result 'model) "test-agent"))

  (test-case "resolve-agent-specification for agent reference"
    (define env (make-test-environment (hash "agent-var" "claude-3-opus-20240229")))
    (define agent-ref (node-reference (agent-id "agent-var")))
    (define result (resolve-agent-specification agent-ref env))
    (check-true (hash? result))
    (check-equal? (hash-ref result 'model) "claude-3-opus-20240229"))

  (test-case "resolve-agent-specification for URN"
    (parameterize ([current-log-level 'error]) ; This parameter needs to be available
      (define env (make-environment #f))
      (define result (resolve-agent-specification "urn:llm:openai:gpt-4" env))
      (check-true (hash? result))
      (check-equal? (hash-ref result 'provider) 'openai)
      (check-equal? (hash-ref result 'model) "gpt-4")))

  ;; Agent chain execution tests
  (test-case "execute-agent-element basic test"
    (parameterize ([send-prompt mock-send-prompt]
                   [get-agent-definition mock-get-agent-definition]
                   [current-log-level 'error])
      (define env (make-environment #f))
      (define element (agent-element (agent (agent-id "test-agent")) #f #f))
      (define result (execute-agent-element element "Test input" env))
      (check-pred string? result)
      (check-equal? result "Response from anthropic using model test-agent")))

  (test-case "execute-agent-chain with sequential agents"
    (parameterize ([send-prompt mock-send-prompt]
                   [current-log-level 'error])
      (define env (make-environment #f))
      (define chain
        (agent-chain (list (agent-element (agent (agent-id "agent1")) #f #f)
                           (agent-element (agent (agent-id "agent2")) #f #f))))
      (define result (execute-agent-chain chain "Initial input" env))
      (check-pred string? result)
      (check-equal? result "Response from anthropic using model agent2")))

  (test-case "execute-agent-chain with fan-out and fan-in"
    (parameterize ([send-prompt mock-send-prompt]
                   [current-log-level 'error])
      (define env (make-environment #f))
      (define chain
        (agent-chain
         (list (agent-element (agent (agent-id "agent1")) #f #f)
               (agent-element (agent (agent-id "agent2")) 'fan-out #f)
               (agent-element (agent (agent-id "agent3")) #f #f) ; Input to agent3 is output of agent2
               (agent-element (agent (agent-id "agent4"))
                              'fan-in
                              #f)))) ; Input to agent4 is combination of agent2 & agent3 outputs
      (define result (execute-agent-chain chain "Initial input" env))
      (check-pred string? result)
      ;; The final result comes from agent4, which processes the combined output
      ;; of the fan-out branches (agent2's output and agent3's output).
      (check-equal? result "Response from anthropic using model agent4")))

  (test-case "execute-agent-chain with nested chain"
    (parameterize ([send-prompt mock-send-prompt]
                   [current-log-level 'error])
      (define env (make-environment #f))
      (define nested-chain
        (agent-chain (list (agent-element (agent (agent-id "nested1")) #f #f)
                           (agent-element (agent (agent-id "nested2")) #f #f))))

      (define outer-chain
        (agent-chain (list (agent-element (agent (agent-id "outer1")) #f #f)
                           (agent-element nested-chain #f #f)
                           (agent-element (agent (agent-id "outer2")) #f #f))))

      (define result (execute-agent-chain outer-chain "Initial input" env))
      (check-pred string? result)
      (check-equal? result "Response from anthropic using model outer2")))

  ;; New tests for missing functions
  (test-case "get-default-model-for-provider returns expected models"
    (check-equal? (get-default-model-for-provider 'openai) "gpt-4-turbo")
    (check-equal? (get-default-model-for-provider 'anthropic) "claude-3-opus-20240229")
    (check-equal? (get-default-model-for-provider 'google) "gemini-1.5-pro")
    (check-equal? (get-default-model-for-provider 'mistral) "mistral-large")
    (check-equal? (get-default-model-for-provider 'unknown) "claude-3-opus-20240229"))

  (test-case "get-default-system-message-for-model returns appropriate messages"
    (define env (make-environment #f))
    (check-equal? (get-default-system-message-for-model 'openai "gpt-4" env)
                  "You are a helpful assistant powered by OpenAI.")
    (check-equal? (get-default-system-message-for-model 'anthropic "claude-3" env)
                  "You are Claude, a helpful AI assistant created by Anthropic.")
    (check-equal? (get-default-system-message-for-model 'unknown "unknown-model" env)
                  "You are a helpful assistant.")))
