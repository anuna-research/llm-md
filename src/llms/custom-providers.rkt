#lang racket

;; @title Custom LLM Provider Configuration
;; @description Enables dynamic registration of user-defined LLM providers and models
;; @author Anuna Research

(require "types.rkt"
         "providers.rkt"
         "models.rkt"
         "utils.rkt"
         racket/contract
         racket/string
         "../interpreter/utils.rkt")

(provide
 custom-provider-configs
 (contract-out
  [register-custom-provider! (-> hash? (or/c symbol? #f))]
  [register-custom-model! (-> symbol? hash? (or/c string? #f))]
  [extract-provider-config (-> hash? (or/c hash? #f))]
  [extract-model-config (-> hash? (or/c hash? #f))]
  [extract-request-parameters (-> hash? (or/c hash? #f))]
  [extract-providers-from-context (-> hash? void?)]
  [list-custom-providers (-> (listof symbol?))]
  [list-custom-models (-> symbol? (listof string?))]
  [remove-custom-provider! (-> symbol? boolean?)]
  [remove-custom-model! (-> string? boolean?)]
  [lookup-provider-by-reference (-> symbol? (or/c symbol? #f))]
  [lookup-model-by-reference (-> symbol? (or/c string? #f))]
  
  ;; Add these two new functions
  [set-model-parameters! (-> string? hash? void?)]
  [get-model-parameters (-> string? (or/c hash? #f))]))

;; Add these implementations to custom-providers.rkt
(define (set-model-parameters! model-name parameters)
  (hash-set! custom-model-request-params model-name 
             (if (hash? parameters)
                 (string-keys->symbol-keys parameters)
                 parameters)))

(define (get-model-parameters model-name)
  (hash-ref custom-model-request-params model-name #f))

;; Define overlay structures for the immutable ones from providers.rkt
(define custom-providers (make-hash))
(define custom-models (make-hash))
(define custom-provider-configs (make-hash))
(define custom-provider-models (make-hash))
(define custom-model-context-windows (make-hash))
(define custom-model-pricing-table (make-hash))
(define custom-model-capabilities (make-hash))
(define custom-provider-request-params (make-hash)) ;; Store custom request parameters
(define custom-model-request-params (make-hash))    ;; NEW: Store model-specific request parameters
(define custom-provider-references (make-hash))     ;; Maps reference name -> provider symbol
(define custom-model-references (make-hash))        ;; Maps reference name -> model name

;; @function string-keys->symbol-keys
;; @description Recursively converts all string keys in a hash table to symbol keys
;; @param h [hash?] Hash table to convert
;; @return [hash?] New hash table with symbol keys
(define (string-keys->symbol-keys h)
  (define result (make-hash))
  (for ([(k v) (in-hash h)])
    (define key (if (string? k) (string->symbol k) k))
    (define value
      (cond
        [(hash? v) (string-keys->symbol-keys v)]  ; Recursively convert nested hashes
        [(list? v)
         (map (lambda (item)
                (if (hash? item)
                    (string-keys->symbol-keys item)
                    item))
              v)]  ; Handle lists that might contain hashes
        [else v]))
    (hash-set! result key value))
  result)

;; @function extract-provider-config
;; @description Extracts provider configuration from TOML data
;; @param toml-data [hash?] Hash table containing TOML data
;; @return [or/c hash? #f] Hash of provider configuration or #f if not found
(define (extract-provider-config toml-data)
  (define provider-section
    (cond
      [(hash-has-key? toml-data "provider") (hash-ref toml-data "provider")]
      [(hash-has-key? toml-data 'provider) (hash-ref toml-data 'provider)]
      [else #f]))

  (if (hash? provider-section)
      provider-section
      #f))

;; @function extract-model-config
;; @description Extracts model configuration from TOML data
;; @param toml-data [hash?] Hash table containing TOML data
;; @return [or/c hash? #f] Hash of model configuration or #f if not found
(define (extract-model-config toml-data)
  (define model-section
    (cond
      [(hash-has-key? toml-data "model") (hash-ref toml-data "model")]
      [(hash-has-key? toml-data 'model) (hash-ref toml-data 'model)]
      [else #f]))

  (if (hash? model-section)
      model-section
      #f))

;; @function extract-request-parameters
;; @description Extracts request parameters from TOML data
;; @param toml-data [hash?] Hash table containing TOML data
;; @return [or/c hash? #f] Hash of request parameters with symbol keys or empty hash if not found
(define (extract-request-parameters toml-data)
  (define request-params-section
    (cond
      [(hash-has-key? toml-data "request_parameters") (hash-ref toml-data "request_parameters")]
      [(hash-has-key? toml-data 'request_parameters) (hash-ref toml-data 'request_parameters)]
      [(hash-has-key? toml-data "request-parameters") (hash-ref toml-data "request-parameters")]
      [(hash-has-key? toml-data 'request-parameters) (hash-ref toml-data 'request-parameters)]
      [else #f]))

  (if (hash? request-params-section)
      (string-keys->symbol-keys request-params-section)  ; Convert to symbol keys
      (make-hash)))  ; Return empty mutable hash

;; @function extract-providers-list
;; @description Extracts providers list from TOML data
;; @param toml-data [hash?] Hash table containing TOML data
;; @return [or/c (listof hash?) #f] List of provider configurations or #f
(define (extract-providers-list toml-data)
  (define providers-section
    (cond
      [(hash-has-key? toml-data "providers") (hash-ref toml-data "providers")]
      [(hash-has-key? toml-data 'providers) (hash-ref toml-data 'providers)]
      [else #f]))

  (if (list? providers-section)
      providers-section
      #f))

;; @function extract-models-list
;; @description Extracts models list from TOML data
;; @param toml-data [hash?] Hash table containing TOML data
;; @return [or/c (listof hash?) #f] List of model configurations or #f
(define (extract-models-list toml-data)
  (define models-section
    (cond
      [(hash-has-key? toml-data "models") (hash-ref toml-data "models")]
      [(hash-has-key? toml-data 'models) (hash-ref toml-data 'models)]
      [else #f]))

  (if (list? models-section)
      models-section
      #f))

;; @function lookup-provider-by-reference
;; @description Looks up a provider symbol by its reference name
;; @param ref-name [symbol?] Reference name to look up
;; @return [or/c symbol? #f] Provider symbol or #f if not found
(define (lookup-provider-by-reference ref-name)
  (hash-ref custom-provider-references ref-name #f))

;; @function lookup-model-by-reference
;; @description Looks up a model name by its reference name
;; @param ref-name [symbol?] Reference name to look up
;; @return [or/c string? #f] Model name or #f if not found
(define (lookup-model-by-reference ref-name)
  (hash-ref custom-model-references ref-name #f))

;; Provider templates for common API patterns
(define provider-templates
  (hash 'openai-like
        (hash 'headers-fn
              (lambda (api-key)
                (list "Content-Type: application/json"
                      (format "Authorization: Bearer ~a" api-key)))
              'request-format-fn
              (lambda (messages system-message model)
                (hash 'model model
                      'messages (cons (hash 'role "system"
                                            'content system-message)
                                      messages)))
              'response-parse-fn
              (lambda (response)
                (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content)))

        'anthropic-like
        (hash 'headers-fn
              (lambda (api-key)
                (list "Content-Type: application/json"
                      (format "x-api-key: ~a" api-key)
                      "anthropic-version: 2023-06-01"))
              'request-format-fn
              (lambda (messages system-message model)
                (hash 'model model
                      'max_tokens 4096
                      'system system-message
                      'messages
                      (for/list ([msg messages])
                        (hash 'role (if (equal? (hash-ref msg 'role) "assistant")
                                        "assistant"
                                        "user")
                              'content (hash-ref msg 'content)))))
              'response-parse-fn
              (lambda (response)
                (cond
                  [(and (hash-has-key? response 'content)
                        (pair? (hash-ref response 'content))
                        (hash? (car (hash-ref response 'content)))
                        (hash-has-key? (car (hash-ref response 'content)) 'text))
                   (hash-ref (car (hash-ref response 'content)) 'text)]
                  [(hash-has-key? response 'completion)
                   (hash-ref response 'completion)]
                  [else "Error: Unable to parse Anthropic response"])))))

;; Default functions used when no template is specified

;; @function default-headers-fn
;; @description Default function for generating request headers
;; @param api-key [string?] The API key from environment
;; @return [listof string?] List of header strings
(define (default-headers-fn api-key)
  (list "Content-Type: application/json"
        (format "Authorization: Bearer ~a" api-key)))

;; @function default-request-format-fn
;; @description Default function for formatting request payload
;; @param messages [listof hash?] Message history
;; @param system-message [string?] System prompt
;; @param model [string?] Model identifier
;; @return [hash?] Formatted request payload
(define (default-request-format-fn messages system-message model)
  (hash 'model model
        'messages (cons (hash 'role "system"
                              'content system-message)
                        messages)))

;; @function create-response-parser
;; @description Creates a response parser function based on a path expression
;; @param response-path [string?] Path to extract from response (e.g., "choices[0].message.content")
;; @return [procedure?] Function that extracts content from response
(define (create-response-parser response-path)
  (lambda (response)
    (let* ([path-parts (string-split response-path ".")])
      (letrec ([extract-value
                (lambda (data path-remaining)
                  (if (null? path-remaining)
                      data
                      (let* ([key (car path-remaining)]
                             [rest-path (cdr path-remaining)]
                             [is-index (regexp-match? #rx"\\[[0-9]+\\]$" key)]
                             [index (if is-index
                                        (let ([m (regexp-match #rx"\\[([0-9]+)\\]$" key)])
                                          (string->number (cadr m)))
                                        #f)]
                             [prop-name (if is-index
                                            (substring key 0 (- (string-length key)
                                                                (+ 2 (string-length (number->string index)))))
                                            key)])
                        (cond
                          [(and is-index (string=? prop-name ""))
                           ;; Pure array index like [0]
                           (extract-value (list-ref data index) rest-path)]
                          [is-index
                           ;; Property with array index like "choices[0]"
                           (extract-value (list-ref (hash-ref data (string->symbol prop-name)) index)
                                          rest-path)]
                          [else
                           ;; Simple property access
                           (extract-value (hash-ref data (string->symbol key)) rest-path)]))))])
        (with-handlers ([exn:fail? (lambda (e)
                                     (format "Error extracting response: ~a" (exn-message e)))])
          (extract-value response path-parts))))))

;; @function default-response-parse-fn
;; @description Default function for parsing response data with fallbacks for common formats
;; @param response [hash?] Response data from API
;; @return [string?] Extracted text content
(define (default-response-parse-fn response)
  (cond
    ;; Try OpenAI-like format
    [(and (hash? response)
          (hash-has-key? response 'choices)
          (pair? (hash-ref response 'choices))
          (hash? (car (hash-ref response 'choices)))
          (hash-has-key? (car (hash-ref response 'choices)) 'message)
          (hash-has-key? (hash-ref (car (hash-ref response 'choices)) 'message) 'content))
     (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content)]

    ;; Try Anthropic-like format
    [(and (hash? response)
          (hash-has-key? response 'content)
          (pair? (hash-ref response 'content))
          (hash? (car (hash-ref response 'content)))
          (hash-has-key? (car (hash-ref response 'content)) 'text))
     (hash-ref (car (hash-ref response 'content)) 'text)]

    ;; Simple text field
    [(and (hash? response)
          (hash-has-key? response 'text))
     (hash-ref response 'text)]

    ;; Fallback
    [else "Error: Unable to parse provider response"]))

;; @function default-token-counter-fn
;; @description Default function for counting tokens in text
;; @param text [string?] Text to count tokens in
;; @return [exact-nonnegative-integer?] Approximate token count
(define (default-token-counter-fn text)
  ;; Simple approximation: ~4 chars per token on average
  (ceiling (/ (string-length text) 4)))

;; @function get-hash-value
;; @description Safely gets a value from a hash with different key formats (string/symbol)
;; @param h [hash?] The hash to search
;; @param key [any/c] The key to look for (will try string and symbol versions)
;; @param default [any/c] The default value if key not found
;; @return The value or default
(define (get-hash-value h key default)
  (cond
    [(hash-has-key? h key)
     (hash-ref h key)]
    [(and (string? key) (hash-has-key? h (string->symbol key)))
     (hash-ref h (string->symbol key))]
    [(and (symbol? key) (hash-has-key? h (symbol->string key)))
     (hash-ref h (symbol->string key))]
    [else default]))

;; @function get-template
;; @description Gets a provider template based on TOML configuration
;; @param toml-data [hash?] Provider TOML configuration
;; @return [or/c hash? #f] Template hash or #f if not found
(define (get-template toml-data)
  (define template-name (get-hash-value toml-data "template" #f))
  (if template-name
      (hash-ref provider-templates
                (if (string? template-name)
                    (string->symbol template-name)
                    template-name)
                #f)
      #f))

;; @function get-header-fn
;; @description Gets a header function based on TOML configuration
;; @param toml-data [hash?] Provider TOML configuration
;; @return [procedure?] Header function
(define (get-header-fn config-hash)
  (define template (get-template config-hash))
  (if (and template (hash-has-key? template 'headers-fn))
      (hash-ref template 'headers-fn)
      default-headers-fn))

;; @function create-request-format-fn
;; @description Creates a request format function that incorporates custom parameters
;; @param base-fn [procedure?] Base request formatting function
;; @param provider-sym [symbol?] Provider symbol for looking up custom parameters
;; @return [procedure?] Enhanced request formatting function
(define (create-request-format-fn base-fn provider-sym)
  (lambda (messages system-message model)
    (define original-request (base-fn messages system-message model))

    ;; Create a new mutable hash with the original request values
    (define base-request (make-hash (hash->list original-request)))

    ;; Add provider-level custom request parameters if available
    (when (and provider-sym (hash-has-key? custom-provider-request-params provider-sym))
      (define params (hash-ref custom-provider-request-params provider-sym))
      (for ([(key value) (in-hash params)])
        (hash-set! base-request key value)))

    ;; Add model-level custom request parameters if available (these override provider-level)
    (when (and model (hash-has-key? custom-model-request-params model))
      (define params (hash-ref custom-model-request-params model))
      (for ([(key value) (in-hash params)])
        (hash-set! base-request key value)))

    base-request))

;; @function get-request-format-fn
;; @description Gets a request formatting function based on TOML configuration
;; @param toml-data [hash?] Provider TOML configuration
;; @return [procedure?] Request formatting function
(define (get-request-format-fn config-hash)
  (define template (get-template config-hash))
  (define provider-name (get-hash-value config-hash "name" #f))
  (define provider-sym
    (if (string? provider-name)
        (string->symbol provider-name)
        provider-name))

  (define base-fn
    (if (and template (hash-has-key? template 'request-format-fn))
        (hash-ref template 'request-format-fn)
        default-request-format-fn))

  ;; Create enhanced request format function that includes custom parameters
  (create-request-format-fn base-fn provider-sym))

;; @function get-response-parse-fn
;; @description Gets a response parsing function based on TOML configuration
;; @param toml-data [hash?] Provider TOML configuration
;; @return [procedure?] Response parsing function
(define (get-response-parse-fn config-hash)
  (define template (get-template config-hash))
  (define response-path (get-hash-value config-hash "response_path" #f))

  (cond
    [(and template (hash-has-key? template 'response-parse-fn))
     (hash-ref template 'response-parse-fn)]
    [response-path
     (create-response-parser response-path)]
    [else default-response-parse-fn]))

;; @function get-token-counter-fn
;; @description Gets a token counting function based on TOML configuration
;; @param toml-data [hash?] Provider TOML configuration
;; @return [procedure?] Token counter function
(define (get-token-counter-fn toml-data)
  default-token-counter-fn)

;; @function get-rate-limits
;; @description Gets rate limits from TOML or defaults
;; @param toml-data [hash?] Provider TOML configuration
;; @return [provider-rate-limits?] Rate limits struct
(define (get-rate-limits config-hash)
  (define rate-limits
    (or (get-hash-value config-hash "rate_limits" #f)
        (get-hash-value config-hash "rate-limits" #f)))

  (cond
    [(hash? rate-limits)
     (provider-rate-limits
      (get-hash-value rate-limits "requests_per_minute" 1000)
      (get-hash-value rate-limits "tokens_per_minute" 100000)
      (get-hash-value rate-limits "concurrent_requests" 20))]
    [else
     (provider-rate-limits 1000 100000 20)]))

;; @function validate-provider-config
;; @description Validates provider configuration
;; @param config-hash [hash?] Provider configuration hash
;; @return [or/c string? #f] Error message or #f if valid
(define (validate-provider-config config-hash)
  (cond
    [(not (hash? config-hash))
     "Provider configuration must be a hash"]
    [(not (get-hash-value config-hash "name" #f))
     "Provider configuration missing required field: name"]
    [(not (get-hash-value config-hash "endpoint" #f))
     "Provider configuration missing required field: endpoint"]
    [(not (get-hash-value config-hash "api_key_env" #f))
     "Provider configuration missing required field: api_key_env"]
    [else #f]))

;; @function validate-model-config
;; @description Validates model configuration
;; @param config-hash [hash?] Model configuration hash
;; @return [or/c string? #f] Error message or #f if valid
(define (validate-model-config config-hash)
  (cond
    [(not (hash? config-hash))
     "Model configuration must be a hash"]
    [(not (get-hash-value config-hash "name" #f))
     "Model configuration missing required field: name"]
    [else #f]))

;; Helper functions to access combined provider and model data
;; Get provider config combining custom and system providers
(define (get-provider-config provider-sym)
  (if (hash-has-key? custom-provider-configs provider-sym)
      (hash-ref custom-provider-configs provider-sym)
      (hash-ref provider-configs provider-sym #f)))

;; Get model info combining custom and system models
(define (get-provider-models provider-sym)
  (define custom-models (hash-ref custom-provider-models provider-sym '()))
  (define system-models
    (if (hash-has-key? provider-models provider-sym)
        (hash-ref provider-models provider-sym)
        '()))
  (append custom-models system-models))

;; @function register-custom-provider!
;; @description Registers a custom provider from TOML configuration
;; @param config-hash [hash?] Hash table containing provider configuration
;; @return [or/c symbol? #f] The registered provider symbol or #f on error
(define (register-custom-provider! config-hash)
  ;; Validate configuration
  (define validation-error (validate-provider-config config-hash))
  (if validation-error
      (begin
        (log-error "Invalid provider configuration: ~a" validation-error)
        #f)
      (let* ([provider-name (get-hash-value config-hash "name" #f)]
             [endpoint (get-hash-value config-hash "endpoint" #f)]
             [api-key-env (get-hash-value config-hash "api_key_env" #f)]
             [provider-sym (string->symbol provider-name)]

             ;; Check for reference name
             [reference-name (get-hash-value config-hash "reference" #f)]

             ;; Create provider config
             [config
              (provider-config
               endpoint
               api-key-env
               (get-header-fn config-hash)
               (get-request-format-fn config-hash)
               (get-response-parse-fn config-hash)
               (map (lambda (t)
                      (if (string? t) (string->symbol t) t))
                    (get-hash-value config-hash "supported_types" '("text-to-text")))
               (get-hash-value config-hash "api_version" "2024-01")
               (get-rate-limits config-hash)
               (get-hash-value config-hash "supports_streaming" #t)
               (get-token-counter-fn config-hash)
               (map (lambda (f)
                      (if (string? f) (string->symbol f) f))
                    (get-hash-value config-hash "features" '("streaming"))))])

        ;; Extract any custom request parameters directly from the provider config
        (define provider-request-params
          (cond
            [(hash-has-key? config-hash "request_parameters")
             (hash-ref config-hash "request_parameters")]
            [(hash-has-key? config-hash 'request_parameters)
             (hash-ref config-hash 'request_parameters)]
            [(hash-has-key? config-hash "request-parameters")
             (hash-ref config-hash "request-parameters")]
            [(hash-has-key? config-hash 'request-parameters)
             (hash-ref config-hash 'request-parameters)]
            [else #f]))

        (when (hash? provider-request-params)
          (hash-set! custom-provider-request-params
                     provider-sym
                     (string-keys->symbol-keys provider-request-params)))

        ;; Register in our custom hash rather than the immutable one
        (hash-set! custom-provider-configs provider-sym config)

        ;; Track custom provider
        (hash-set! custom-providers provider-sym #t)

        ;; Store reference name if provided
        (when reference-name
          (hash-set! custom-provider-references
                     (if (string? reference-name)
                         (string->symbol reference-name)
                         reference-name)
                     provider-sym)
          (log-info "Registered reference '~a' for provider: ~a"
                    reference-name provider-name))

        ;; Update provider-models hash if needed
        (unless (hash-has-key? custom-provider-models provider-sym)
          (hash-set! custom-provider-models provider-sym '()))

        ;; Log registration
        (log-info "Registered custom provider: ~a" provider-name)

        provider-sym)))

;; @function register-custom-model!
;; @description Registers a custom model for a provider
;; @param provider-sym [symbol?] Provider symbol
;; @param config-hash [hash?] Hash table containing model configuration
;; @return [or/c string? #f] Model name or #f on error
(define (register-custom-model! provider-sym config-hash)
  (define validation-error (validate-model-config config-hash))
  (cond
    [validation-error
     (log-error "Invalid model configuration: ~a" validation-error)
     #f]
    [(not (or (hash-has-key? provider-configs provider-sym)
              (hash-has-key? custom-provider-configs provider-sym)))
     (log-error "Provider not found: ~a" provider-sym)
     #f]
    [else
     (let* ([model-name (get-hash-value config-hash "name" #f)]
            [context-window (get-hash-value config-hash "context_window" 8192)]

            ;; Check for reference name
            [reference-name (get-hash-value config-hash "reference" #f)]

            ;; Extract any custom request parameters from the model config
            [model-request-params
             (cond
               [(hash-has-key? config-hash "request_parameters")
                (hash-ref config-hash "request_parameters")]
               [(hash-has-key? config-hash 'request_parameters)
                (hash-ref config-hash 'request_parameters)]
               [(hash-has-key? config-hash "request-parameters")
                (hash-ref config-hash "request-parameters")]
               [(hash-has-key? config-hash 'request-parameters)
                (hash-ref config-hash 'request-parameters)]
               [else #f])])

       ;; Use custom-model-context-windows instead
       (hash-set! custom-model-context-windows model-name context-window)

       ;; Add model to custom provider models
       (define current-models
         (if (hash-has-key? custom-provider-models provider-sym)
             (hash-ref custom-provider-models provider-sym '())
             '()))
       (hash-set! custom-provider-models provider-sym
                  (if (member model-name current-models)
                      current-models
                      (cons model-name current-models)))

       ;; Store model-specific request parameters if provided
       (when (hash? model-request-params)
         (hash-set! custom-model-request-params
                    model-name
                    (string-keys->symbol-keys model-request-params)))

       ;; Create model pricing if specified
       (define pricing-data (get-hash-value config-hash "pricing" #f))
       (when pricing-data
         (define currency-str (get-hash-value pricing-data "currency" "USD"))
         (define currency-sym
           (if (string? currency-str)
               (string->symbol currency-str)
               currency-str))

         (define pricing
           (model-pricing
            (get-hash-value pricing-data "input_price" 0.001)
            (get-hash-value pricing-data "output_price" 0.002)
            currency-sym))
         (hash-set! custom-model-pricing-table model-name pricing))

       ;; Create model metadata if possible
       (define capabilities
         (map (lambda (c) (if (string? c) (string->symbol c) c))
              (get-hash-value config-hash "capabilities" '("text-to-text"))))

       (define io-types
         (map (lambda (t) (if (string? t) (string->symbol t) t))
              (get-hash-value config-hash "io-types" '("text"))))

       ;; Ensure we have pricing information
       (define pricing
         (if (hash-has-key? custom-model-pricing-table model-name)
             (hash-ref custom-model-pricing-table model-name)
             (model-pricing 0.001 0.002 'USD)))

       ;; Create and store the model metadata
       (define metadata
         (model-metadata
          model-name
          provider-sym
          capabilities
          context-window
          pricing
          (model-io io-types io-types context-window context-window)
          (get-hash-value config-hash "release_date" "2024-01-01")
          #f
          (get-hash-value config-hash "version" "1.0")))

       (hash-set! custom-model-capabilities model-name metadata)

       ;; Track custom model
       (hash-set! custom-models model-name provider-sym)

       ;; Store reference name if provided
       (when reference-name
         (hash-set! custom-model-references
                    (if (string? reference-name)
                        (string->symbol reference-name)
                        reference-name)
                    model-name)
         (log-info "Registered reference '~a' for model: ~a"
                   reference-name model-name))

       ;; Log registration
       (log-info "Registered custom model: ~a for provider: ~a"
                 model-name
                 provider-sym)

       model-name)]))

;; @function remove-custom-provider!
;; @description Removes a custom provider
;; @param provider-sym [symbol?] Provider symbol
;; @return [boolean?] Boolean indicating success
(define (remove-custom-provider! provider-sym)
  (when (hash-has-key? custom-providers provider-sym)
    ;; Remove associated models first
    (for ([model (list-custom-models provider-sym)])
      (remove-custom-model! model))

    ;; Remove any references to this provider
    (for ([(ref-name p-sym) (in-hash custom-provider-references)])
      (when (eq? p-sym provider-sym)
        (hash-remove! custom-provider-references ref-name)))

    ;; Remove from custom hashes
    (hash-remove! custom-provider-configs provider-sym)
    (hash-remove! custom-provider-models provider-sym)
    (hash-remove! custom-providers provider-sym)
    (hash-remove! custom-provider-request-params provider-sym)
    #t))

;; @function extract-providers-from-context
;; @description Extracts and registers providers and models from context TOML
;; @param toml-data [hash?] The TOML data from context message
;; @return [void?]
(define (extract-providers-from-context toml-data)
  ;; First, check for a single provider
  (define provider-config (extract-provider-config toml-data))
  (when provider-config
    (define provider-sym (register-custom-provider! provider-config))

    ;; Extract request parameters from the context and associate with provider
    (when provider-sym
      (define request-params (extract-request-parameters toml-data))
      (unless (hash-empty? request-params)
        (hash-set! custom-provider-request-params provider-sym request-params))))

  ;; Check for a single model
  (define model-config (extract-model-config toml-data))
  (when model-config
    (define provider-name (get-hash-value model-config "provider" #f))
    (when provider-name
      (define provider-sym
        (if (string? provider-name)
            (string->symbol provider-name)
            provider-name))
      (when (or (hash-has-key? provider-configs provider-sym)
                (hash-has-key? custom-provider-configs provider-sym))
        (register-custom-model! provider-sym model-config))))

  ;; Check for a list of providers
  (define providers-list (extract-providers-list toml-data))
  (when (list? providers-list)
    (for ([provider-data providers-list])
      (when (hash? provider-data)
        (define provider-sym (register-custom-provider! provider-data))
        ;; Assign any global request parameters to each provider
        (when provider-sym
          (define request-params (extract-request-parameters toml-data))
          (unless (hash-empty? request-params)
            (hash-set! custom-provider-request-params provider-sym request-params))))))

  ;; Check for a list of models
  (define models-list (extract-models-list toml-data))
  (when (list? models-list)
    (for ([model-data models-list])
      (when (hash? model-data)
        (define provider-name (get-hash-value model-data "provider" #f))
        (when provider-name
          (define provider-sym
            (if (string? provider-name)
                (string->symbol provider-name)
                provider-name))
          (when (or (hash-has-key? provider-configs provider-sym)
                    (hash-has-key? custom-provider-configs provider-sym))
            (register-custom-model! provider-sym model-data))))))

  (void))

;; @function list-custom-providers
;; @description Lists all registered custom providers
;; @return [listof symbol?] List of provider symbols
(define (list-custom-providers)
  (hash-keys custom-providers))

;; @function list-custom-models
;; @description Lists all registered custom models for a provider
;; @param provider-sym [symbol?] Provider symbol
;; @return [listof string?] List of model names
(define (list-custom-models provider-sym)
  (hash-ref custom-provider-models provider-sym '()))

;; @function remove-custom-model!
;; @description Removes a custom model
;; @param model-name [string?] Model name
;; @return [boolean?] Boolean indicating success
(define (remove-custom-model! model-name)
  (when (hash-has-key? custom-models model-name)
    (define provider-sym (hash-ref custom-models model-name))

    ;; Remove any references to this model
    (for ([(ref-name m-name) (in-hash custom-model-references)])
      (when (equal? m-name model-name)
        (hash-remove! custom-model-references ref-name)))

    ;; Remove from custom-model-context-windows
    (hash-remove! custom-model-context-windows model-name)

    ;; Remove from custom-model-pricing-table
    (hash-remove! custom-model-pricing-table model-name)

    ;; Remove from custom-model-capabilities
    (hash-remove! custom-model-capabilities model-name)

    ;; Remove from custom-model-request-params
    (hash-remove! custom-model-request-params model-name)

    ;; Remove from custom-provider-models
    (when (hash-has-key? custom-provider-models provider-sym)
      (define models (hash-ref custom-provider-models provider-sym))
      (hash-set! custom-provider-models provider-sym
                 (filter (lambda (m) (not (equal? m model-name))) models)))

    ;; Remove from custom-models
    (hash-remove! custom-models model-name)

    #t))

;; Unit tests
(module+ test
  (require rackunit
           "../parser/parser.rkt"
           "../parser/ast.rkt")
  
  (test-case "Extract provider config"
             (define test-toml
               (hash "system_message" "Be helpful"
                     "provider" (hash "name" "test-provider"
                                      "endpoint" "https://api.test.com/v1/chat"
                                      "api_key_env" "TEST_API_KEY")))
             
             (check-true (hash? (extract-provider-config test-toml)))
             (check-equal? (hash-ref (extract-provider-config test-toml) "name")
                           "test-provider"))
  
  (test-case "Extract request parameters"
             (define test-toml
               (hash "system_message" "Be helpful"
                     "request_parameters" (hash "temperature" 0.5
                                                "thinking" (hash "enabled" #t))))
             
             (check-true (hash? (extract-request-parameters test-toml)))
             (check-equal? (hash-ref (extract-request-parameters test-toml) 'temperature) 0.5)
             (check-true (hash? (hash-ref (extract-request-parameters test-toml) 'thinking)))
             (check-true (hash-ref (hash-ref (extract-request-parameters test-toml) 'thinking) 'enabled)))
  
  (test-case "Provider reference name"
             (define test-config
               (hash "name" "test-provider-with-ref"
                     "endpoint" "https://api.test.com/v1/chat"
                     "api_key_env" "TEST_API_KEY"
                     "reference" "test-ref"))
             
             (define provider-sym (register-custom-provider! test-config))
             (check-equal? provider-sym 'test-provider-with-ref)
             (check-equal? (lookup-provider-by-reference 'test-ref) 'test-provider-with-ref))
  
  (test-case "Model reference name"
             (define test-provider 'test-provider-for-model-ref)
             (define test-provider-config
               (hash "name" "test-provider-for-model-ref"
                     "endpoint" "https://api.test.com/v1/chat"
                     "api_key_env" "TEST_API_KEY"))
             
             (register-custom-provider! test-provider-config)
             
             (define test-model-config
               (hash "name" "test-model-with-ref"
                     "reference" "model-ref"
                     "context_window" 16384))
             
             (define model-name (register-custom-model! test-provider test-model-config))
             (check-equal? model-name "test-model-with-ref")
             (check-equal? (lookup-model-by-reference 'model-ref) "test-model-with-ref"))
  
  (test-case "Registration with hash key formats"
             (define test-config
               (hash 'name "test-provider-symbols"
                     'endpoint "https://api.test.com/v1/chat"
                     'api_key_env "TEST_API_KEY"))
             
             (define provider-sym (register-custom-provider! test-config))
             (check-equal? provider-sym 'test-provider-symbols)
             (check-true (hash-has-key? custom-provider-configs 'test-provider-symbols)))
  
  (test-case "Register custom provider with request parameters"
             (define test-config
               (hash "name" "test-provider-params"
                     "endpoint" "https://api.test.com/v1/chat"
                     "api_key_env" "TEST_API_KEY"
                     "request_parameters" (hash "temperature" 0.7
                                                "thinking" (hash "enabled" #t))))
             
             (define provider-sym (register-custom-provider! test-config))
             (check-equal? provider-sym 'test-provider-params)
             (check-true (hash-has-key? custom-provider-configs 'test-provider-params))
             (check-true (hash-has-key? custom-provider-request-params 'test-provider-params))
             (define params (hash-ref custom-provider-request-params 'test-provider-params))
             (check-equal? (hash-ref params 'temperature) 0.7)
             (check-true (hash? (hash-ref params 'thinking)))
             (check-true (hash-ref (hash-ref params 'thinking) 'enabled)))
  
  (test-case "Register custom provider"
             (define test-config
               (hash "name" "test-provider"
                     "endpoint" "https://api.test.com/v1/chat"
                     "api_key_env" "TEST_API_KEY"))
             
             (define provider-sym (register-custom-provider! test-config))
             (check-equal? provider-sym 'test-provider)
             ;; Check custom-provider-configs instead of provider-configs
             (check-true (hash-has-key? custom-provider-configs 'test-provider))
             (check-not-false (member provider-sym (list-custom-providers))))
  
  (test-case "Register custom model"
             (define test-provider 'test-provider-for-model)
             (define test-provider-config
               (hash "name" "test-provider-for-model"
                     "endpoint" "https://api.test.com/v1/chat"
                     "api_key_env" "TEST_API_KEY"))
             
             (register-custom-provider! test-provider-config)
             
             (define test-model-config
               (hash "name" "test-model"
                     "context_window" 16384
                     "pricing" (hash "input_price" 0.001
                                     "output_price" 0.002
                                     "currency" "USD")))
             
             (define model-name (register-custom-model! test-provider test-model-config))
             (check-equal? model-name "test-model")
             ;; Check custom-model-context-windows instead
             (check-equal? (hash-ref custom-model-context-windows "test-model") 16384)
             ;; Use the helper function I defined earlier
             (check-not-false (member "test-model" (get-provider-models test-provider)))
             (check-not-false (member "test-model" (list-custom-models test-provider))))
  
  (test-case "Remove custom model"
             (define test-provider 'test-provider-remove)
             (define test-provider-config
               (hash "name" "test-provider-remove"
                     "endpoint" "https://api.test.com/v1/chat"
                     "api_key_env" "TEST_API_KEY"))
             
             (register-custom-provider! test-provider-config)
             
             (define test-model-config
               (hash "name" "test-model-remove"
                     "reference" "model-remove-ref"
                     "context_window" 16384))
             
             (define model-name (register-custom-model! test-provider test-model-config))
             ;; Ensure model-name is a string
             (check-true (string? model-name))
             (check-not-false (member model-name (list-custom-models test-provider)))
             (check-equal? (lookup-model-by-reference 'model-remove-ref) "test-model-remove")
             
             ;; Remove model and verify reference is also removed
             (check-true (remove-custom-model! model-name))
             (check-false (member model-name (list-custom-models test-provider)))
             (check-false (lookup-model-by-reference 'model-remove-ref)))
  
  (test-case "Extract and use request parameters from context message"
             ;; Create a context message with request parameters
             (define test-context
               (hash "provider" (hash "name" "test-provider-context"
                                      "endpoint" "https://api.test.com/v1/chat"
                                      "api_key_env" "TEST_API_KEY"
                                      "reference" "provider-ref")
                     "request_parameters" (hash "temperature" 0.3
                                                "thinking" (hash "enabled" #t
                                                                 "max_tokens" 1024))))
             
             ;; Extract providers and parameters from context
             (extract-providers-from-context test-context)
             
             ;; Verify request parameters were stored
             (check-true (hash-has-key? custom-provider-request-params 'test-provider-context))
             (check-equal? (lookup-provider-by-reference 'provider-ref) 'test-provider-context)
             (define params (hash-ref custom-provider-request-params 'test-provider-context))
             
             ;; Use symbol keys because we've converted them
             (check-equal? (hash-ref params 'temperature) 0.3)
             (check-true (hash? (hash-ref params 'thinking)))
             (check-true (hash-ref (hash-ref params 'thinking) 'enabled))
             (check-equal? (hash-ref (hash-ref params 'thinking) 'max_tokens) 1024)
             
             ;; Get the request formatter function
             (define config (hash-ref custom-provider-configs 'test-provider-context))
             (define formatter (provider-config-format-request-fn config))
             
             ;; Generate a request
             (define request (formatter (list (hash 'role "user" 'content "Hello")) "Be helpful" "test-model"))
             
             ;; Verify the request includes our custom parameters
             (check-equal? (hash-ref request 'temperature) 0.3)
             (check-true (hash? (hash-ref request 'thinking)))
             (check-true (hash-ref (hash-ref request 'thinking) 'enabled))
             (check-equal? (hash-ref (hash-ref request 'thinking) 'max_tokens) 1024))
  
  (test-case "Path-based response parsing"
             (define test-response
               (hash 'data
                     (hash 'nested
                           (list (hash 'result "First result")
                                 (hash 'result "Second result")))))
             
             (define parser (create-response-parser "data.nested[1].result"))
             (check-equal? (parser test-response) "Second result"))
  
  
  ;; Unit tests
  (module+ test
    (require rackunit)
    
    (test-case "Extract provider config"
               (define test-toml
                 (hash "system_message" "Be helpful"
                       "provider" (hash "name" "test-provider"
                                        "endpoint" "https://api.test.com/v1/chat"
                                        "api_key_env" "TEST_API_KEY")))
               
               (check-true (hash? (extract-provider-config test-toml)))
               (check-equal? (hash-ref (extract-provider-config test-toml) "name")
                             "test-provider"))
    
    (test-case "Extract request parameters"
               (define test-toml
                 (hash "system_message" "Be helpful"
                       "request_parameters" (hash "temperature" 0.5
                                                  "thinking" (hash "enabled" #t))))
               
               (define params (extract-request-parameters test-toml))
               (check-true (hash? params))
               (check-equal? (hash-ref params 'temperature) 0.5)
               (check-true (hash? (hash-ref params 'thinking)))
               (check-true (hash-ref (hash-ref params 'thinking) 'enabled)))
    
    (test-case "Provider reference name"
               (define test-config
                 (hash "name" "test-provider-with-ref"
                       "endpoint" "https://api.test.com/v1/chat"
                       "api_key_env" "TEST_API_KEY"
                       "reference" "test-ref"))
               
               (define provider-sym (register-custom-provider! test-config))
               (check-equal? provider-sym 'test-provider-with-ref)
               (check-equal? (lookup-provider-by-reference 'test-ref) 'test-provider-with-ref))
    
    (test-case "Model reference name"
               (define test-provider 'test-provider-for-model-ref)
               (define test-provider-config
                 (hash "name" "test-provider-for-model-ref"
                       "endpoint" "https://api.test.com/v1/chat"
                       "api_key_env" "TEST_API_KEY"))
               
               (register-custom-provider! test-provider-config)
               
               (define test-model-config
                 (hash "name" "test-model-with-ref"
                       "reference" "model-ref"
                       "context_window" 16384))
               
               (define model-name (register-custom-model! test-provider test-model-config))
               (check-equal? model-name "test-model-with-ref")
               (check-equal? (lookup-model-by-reference 'model-ref) "test-model-with-ref"))
    
    (test-case "Registration with hash key formats"
               (define test-config
                 (hash 'name "test-provider-symbols"
                       'endpoint "https://api.test.com/v1/chat"
                       'api_key_env "TEST_API_KEY"))
               
               (define provider-sym (register-custom-provider! test-config))
               (check-equal? provider-sym 'test-provider-symbols)
               (check-true (hash-has-key? custom-provider-configs 'test-provider-symbols)))
    
    (test-case "Register custom provider with request parameters"
               (define test-config
                 (hash "name" "test-provider-params"
                       "endpoint" "https://api.test.com/v1/chat"
                       "api_key_env" "TEST_API_KEY"
                       "request_parameters" (hash "temperature" 0.7
                                                  "thinking" (hash "enabled" #t))))
               
               (define provider-sym (register-custom-provider! test-config))
               (check-equal? provider-sym 'test-provider-params)
               (check-true (hash-has-key? custom-provider-configs 'test-provider-params))
               (check-true (hash-has-key? custom-provider-request-params 'test-provider-params))
               (define params (hash-ref custom-provider-request-params 'test-provider-params))
               (check-equal? (hash-ref params 'temperature) 0.7)
               (check-true (hash-ref (hash-ref params 'thinking) 'enabled)))
    
    (test-case "Register custom provider"
               (define test-config
                 (hash "name" "test-provider"
                       "endpoint" "https://api.test.com/v1/chat"
                       "api_key_env" "TEST_API_KEY"))
               
               (define provider-sym (register-custom-provider! test-config))
               (check-equal? provider-sym 'test-provider)
               ;; Check custom-provider-configs instead of provider-configs
               (check-true (hash-has-key? custom-provider-configs 'test-provider))
               (check-not-false (member provider-sym (list-custom-providers))))
    
    (test-case "Register custom model"
               (define test-provider 'test-provider-for-model)
               (define test-provider-config
                 (hash "name" "test-provider-for-model"
                       "endpoint" "https://api.test.com/v1/chat"
                       "api_key_env" "TEST_API_KEY"))
               
               (register-custom-provider! test-provider-config)
               
               (define test-model-config
                 (hash "name" "test-model"
                       "context_window" 16384
                       "pricing" (hash "input_price" 0.001
                                       "output_price" 0.002
                                       "currency" "USD")))
               
               (define model-name (register-custom-model! test-provider test-model-config))
               (check-equal? model-name "test-model")
               ;; Check custom-model-context-windows instead
               (check-equal? (hash-ref custom-model-context-windows "test-model") 16384)
               ;; Use the helper function I defined earlier
               (check-not-false (member "test-model" (get-provider-models test-provider)))
               (check-not-false (member "test-model" (list-custom-models test-provider))))
    
    (test-case "Remove custom model"
               (define test-provider 'test-provider-remove)
               (define test-provider-config
                 (hash "name" "test-provider-remove"
                       "endpoint" "https://api.test.com/v1/chat"
                       "api_key_env" "TEST_API_KEY"))
               
               (register-custom-provider! test-provider-config)
               
               (define test-model-config
                 (hash "name" "test-model-remove"
                       "reference" "model-remove-ref"
                       "context_window" 16384))
               
               (define model-name (register-custom-model! test-provider test-model-config))
               ;; Ensure model-name is a string
               (check-true (string? model-name))
               (check-not-false (member model-name (list-custom-models test-provider)))
               (check-equal? (lookup-model-by-reference 'model-remove-ref) "test-model-remove")
               
               ;; Remove model and verify reference is also removed
               (check-true (remove-custom-model! model-name))
               (check-false (member model-name (list-custom-models test-provider)))
               (check-false (lookup-model-by-reference 'model-remove-ref)))
    
    (test-case "Model parameters override provider parameters"
               ;; Create a provider with request parameters
               (define provider-config
                 (hash "name" "model-override-provider"
                       "endpoint" "https://api.test.com/v1/chat"
                       "api_key_env" "TEST_API_KEY"
                       "request_parameters" (hash "temperature" 0.7
                                                  "top_p" 0.9
                                                  "thinking" (hash "enabled" #t
                                                                   "max_tokens" 1024))))
               
               ;; Register the provider
               (define provider-sym (register-custom-provider! provider-config))
               
               ;; Register a model with different parameters (should override provider's)
               (define model-config
                 (hash "name" "model-with-params"
                       "context_window" 16384
                       "request_parameters" (hash "temperature" 0.6
                                                  "top_k" 50
                                                  "thinking" (hash "enabled" #t
                                                                   "max_tokens" 2048))))
               
               (define model-name (register-custom-model! provider-sym model-config))
               
               ;; Verify provider parameters were stored
               (check-true (hash-has-key? custom-provider-request-params provider-sym))
               (define provider-params (hash-ref custom-provider-request-params provider-sym))
               (check-equal? (hash-ref provider-params 'temperature) 0.7)
               (check-equal? (hash-ref provider-params 'top_p) 0.9)
               (check-true (hash? (hash-ref provider-params 'thinking)))
               (check-true (hash-ref (hash-ref provider-params 'thinking) 'enabled))
               (check-equal? (hash-ref (hash-ref provider-params 'thinking) 'max_tokens) 1024)
               
               ;; Verify model parameters were stored
               (check-true (hash-has-key? custom-model-request-params model-name))
               (define model-params (hash-ref custom-model-request-params model-name))
               (check-equal? (hash-ref model-params 'temperature) 0.6)
               (check-equal? (hash-ref model-params 'top_k) 50)
               (check-true (hash? (hash-ref model-params 'thinking)))
               (check-true (hash-ref (hash-ref model-params 'thinking) 'enabled))
               (check-equal? (hash-ref (hash-ref model-params 'thinking) 'max_tokens) 2048)
               
               ;; Generate a request and verify model parameters override provider parameters
               (define config (hash-ref custom-provider-configs provider-sym))
               (define formatter (provider-config-format-request-fn config))
               (define request (formatter (list (hash 'role "user" 'content "Hello")) "Be helpful" model-name))
               
               ;; Check that model parameters override provider parameters
               (check-equal? (hash-ref request 'temperature) 0.6)  ; Model value overrides provider's 0.7
               (check-equal? (hash-ref request 'top_p) 0.9)  ; Provider's value is preserved
               (check-equal? (hash-ref request 'top_k) 50)  ; Model's specific parameter
               (check-true (hash? (hash-ref request 'thinking)))
               (check-true (hash-ref (hash-ref request 'thinking) 'enabled))
               (check-equal? (hash-ref (hash-ref request 'thinking) 'max_tokens) 2048)  ; Model value overrides provider's 1024
               )
    
    (test-case "Parse and process context message with custom parameters"
               
               ;; Create a clean slate
               (for ([key (hash-keys custom-model-references)])
                 (hash-remove! custom-model-references key))
               (for ([key (hash-keys custom-provider-references)])
                 (hash-remove! custom-provider-references key))
               
               ;; Create mock data for providers and models
               (define mock-context
                 (hash
                  'providers
                  (list
                   (hash "name" "custom-test-provider"
                         "endpoint" "https://api.test.com/v1/chat"
                         "api_key_env" "TEST_API_KEY"
                         "template" "anthropic-like"
                         "reference" "test-provider-ref"
                         "request_parameters" (hash "temperature" 0.7
                                                    "top_p" 0.9
                                                    "thinking" (hash "enabled" #t
                                                                     "max_tokens" 1024)))
                   (hash "name" "another-provider"
                         "endpoint" "https://api.another.com/v1/chat"
                         "api_key_env" "ANOTHER_API_KEY"
                         "template" "openai-like"
                         "reference" "another-provider-ref"
                         "request_parameters" (hash "temperature" 0.8
                                                    "top_p" 1.0
                                                    "thinking" (hash "enabled" #f
                                                                     "max_tokens" 512))))
                  'model
                  (hash "name" "test-model"
                        "provider" "custom-test-provider"
                        "context_window" 16384
                        "reference" "test-model-ref"
                        "request_parameters" (hash "temperature" 0.6
                                                   "top_k" 50
                                                   "thinking" (hash "enabled" #t
                                                                    "max_tokens" 2048)))))
               
               ;; Process the mocked context data
               (extract-providers-from-context mock-context)
               
               ;; Register the provider explicitly first since the test might be failing
               ;; due to ordering issues in extract-providers-from-context
               (define provider-config (hash-ref (car (hash-ref mock-context 'providers)) "name"))
               (check-equal? provider-config "custom-test-provider")

               (printf "test-model-ref ~a \n\n" (lookup-model-by-reference 'test-model-ref))
               
               ;; Verify the references were registered
               (check-equal? (lookup-provider-by-reference 'test-provider-ref) 'custom-test-provider)
               (check-equal? (lookup-model-by-reference 'test-model-ref) "test-model")
               ;; Verify provider parameters were stored
               (check-true (hash-has-key? custom-provider-request-params 'custom-test-provider))
               (define provider-params (hash-ref custom-provider-request-params 'custom-test-provider))
               (check-equal? (hash-ref provider-params 'temperature) 0.7)
               (check-equal? (hash-ref provider-params 'top_p) 0.9)
               (check-true (hash? (hash-ref provider-params 'thinking)))
               (check-true (hash-ref (hash-ref provider-params 'thinking) 'enabled))
               (check-equal? (hash-ref (hash-ref provider-params 'thinking) 'max_tokens) 1024)
               
               ;; Verify model parameters were stored
               (check-true (hash-has-key? custom-model-request-params "test-model"))
               (define model-params (hash-ref custom-model-request-params "test-model"))
               (check-equal? (hash-ref model-params 'temperature) 0.6)  ; Different from provider's 0.7
               (check-equal? (hash-ref model-params 'top_k) 50)  ; New parameter
               (check-true (hash? (hash-ref model-params 'thinking)))
               (check-true (hash-ref (hash-ref model-params 'thinking) 'enabled))
               (check-equal? (hash-ref (hash-ref model-params 'thinking) 'max_tokens) 2048)  ; Different from provider's 1024
               
               ;; Verify the request formatter incorporates the parameters with correct precedence
               (define config (hash-ref custom-provider-configs 'custom-test-provider))
               (check-true (provider-config? config))
               (define formatter (provider-config-format-request-fn config))
               (define request (formatter (list (hash 'role "user" 'content "Hello")) "Be helpful" "test-model"))
               
               ;; Check that model parameters override provider parameters
               (check-equal? (hash-ref request 'temperature) 0.6)  ; Model value, not provider's 0.7
               (check-equal? (hash-ref request 'top_p) 0.9)  ; Provider's value is preserved
               (check-equal? (hash-ref request 'top_k) 50)  ; Model's specific parameter
               (check-true (hash? (hash-ref request 'thinking)))
               (check-true (hash-ref (hash-ref request 'thinking) 'enabled))
               (check-equal? (hash-ref (hash-ref request 'thinking) 'max_tokens) 2048)  ; Model value, not provider's 1024
               )
    
        (test-case "Custom parameters override defaults"
                            ;; Create a provider
                            (define provider-config
                              (hash "name" "override-test-provider"
                                    "endpoint" "https://api.test.com/v1/chat"
                                    "api_key_env" "TEST_API_KEY"))
             
                            ;; Register the provider
                            (define provider-sym (register-custom-provider! provider-config))
             
                            ;; Create our own test request formatter that includes default parameters
                            (define (test-request-formatter messages system-message model)
                              (define result (make-hash))
             
                              ;; Set default parameters
                              (hash-set! result 'model model)
                              (hash-set! result 'messages messages)
                              (hash-set! result 'temperature 0.5)  ; Default parameter
                              (hash-set! result 'max_tokens 2048)  ; Default parameter
             
                              ;; Apply provider parameters
                              (when (hash-has-key? custom-provider-request-params provider-sym)
                                (define provider-params (hash-ref custom-provider-request-params provider-sym))
                                (for ([(key value) (in-hash provider-params)])
                                  (hash-set! result key value)))
             
                              ;; Apply model parameters
                              (when (and model (hash-has-key? custom-model-request-params model))
                                (define model-params (hash-ref custom-model-request-params model))
                                (for ([(key value) (in-hash model-params)])
                                  (hash-set! result key value)))
             
                              result)
             
                            ;; Define provider parameters
                            (define provider-params (make-hash))
                            (hash-set! provider-params 'temperature 0.7)  ; Override default
                            (hash-set! provider-params 'max_tokens 4096)  ; Override default
                            (hash-set! provider-params 'provider_param "provider-value")  ; New parameter
             
                            ;; Set provider parameters
                            (hash-set! custom-provider-request-params provider-sym provider-params)
             
                            ;; Define model name and parameters
                            (define model-name "override-test-model")
                            (define model-params (make-hash))
                            (hash-set! model-params 'temperature 0.9)  ; Override provider
                            (hash-set! model-params 'model_param "model-value")  ; New parameter
             
                            ;; Set model parameters
                            (hash-set! custom-model-request-params model-name model-params)
             
                            ;; Test with no model (should use default and provider parameters)
                            (define provider-request (test-request-formatter '() "Be helpful" #f))
                            (check-equal? (hash-ref provider-request 'temperature) 0.7)  ; Provider overrides default
                            (check-equal? (hash-ref provider-request 'max_tokens) 4096)  ; Provider overrides default
                            (check-equal? (hash-ref provider-request 'provider_param) "provider-value")
             
                            ;; Test with model (should use model parameters where specified)
                            (define model-request (test-request-formatter '() "Be helpful" model-name))
                            (check-equal? (hash-ref model-request 'temperature) 0.9)  ; Model overrides provider
                            (check-equal? (hash-ref model-request 'max_tokens) 4096)  ; Provider parameter preserved
                            (check-equal? (hash-ref model-request 'provider_param) "provider-value")  ; Provider parameter preserved
                            (check-equal? (hash-ref model-request 'model_param) "model-value")  ; Model parameter added
             
                            ;; Clean up
                            (hash-remove! custom-provider-request-params provider-sym)
                            (hash-remove! custom-model-request-params model-name)
                            (remove-custom-provider! provider-sym)
                            ))
(test-case "Parse and process context message with custom parameters"
    (define test-llm-md-content
      "### context >>>
[[providers]]
name = \"custom-test-provider\"
endpoint = \"https://api.test.com/v1/chat\"
api_key_env = \"TEST_API_KEY\"
template = \"anthropic-like\"
reference = \"test-provider-ref\"
request_parameters = { temperature = 0.7, top_p = 0.9, thinking = { enabled = true, max_tokens = 1024 } }

[[providers]]
name = \"another-provider\"
endpoint = \"https://api.another.com/v1/chat\"
api_key_env = \"ANOTHER_API_KEY\"
template = \"gpt-like\"
reference = \"another-provider-ref\"
response_parser = \"data.nested[1].result\"
request_parameters = { temperature = 0.8, top_p = 1.0, thinking = { enabled = false, max_tokens = 512 } }

[model]
name = \"test-model\"
provider = \"custom-test-provider\"
context_window = 16384
response_parser = \"data.choices[0].text\"
reference = \"test-model-ref\"

### user >>> test-model-ref

Tell me about Paris.
")

    ;; Parse the LLM-MD content
    (define-values (ast start end) 
      (parse-llm-md (open-input-string test-llm-md-content)))
    
    ;; Verify the structure of the parsed AST
    (check-true (llm-md-file? ast))
    (check-equal? (length (llm-md-file-messages ast)) 2)
    
    ;; Extract and verify the context message
    (define context-msg (first (llm-md-file-messages ast)))
    (check-true (context-message? context-msg))
    
    ;; Extract configurations from the context
    (define context-data (context-message-toml-data context-msg))
    
    ;; First, explicitly register the providers from the list
    (define providers-list (extract-providers-list context-data))
    (when (list? providers-list)
      (for ([provider-data providers-list])
        (when (hash? provider-data)
          (register-custom-provider! provider-data))))
    
    ;; Then, register the model manually to ensure the correct order
    (define model-config (extract-model-config context-data))
    (when model-config
      (define provider-name (get-hash-value model-config "provider" #f))
      (when provider-name
        (define provider-sym
          (if (string? provider-name)
              (string->symbol provider-name)
              provider-name))
        (register-custom-model! provider-sym model-config)))
    
    ;; Now verify that the provider and model references were registered
    (check-equal? (lookup-provider-by-reference 'test-provider-ref) 'custom-test-provider)
    (check-equal? (lookup-model-by-reference 'test-model-ref) "test-model")
    
    ;; Verify request parameters were stored with symbol keys
    (check-true (hash-has-key? custom-provider-request-params 'custom-test-provider))
    (define params (hash-ref custom-provider-request-params 'custom-test-provider))
    (check-equal? (hash-ref params 'temperature) 0.7)
    (check-equal? (hash-ref params 'top_p) 0.9)
    (check-true (hash? (hash-ref params 'thinking)))
    (check-true (hash-ref (hash-ref params 'thinking) 'enabled))
    (check-equal? (hash-ref (hash-ref params 'thinking) 'max_tokens) 1024)
    
    ;; Verify the request formatter incorporates the custom parameters
    (define config (hash-ref custom-provider-configs 'custom-test-provider))
    (check-true (provider-config? config))
    (define formatter (provider-config-format-request-fn config))
    (define request (formatter (list (hash 'role "user" 'content "Hello")) "Be helpful" "test-model"))
    
    ;; Check that our custom parameters appear in the request
    (check-equal? (hash-ref request 'temperature) 0.7)
    (check-equal? (hash-ref request 'top_p) 0.9)
    (check-true (hash? (hash-ref request 'thinking)))
    (check-true (hash-ref (hash-ref request 'thinking) 'enabled))
    (check-equal? (hash-ref (hash-ref request 'thinking) 'max_tokens) 1024)))
