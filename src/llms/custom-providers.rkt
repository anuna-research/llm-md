#lang racket

;; @title Custom LLM Provider Configuration
;; @description Enables dynamic registration of user-defined LLM providers and models
;; @author Anuna Research

(require "types.rkt"         ; For provider-config and other type definitions
         "providers.rkt"     ; For provider-configs hash table
         "models.rkt"        ; For model-related data structures
         "utils.rkt"         ; For URN parsing
         racket/contract
         racket/string
         "../interpreter/utils.rkt") ; For error handling and logging

(provide
 (contract-out
  [register-custom-provider! (-> hash? (or/c symbol? #f))]
  [register-custom-model! (-> symbol? hash? (or/c string? #f))]
  [extract-provider-config (-> hash? (or/c hash? #f))]
  [extract-model-config (-> hash? (or/c hash? #f))]
  [extract-providers-from-context (-> hash? void?)]
  [list-custom-providers (-> (listof symbol?))]
  [list-custom-models (-> symbol? (listof string?))]
  [remove-custom-provider! (-> symbol? boolean?)]
  [remove-custom-model! (-> string? boolean?)]))



;; Define overlay structures for the immutable ones from providers.rkt
(define custom-providers (make-hash))
(define custom-models (make-hash))
(define custom-provider-configs (make-hash))
(define custom-provider-models (make-hash))
(define custom-model-context-windows (make-hash))
(define custom-model-pricing-table (make-hash))
(define custom-model-capabilities (make-hash))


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

;; @function get-request-format-fn
;; @description Gets a request formatting function based on TOML configuration
;; @param toml-data [hash?] Provider TOML configuration
;; @return [procedure?] Request formatting function
(define (get-request-format-fn config-hash)
  (define template (get-template config-hash))
  (if (and template (hash-has-key? template 'request-format-fn))
      (hash-ref template 'request-format-fn)
      default-request-format-fn))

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

        ;; Register in our custom hash rather than the immutable one
        (hash-set! custom-provider-configs provider-sym config)

        ;; Track custom provider
        (hash-set! custom-providers provider-sym #t)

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
            [context-window (get-hash-value config-hash "context_window" 8192)])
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

    ;; Remove from custom hashes
    (hash-remove! custom-provider-configs provider-sym)
    (hash-remove! custom-provider-models provider-sym)
    (hash-remove! custom-providers provider-sym)
    #t))

;; @function extract-providers-from-context
;; @description Extracts and registers providers and models from context TOML
;; @param toml-data [hash?] The TOML data from context message
;; @return [void?]
(define (extract-providers-from-context toml-data)
  ;; First, check for a single provider
  (define provider-config (extract-provider-config toml-data))
  (when provider-config
    (register-custom-provider! provider-config))

  ;; Check for a single model
  (define model-config (extract-model-config toml-data))
  (when model-config
    (define provider-name (get-hash-value model-config "provider" #f))
    (when provider-name
      (define provider-sym
        (if (string? provider-name)
            (string->symbol provider-name)
            provider-name))
      (when (hash-has-key? provider-configs provider-sym)
        (register-custom-model! provider-sym model-config))))

  ;; Check for a list of providers
  (define providers-list (extract-providers-list toml-data))
  (when (list? providers-list)
    (for ([provider-data providers-list])
      (when (hash? provider-data)
        (register-custom-provider! provider-data))))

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
          (when (hash-has-key? provider-configs provider-sym)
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

    ;; Remove from custom-model-context-windows
    (hash-remove! custom-model-context-windows model-name)

    ;; Remove from custom-model-pricing-table
    (hash-remove! custom-model-pricing-table model-name)

    ;; Remove from custom-model-capabilities
    (hash-remove! custom-model-capabilities model-name)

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

  (test-case "Registration with hash key formats"
             (define test-config
               (hash 'name "test-provider-symbols"
                     'endpoint "https://api.test.com/v1/chat"
                     'api_key_env "TEST_API_KEY"))

             (define provider-sym (register-custom-provider! test-config))
             (check-equal? provider-sym 'test-provider-symbols)
             (check-true (hash-has-key? custom-provider-configs 'test-provider-symbols)))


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
                   "context_window" 16384))

           (define model-name (register-custom-model! test-provider test-model-config))
           ;; Ensure model-name is a string
           (check-true (string? model-name))
           (check-not-false (member model-name (list-custom-models test-provider)))

           ;; Pass the string directly, not wrapped in a list
           (check-true (remove-custom-model! model-name))
           (check-false (member model-name (list-custom-models test-provider))))

  (test-case "Path-based response parsing"
             (define test-response
               (hash 'data
                     (hash 'nested
                           (list (hash 'result "First result")
                                 (hash 'result "Second result")))))

             (define parser (create-response-parser "data.nested[1].result"))
             (check-equal? (parser test-response) "Second result")))
