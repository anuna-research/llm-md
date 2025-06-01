#lang racket

(require "environment.rkt"
         "../llms/api.rkt"
         "../llms/utils.rkt"
         "../llms/types.rkt"
         "../parser/ast.rkt"
         "../logging.rkt"
         net/http-client
         racket/uri
         "../parser/parser.rkt" ; For parse-llm-md
         "../interpreter/evaluation.rkt")

(provide execute-agent-chain
         resolve-agent-specification
         execute-agent-element)

(define (fetch-url-content url-string)
  (log-debug "Fetching URL: ~a" url-string)
  (with-handlers ([exn:fail? (lambda (e)
                               (log-error "Failed to fetch URL '~a': ~a" url-string (exn-message e))
                               #f)])
    (let* ([uri (string->uri url-string)]
           [port-no (uri-port uri)]
           [actual-port (if port-no
                            (uri-port uri)
                            (if (equal? (uri-scheme uri) "https") 443 80))])
      (call-with-input-file* ; Use call-with-input-file* for network connections via get-pure-port
       (lambda () (get-pure-port uri #:port actual-port))
       port->string))))

(define (is-url-string? s)
  (and (string? s) (or (string-prefix? s "http://") (string-prefix? s "https://"))))

;; Uses resolve-file-path from src/interpreter/utils.rkt
(define (is-file-path-string? s)
  (and (string? s)
       (not (is-url-string? s))
       (not (string-prefix? s "urn:llm:"))
       (let ([resolved (resolve-file-path s)]) ; resolve-file-path from interpreter/utils.rkt
         (and resolved (file-exists? resolved)))))

(define MAX_AGENT_RESOLUTION_DEPTH 5)

;; Function to resolve LLM-MD source (file or URL)
(define (resolve-llm-md-source source-string env is-url? depth)
  (log-debug "Resolving LLM-MD source (~a): ~s (depth ~a)"
             (if is-url? "URL" "File")
             source-string
             depth)
  (define content
    (if is-url?
        (fetch-url-content source-string)
        (let ([resolved-path (resolve-file-path source-string)]) ; resolve-file-path is from utils.rkt
          (if (and resolved-path (file-exists? resolved-path))
              (with-input-from-file resolved-path port->string)
              (begin
                (log-warning "File not found for agent source: ~a (resolved to ~s)"
                             source-string
                             resolved-path)
                #f)))))

  (unless content
    (log-error "Could not ~a content for agent source: ~a" (if is-url? "fetch" "read") source-string)
    (return #f))

  (with-handlers
      ([exn:fail? (lambda (e)
                    (log-error "Failed to parse LLM-MD source '~a': ~a" source-string (exn-message e))
                    #f)])
    ;; We need to parse the content string.
    (define-values (ast _ __)
      (with-input-from-string content (lambda () (parse-llm-md (current-input-port)))))

    ;; Create a temporary environment for this sub-agent's context.
    ;; It should not inherit the caller's local env to avoid unintended capture.
    ;; It could inherit from the global scope or be entirely fresh.
    ;; The evaluate-llm-md function will populate variables from the file's context.
    (let* ([sub-agent-env (make-environment #f)] ; Fresh environment
           [default-sys-msg (lookup-variable/default
                             "system_message"
                             env
                             "You are an agent defined from an external source.")])

      ;; evaluate-llm-md populates sub-agent-env from the file's context section
      (evaluate-llm-md ast sub-agent-env)

      (let* ([provider-str (lookup-variable/default "llm-provider" sub-agent-env #f)]
             [provider (if provider-str
                           (string->symbol provider-str)
                           (lookup-variable/default
                            "llm-provider"
                            env
                            'anthropic))] ; Default to calling env's provider or 'anthropic
             [model (lookup-variable/default "llm-model"
                                             sub-agent-env
                                             #f)] ; Model MUST be in the file's context
             [system-message (lookup-variable/default
                              "system_message"
                              sub-agent-env
                              (lookup-variable/default "system" sub-agent-env default-sys-msg))]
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

;; Resolve an agent specification to a concrete configuration
;; Returns a hash table with 'provider, 'model, 'system_message, 'parameters
;; or #f if resolution fails
(define (resolve-agent-specification spec env [depth 0]) ;; Added depth
  (log-debug "Resolving agent specification: ~s (depth ~a)" spec depth)
  (when (> depth MAX_AGENT_RESOLUTION_DEPTH)
    (log-error "Maximum agent resolution depth (~a) exceeded for spec: ~s"
               MAX_AGENT_RESOLUTION_DEPTH
               spec)
    (return #f))

  (cond
    [(agent? spec)
     (let ([agent-name (agent-id-name (agent-identifier spec))])
       (log-debug "Resolving agent name: ~a" agent-name)
       (resolve-agent-name agent-name env (+ depth 1)))] ; Pass incremented depth
    [(node-reference? spec)
     (let* ([var-name (agent-id-name (node-reference-identifier spec))]
            [var-value (lookup-variable var-name env)])
       (if var-value
           (begin
             (log-debug "Resolving agent from variable '@~a' which has value: ~s" var-name var-value)
             ;; If var-value is an AST node (like agent or node-reference), pass it directly
             ;; If var-value is a string, it will be handled by resolve-agent-name
             (if (string? var-value)
                 (resolve-agent-name var-value env (+ depth 1))
                 (resolve-agent-specification var-value env (+ depth 1))))
           (begin
             (log-error "Variable '@~a' not found for agent specification." var-name)
             #f)))]
    [(agent-chain? spec) ; From plan, but might need review if agent spec can be a chain directly
     (log-debug
      "Found nested agent chain spec: ~s. This resolution path might need specific handling."
      spec)
     ;; This case means the *specification itself* is a chain, not that an agent *in* a chain is being resolved.
     ;; The current `execute-agent-element` handles this by returning a special hash.
     (hash 'nested-chain spec)]
    ; Added to handle strings directly if spec is already a string (e.g. from variable)
    [(string? spec) (resolve-agent-name spec env (+ depth 1))]
    [(terminator? spec)
     (log-debug "Found terminator spec.")
     #f] ; From existing code
    [else
     (log-warning "Unsupported agent specification type: ~s" spec)
     #f]))

;; Resolve an agent name to a configuration
(define (resolve-agent-name name env depth) ;; Added depth
  (cond
    ;; Case: "assistant" or empty string (default agent)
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

    ;; Case: LLM-MD URN
    [(string-prefix? name "urn:llm:")
     (log_debug "Attempting to resolve URN: ~a (depth ~a)" name depth)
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

    ;; Case: Context-Defined Agent Name
    [(let ([agent-def (get-agent-definition name env)]) ; Uses agent-definitions.rkt
       (if agent-def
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
                     (hash-ref agent-def 'parameters (make-hash)))))
           #f))] ; Fall through if not found

    ;; Case: URL
    [(is-url-string? name)
     (log-debug "Attempting to resolve agent from URL: ~a (depth ~a)" name depth)
     (resolve-llm-md-source name env #t depth)]

    ;; Case: File Path
    [(is-file-path-string? name) ; Removed env from here, resolve-file-path uses parameter
     (log-debug "Attempting to resolve agent from file path: ~a (depth ~a)" name depth)
     (resolve-llm-md-source name env #f depth)]

    ;; Fallback: Treat as model name or error
    [else
     (log-warning
      "Agent specification '~a' not found as defined agent, URN, file, or URL. (depth ~a). Treating as model name."
      name
      depth)
     ;; Depending on strictness, this could be an error or a fallback to treating 'name' as a model.
     ;; The plan implies this is the fallback for "Default Model" if it's not "assistant" or blank,
     ;; but rather an arbitrary string assumed to be a model.
     (let ([default-provider-str (lookup-variable/default "llm-provider" env "anthropic")])
       (hash 'provider
             (if (string? default-provider-str)
                 (string->symbol default-provider-str)
                 default-provider-str)
             'model
             name ; Treat the name as the model ID
             'system_message
             (lookup-variable/default
              "system_message"
              env
              (lookup-variable/default "system" env "You are a helpful assistant."))
             'parameters
             (make-hash)))]))

;; Get default model for provider
(define (get-default-model-for-provider provider)
  (case provider
    [(anthropic) "claude-3-opus-20240229"]
    [(openai) "gpt-4-turbo-preview"]
    [else "claude-3-opus-20240229"]))

;; Get default system message for a model
(define (get-default-system-message-for-model provider model env)
  (lookup-variable/default "system_message"
                           env
                           (lookup-variable/default "system" env "You are a helpful AI assistant.")))

;; Execute a single agent element with the provided input
(define (execute-agent-element element-ast current-input-for-agent env)
  (define agent-ast (agent-element-agent element-ast))
  (define agent-config
    (resolve-agent-specification agent-ast
                                 env)) ; resolve-agent-specification handles depth internally now

  (if (not agent-config)
      (begin
        (log-warning "Could not resolve agent specification, skipping: ~s" agent-ast)
        current-input-for-agent)

      (if (hash-ref agent-config 'nested-chain #f) ; Existing logic for nested chains
          (let ([nested-chain (hash-ref agent-config 'nested-chain)])
            (log-debug "Executing nested agent chain")
            (execute-agent-chain nested-chain current-input-for-agent env))

          (let* ([agent-provider (hash-ref agent-config 'provider)]
                 [agent-model (hash-ref agent-config 'model)]
                 [agent-system-prompt (hash-ref agent-config 'system_message)]
                 [agent-parameters (hash-ref agent-config 'parameters (make-hash))] ; Get parameters

                 [agent-conversation
                  (make-conversation (list (hash 'role "user" 'content current-input-for-agent))
                                     agent-system-prompt)]

                 [send-prompt-keywords (resolved-params->send-prompt-keywords agent-parameters)])

            (log-info "Sending prompt to agent: ~a (~a/~a) with effective params from: ~s"
                      (if (agent? agent-ast)
                          (agent-id-name (agent-identifier agent-ast))
                          (cond
                            [(node-reference? agent-ast)
                             (format "@~a" (agent-id-name (node-reference-identifier agent-ast)))]
                            [else (format "~s" agent-ast)]))
                      agent-provider
                      agent-model
                      agent-parameters)

            (apply send-prompt
                   agent-provider
                   agent-conversation
                   #:model agent-model
                   send-prompt-keywords)))))

(define (hash-try-ref h key-sym key-str default)
  (hash-ref h key-sym (hash-ref h key-str default)))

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

  ;; Add other known parameters for send-prompt here if any
  ;; For truly arbitrary parameters, send-prompt would need an #:options (hash ...) argument
  (hash-for-each
   params-hash
   (lambda (key value)
     (unless (memq key '(temperature max_tokens max-tokens)) ; Already handled
       (log-warning
        "Agent parameter '~s' with value '~s' is not directly passed to send-prompt by default. Consider extending send-prompt or this handler."
        key
        value))))
  (reverse keywords))

;; Execute an agent chain with the provided input
(define (execute-agent-chain chain-ast initial-input env)
  (log-debug "Executing agent chain: ~s" chain-ast)

  (define elements (agent-chain-elements chain-ast))

  (if (null? elements)
      initial-input

      ;; Handle the first element separately since it doesn't have an operation
      (let* ([first-element (car elements)]
             [rest-elements (cdr elements)]
             [first-result (execute-agent-element first-element initial-input env)])

        ;; If no more elements, just return the first result
        (if (null? rest-elements)
            first-result

            ;; Otherwise, process the rest based on their operations
            (let process-rest ([current-input first-result]
                               [remaining-elements rest-elements]
                               [fan-out-mode? #f]
                               [fan-out-results '()])

              (if (null? remaining-elements)
                  current-input

                  (let* ([current-element (car remaining-elements)]
                         [rest-elements (cdr remaining-elements)]
                         [operation (if (agent-element-operation current-element)
                                        (operation-type (agent-element-operation current-element))
                                        'sequential)])

                    (log-debug "Processing element with operation: ~a, fan-out-mode: ~a"
                               operation
                               fan-out-mode?)

                    (case operation
                      [(sequential)
                       ;; Sequential flow: process element with current input
                       (define result (execute-agent-element current-element current-input env))

                       ;; If we're in fan-out mode, add the result to fan-out-results
                       (if fan-out-mode?
                           (process-rest result
                                         rest-elements
                                         #t
                                         (append fan-out-results (list result)))
                           (process-rest result rest-elements #f '()))]

                      [(fan-out)
                       ;; Fan-out: process element and enter fan-out mode
                       (define result (execute-agent-element current-element current-input env))
                       (process-rest result rest-elements #t (list result))]

                      [(fan-in)
                       ;; Fan-in: combine fan-out results with current input
                       (if fan-out-mode?
                           (let* ([all-results (append fan-out-results (list current-input))]
                                  [merged-input (combine-responses all-results)]
                                  [result (execute-agent-element current-element merged-input env)])
                             (process-rest result rest-elements #f '()))
                           (begin
                             (log-warning "Fan-in operation with no prior fan-out")
                             (let ([result (execute-agent-element current-element current-input env)])
                               (process-rest result rest-elements #f '()))))]

                      [else
                       (log-error "Unknown operation: ~a" operation)
                       (process-rest current-input
                                     rest-elements
                                     fan-out-mode?
                                     fan-out-results)]))))))))

;; Helper to combine multiple responses for fan-in
(define (combine-responses list-of-responses)
  (string-join list-of-responses "\n\n---\n\n"))

(module+ test
  (require rackunit)

  ;; Test resolve-agent-specification
  (test-case "resolve-agent-specification for agent"
    (define env (make-environment))
    (define agent-spec (agent (agent-id "test-agent")))
    (define result (resolve-agent-specification agent-spec env))
    (check-true (hash? result))
    (check-equal? (hash-ref result 'model) "test-agent"))

  ;; Test execute-agent-element with mock send-prompt
  (test-case "execute-agent-element basic test"
    (define env (make-environment))
    (define element (agent-element (agent (agent-id "test-agent")) #f #f))

    ;; Define a parameter for mocking send-prompt
    (define current-send-prompt-proc (make-parameter (lambda args "Default mock response")))

    ;; Mock send-prompt to avoid actual API calls
    (parameterize ([current-send-prompt-proc (lambda (provider conv #:model [model #f])
                                               "Mocked response")])
      (define result
        (with-handlers ([exn:fail? (lambda (e) (exn-message e))])
          (execute-agent-element element "Test input" env)))
      (check-pred string? result))))
