#lang racket

;; @title Enhanced LLM API Client
;; @description Extended API with streaming support and improved error handling
;; @author Anuna Research
;; @version 0.1.0

(require json
         net/url
         net/http-client
         racket/contract
         racket/match
         racket/port
         racket/string
         racket/pretty
         racket/exn
         racket/async-channel
         "../logging.rkt"
         "providers.rkt"
         "enhanced-providers.rkt"
         "custom-providers.rkt"
         "types.rkt"
         "models.rkt"
         "utils.rkt"
         "environmental-cost.rkt")
(define current-send-prompt-proc (make-parameter #f))

;; Parameter to hold the last cost metadata for the current request
(define current-cost-metadata (make-parameter #f))

;; Parameter to hold cumulative session cost
(define cumulative-session-cost (make-parameter 0.0))

(provide (contract-out (struct conversation ([messages (listof hash?)] [system-message string?]))
                       [make-conversation (-> (listof hash?) string? conversation?)]
                       [current-send-prompt-proc (parameter/c (or/c #f procedure?))]
                       [current-cost-metadata (parameter/c (or/c #f hash?))]
                       [cumulative-session-cost (parameter/c number?)]
                       [send-prompt
                        (->* ((or/c symbol? llm-urn?) conversation?)
                             (#:model string?
                                      #:streaming? boolean?
                                      #:temperature (or/c #f (real-in 0 1))
                                      #:max-tokens (or/c #f exact-positive-integer?)
                                      #:custom-params (or/c #f hash?))
                             (or/c string? async-channel?))]
                       [send-prompt/stream
                        (->* ((or/c symbol? llm-urn?) conversation?)
                             (#:model string?
                                      #:temperature (or/c #f (real-in 0 1))
                                      #:max-tokens (or/c #f exact-positive-integer?)
                                      #:custom-params (or/c #f hash?))
                             async-channel?)]
                       [format-provider-error (-> symbol? any/c provider-error?)]
                       [parse-streaming-response (-> input-port? symbol? async-channel? void?)]
                       [content->string (-> any/c string?)]))

;; @struct conversation
;; @description Represents a conversation with an LLM
;; @field messages List of message hashes with role and content
;; @field system-message System prompt for the conversation
(struct conversation (messages system-message) #:transparent)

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

;; @function make-conversation
;; @description Creates a conversation struct with validation
;; @param messages List of message hashes
;; @param system-message System prompt string
;; @return conversation struct
;; @example (make-conversation (list (hash 'role "user" 'content "Hi")) "Be helpful")
(define/contract (make-conversation messages system-message)
  (-> (listof hash?) string? conversation?)
  (with-handlers ([exn:fail? (lambda (e)
                               (log-error "Error in make-conversation: ~a\nStacktrace:\n~a"
                                          (exn-message e)
                                          (exn->string e)))])
    ;; Validate message format
    (for ([msg messages])
      (unless (and (hash-has-key? msg 'role) (hash-has-key? msg 'content))
        (raise-argument-error 'make-conversation "message hash with 'role and 'content keys" msg)))

    (conversation messages system-message)))

;; @function format-provider-error
;; @description Formats provider-specific error responses to standard error objects
;; @param provider The provider symbol
;; @param error-data The error data from the provider
;; @return A standardized provider-error struct
(define/contract (format-provider-error provider error-data)
  (-> symbol? any/c provider-error?)
  (case provider
    [(anthropic)
     (define error-type (hash-ref error-data 'type "api_error"))
     (define error-message (hash-ref error-data 'message "Unknown error"))
     (define mapped-type
       (hash-ref (hash "rate_limit_error"
                       'rate-limit-error
                       "authentication_error"
                       'authentication-error
                       "invalid_request_error"
                       'validation-error
                       "context_length_exceeded"
                       'context-length-error)
                 error-type
                 'api-error))
     (provider-error mapped-type error-message error-data)]

    [(openai)
     (define error (hash-ref error-data 'error (hash)))
     (define error-type (hash-ref error 'type "server_error"))
     (define error-message (hash-ref error 'message "Unknown error"))
     (define mapped-type
       (hash-ref (hash "invalid_request_error"
                       'validation-error
                       "authentication_error"
                       'authentication-error
                       "rate_limit_exceeded"
                       'rate-limit-error
                       "context_length_exceeded"
                       'context-length-error)
                 error-type
                 'api-error))
     (provider-error mapped-type error-message error)]

    [else
     (provider-error 'api-error
                     (format "API Error: ~a" error-data)
                     (if (hash? error-data)
                         error-data
                         (hash 'raw error-data)))]))

;; @function parse-streaming-response
;; @description Processes a streaming response and sends chunks to a channel
;; @param in Input port with the streaming response
;; @param provider The provider symbol
;; @param out-channel Channel to send parsed chunks to
;; @return void
(define/contract (parse-streaming-response in provider out-channel)
  (-> input-port? symbol? async-channel? void?)
  (define buffer (make-bytes 1024))
  (define current-event "")

  ;; Select the appropriate parser based on provider
  (define (parse-event event)
    (case provider
      [(anthropic)
       (cond
         [(regexp-match #rx"^data: (.+)$" event)
          =>
          (λ (m)
            (with-handlers ([exn:fail? (λ (e) #f)])
              (define data (string->jsexpr (second m)))
              (and (hash? data)
                   (hash-ref data 'type #f)
                   (equal? (hash-ref data 'type) "content_block_delta")
                   (hash-ref data 'delta #f)
                   (hash-ref (hash-ref data 'delta) 'text #f))))]
         [else #f])]

      [(openai)
       (cond
         [(regexp-match #rx"^data: (.+)$" event)
          =>
          (λ (m)
            (with-handlers ([exn:fail? (λ (e) #f)])
              (define data (string->jsexpr (second m)))
              (and (hash? data)
                   (hash-ref data 'choices #f)
                   (pair? (hash-ref data 'choices))
                   (hash-ref (car (hash-ref data 'choices)) 'delta #f)
                   (hash-ref (hash-ref (car (hash-ref data 'choices)) 'delta) 'content #f))))]
         [else #f])]

      [else
       (cond
         [(regexp-match #rx"^data: (.+)$" event)
          =>
          (λ (m) (second m))]
         [else #f])]))

  (let loop ()
    (define bytes-read (read-bytes-avail! buffer in))

    (when (and (real? bytes-read) (positive? bytes-read))
      (define chunk (bytes->string/utf-8 (subbytes buffer 0 bytes-read)))
      (define lines (string-split chunk "\n"))

      (for ([line lines])
        (set! current-event (string-append current-event line))

        (when (string=? line "")
          (define content (parse-event current-event))
          (when content
            (async-channel-put out-channel content))
          (set! current-event "")))

      (loop))

    ;; End of stream, close channel
    (async-channel-put out-channel eof)))

;; @function send-prompt
;; @description Sends a prompt to an LLM provider with enhanced error handling
;; @param provider-or-urn Provider symbol or LLM URN
;; @param conv Conversation struct
;; @param model Optional model override string
;; @param streaming? Whether to use streaming mode if supported
;; @param temperature Temperature parameter (0-1)
;; @param max-tokens Maximum tokens to generate
;; @param batch? Whether to use batch processing
;; @param custom-params Additional custom parameters (hash)
;; @return Provider response (string or async-channel)
(define/contract (send-prompt provider-or-urn
                              conv
                              #:model [model #f]
                              #:streaming? [streaming? #f]
                              #:temperature [temperature #f]
                              #:max-tokens [max-tokens #f]
                              #:batch? [batch? #f]
                              #:custom-params [custom-params #f])
  (->* ((or/c symbol? llm-urn?) conversation?)
       (#:model string?
                #:streaming? boolean?
                #:temperature (or/c #f (real-in 0 1))
                #:max-tokens (or/c #f exact-positive-integer?)
                #:batch? boolean?
                #:custom-params (or/c #f hash?))
       (or/c string? async-channel?))

  ;; Extract model parameters before proceeding
  (define-values (provider-sym model-name)
    (if (llm-urn? provider-or-urn)
        (values (llm-urn-provider provider-or-urn) (or model (llm-urn-model provider-or-urn)))
        (values provider-or-urn model)))

  (define effective-model
    (or model
        (if (llm-urn? provider-or-urn)
            (llm-urn-model provider-or-urn)
            #f)))

  ;; Get model parameters and merge with provided parameters
  (define model-params (and effective-model (get-model-parameters effective-model)))

  ;; Merge all custom parameters
  (define all-custom-params
    (let ([base-params (or custom-params (make-hash))]
          [model-custom-params (if (and model-params (hash? model-params))
                                   (filter-map (λ (key)
                                                 (if (member key '(temperature max_tokens batch))
                                                     #f ; Skip these as they're handled separately
                                                     (cons key (hash-ref model-params key))))
                                               (hash-keys model-params))
                                   '())])
      (for ([pair model-custom-params])
        (unless (hash-has-key? base-params (car pair))
          (hash-set! base-params (car pair) (cdr pair))))
      base-params))

  ;; Check for thinking parameter to handle Anthropic constraints
  (define thinking-enabled?
    (and (hash-has-key? all-custom-params 'thinking)
         (hash? (hash-ref all-custom-params 'thinking))
         (hash-ref (hash-ref all-custom-params 'thinking) 'enabled #f)))

  (define final-temperature
    (cond
      ;; For Anthropic with thinking enabled, temperature must be 1 if set
      [(and (eq? provider-sym 'anthropic) thinking-enabled? temperature)
       (if (= temperature 1.0)
           1.0
           (begin
             (log-warning
              "Anthropic with thinking enabled requires temperature=1, but ~a was provided. Using 1.0"
              temperature)
             1.0))]
      ;; For Anthropic with thinking enabled but no explicit temperature, use 1.0
      [(and (eq? provider-sym 'anthropic) thinking-enabled?) 1.0]
      ;; For Anthropic without thinking, don't set temperature to avoid API errors
      [(eq? provider-sym 'anthropic) #f]
      ;; For other providers, use provided or default temperature
      [else (or temperature (and model-params (hash-ref model-params 'temperature 0.8)))]))

  (define final-max-tokens
    (or max-tokens
        (and model-params (hash-ref model-params 'max_tokens 4000))
        4000)) ;; Always provide a sensible default

  ;; Determine if batch processing should be used
  (define final-batch?
    (or batch?
        (and model-params (hash-ref model-params 'batch #f))
        #f)) ;; Default to no batch processing

  ;; Check if we're in a test environment with a mocked send-prompt function
  (define send-prompt-fn
    (if (parameter? current-send-prompt-proc)
        (current-send-prompt-proc)
        #f))

  ;; If we have a mock function, use it and return early
  (if send-prompt-fn
      (send-prompt-fn provider-or-urn
                      conv
                      #:model model
                      #:streaming? streaming?
                      #:temperature final-temperature
                      #:max-tokens final-max-tokens)

      ;; Otherwise, proceed with normal implementation
      (with-handlers ([exn:fail?
                       (λ (e)
                         (define provider-name-for-error
                           (if (llm-urn? provider-or-urn)
                               (llm-urn-provider provider-or-urn)
                               provider-or-urn))
                         (define model-name-for-error
                           (or model
                               (if (llm-urn? provider-or-urn)
                                   (llm-urn-model provider-or-urn)
                                   #f)
                               "default"))
                         (define error-msg-detail (exn->string e))
                         (log-error "send-prompt failed for provider ~s model ~s: ~a"
                                    provider-name-for-error
                                    model-name-for-error
                                    error-msg-detail)
                         ;; Return a descriptive error string to satisfy the contract
                         (format "ERROR: LLM call failed for provider ~a model ~a. Details: ~a"
                                 provider-name-for-error
                                 model-name-for-error
                                 (exn-message e)))])

        (log-debug "Send prompt initiated")

        ;; Get provider info
        (define-values (provider model-name)
          (if (llm-urn? provider-or-urn)
              (values (llm-urn-provider provider-or-urn) (or model (llm-urn-model provider-or-urn)))
              (values provider-or-urn model)))

        ;; Get the effective model
        (define effective-model
          (or model (and (llm-urn? provider-or-urn) (llm-urn-model provider-or-urn))))

        ;; Get the provider config, passing the model so parameters can be included
        (define config (get-enhanced-provider-config provider-or-urn effective-model))

        (log-debug "send-prompt received model: ~a" model-name)

        ;; Check if streaming is requested but not supported
        (when (and streaming? (not (provider-config-supports-streaming? config)))
          (raise-user-error 'send-prompt "Provider ~a does not support streaming responses" provider))

        ;; Validate provider and model
        (define urn (llm-urn provider (or model-name "")))
        (unless (validate-urn urn)
          (raise-user-error 'send-prompt
                            "Invalid provider or model: ~a/~a"
                            provider
                            (or model-name "")))

        ;; Get API key from environment
        (define api-key-env (provider-config-api-key-env config))
        (define api-key (getenv api-key-env))

        (unless api-key
          (log-error "Environment variable ~a is not set – aborting request." api-key-env)
          (raise-user-error 'send-prompt "API key not found in environment: ~a" api-key-env))

        ; Format request data
        (define request-fn (provider-config-format-request-fn config))
        (define messages (conversation-messages conv))
        (define system-message (conversation-system-message conv))

        ;; Get the original request data with custom parameters
        (define original-request-data (request-fn messages system-message (or model-name "")))

        (log-debug "Model after request formatting: ~a" (hash-ref original-request-data 'model))

        ;; Ensure we have a mutable hash to work with
        (define request-data (make-hash (hash->list original-request-data)))

        ;; Check if this is a reasoning model that doesn't support temperature
        (define is-reasoning-model?
          (and effective-model
               (or (string-prefix? effective-model "gpt-5")
                   (string-prefix? effective-model "o1")
                   (string-prefix? effective-model "o3")
                   (string-prefix? effective-model "o4"))))

        ;; Apply explicit parameters if provided, overriding model defaults
        (when (and final-temperature (not is-reasoning-model?))
          (log-debug "Setting temperature from parameter to: ~a" final-temperature)
          (hash-set! request-data 'temperature final-temperature))

        ;; Set token limit using appropriate parameter name for model type
        (define token-key (if is-reasoning-model? 'max_completion_tokens 'max_tokens))
        (log-debug "Setting ~a from parameter to: ~a" token-key final-max-tokens)
        (hash-set! request-data token-key final-max-tokens)

        ;; Apply custom parameters
        (when (and all-custom-params (not (hash-empty? all-custom-params)))
          (log-debug "Applying custom parameters: ~a" (hash-keys all-custom-params))
          (for ([(key value) (in-hash all-custom-params)])
            (hash-set! request-data key value)))

        ;; Add streaming flag if supported and requested
        (when (and streaming? (provider-config-supports-streaming? config))
          (hash-set! request-data 'stream #t))

        ; For Anthropic: validate the model against known models
        (when (eq? provider 'anthropic)
          (define valid-models (get-available-models 'anthropic))
          (log-debug "VALID MODELS ~a" valid-models)
          (log-debug (format "Checking model '~a' against valid models: ~a"
                             (hash-ref request-data 'model)
                             valid-models))
          (unless (member (hash-ref request-data 'model) valid-models)
            (log-debug (format "Warning: Model '~a' is not in the list of known Anthropic models."
                               (hash-ref request-data 'model)))
            ;; If model is invalid, fall back to a known model
            (hash-set! request-data 'model "claude-3-7-sonnet-20250219")))

        (log-debug "Request data: ~a \n" request-data) ;; Debug output to verify final parameters
        (define request-body (jsexpr->string request-data))

        ;; Debug output for troubleshooting
        (log-debug "Sending request to ~a API with model: ~a\n"
                   provider
                   (hash-ref request-data 'model))

        ;; Make HTTP request
        (define endpoint-url (string->url (provider-config-endpoint config)))
        (define host (url-host endpoint-url))
        (define path-string
          (string-join (map path/param-path (url-path endpoint-url)) "/" #:before-first "/"))

        (log-debug "Endpoint: ~a \n" endpoint-url)
        (log-debug "Request body: ~a \n" request-body)

        ;; Track timing for cost calculation
        (define start-time (current-inexact-milliseconds))

        (define-values (status headers in)
          (http-sendrecv host
                         path-string
                         #:ssl? #t
                         #:method "POST"
                         #:headers ((provider-config-headers-fn config) api-key)
                         #:data request-body))

        (define end-time (current-inexact-milliseconds))
        (define latency-ms (- end-time start-time))
        (define latency-seconds (/ latency-ms 1000.0))

        ;; Read the response body regardless of status code
        (define response-body (port->string in))

        ;; Try to parse the response as JSON
        (define response-data
          (with-handlers ([exn:fail? (λ (e)
                                       (log-error "Failed to parse response body as JSON: ~a\n"
                                                  (exn->string e))
                                       #f)])
            (string->jsexpr response-body)))

        ;; Extract token usage information for cost calculation
        (define token-usage
          (and response-data (hash? response-data) (hash-ref response-data 'usage #f)))

        ;; Calculate cost information if usage is available
        (define cost-metadata
          (and token-usage
               (extract-cost-metadata (or model-name effective-model "unknown")
                                      token-usage
                                      latency-seconds)))

        ;; Store cost metadata in global parameter for access during formatting
        (when cost-metadata
          (current-cost-metadata cost-metadata))

        ;; Print the response for debugging
        (log-debug "Response data: ~a \n\n" (pretty-format response-data))

        ;; Get the response parser from the provider config
        (define parse-response-fn (provider-config-parse-response-fn config))

        ;; If we have a valid JSON response with content, use it
        (define result
          (cond
            ;; Handle streaming response
            [(and streaming? (provider-config-supports-streaming? config))
             (define channel (make-async-channel))
             (define in-port (open-input-string response-body))
             (thread (λ () (parse-streaming-response in-port provider channel)))
             (log-debug "Stream response initiated")
             channel]

            ;; Use the provider's response parser for non-streaming responses
            [(hash? response-data)
             (with-handlers
                 ([exn:fail?
                   (λ (e)
                     (log-error
                      "Failed to parse response with provider parser: ~a \n Response-body: ~a"
                      (exn-message e)
                      (pretty-format response-body)))])
               (parse-response-fn response-data))]

            ;; If we can't parse it as JSON, handle as error
            [else
             (log-error "API request failed, response body: ~a \n" (pretty-format response-body))]))

        ;; Make sure we return something that matches the contract
        (if result result "Error: No response from provider"))))

;; @function send-prompt/stream
;; @description Convenience function for sending streaming requests
;; @param provider-or-urn Provider symbol or LLM URN
;; @param conv Conversation struct
;; @param model Optional model override
;; @param temperature Temperature parameter (0-1)
;; @param max-tokens Maximum tokens to generate
;; @param custom-params Additional custom parameters (hash)
;; @return Async channel with response chunks
(define/contract (send-prompt/stream provider-or-urn
                                     conv
                                     #:model [model #f]
                                     #:temperature [temperature #f]
                                     #:max-tokens [max-tokens #f]
                                     #:custom-params [custom-params #f])
  (->* ((or/c symbol? llm-urn?) conversation?)
       (#:model string?
                #:temperature (or/c #f (real-in 0 1))
                #:max-tokens (or/c #f exact-positive-integer?)
                #:custom-params (or/c #f hash?))
       async-channel?)
  (send-prompt provider-or-urn
               conv
               #:model model
               #:streaming? #t
               #:temperature temperature
               #:max-tokens max-tokens
               #:custom-params custom-params))

;; @function extract-cost-metadata
;; @description Extracts cost and performance metadata from LLM API response
;; @param model-name [string?] The model name used for the request
;; @param usage [hash?] Usage information from API response
;; @param latency-seconds [number?] Request latency in seconds
;; @return [hash?] Cost metadata hash
(define/contract (extract-cost-metadata model-name usage latency-seconds)
  (-> string? hash? number? hash?)

  ;; Handle different provider token field names
  (define input-tokens (or (hash-ref usage 'prompt_tokens #f) (hash-ref usage 'input_tokens #f) 0))
  (define output-tokens
    (or (hash-ref usage 'completion_tokens #f) (hash-ref usage 'output_tokens #f) 0))
  (define total-tokens (or (hash-ref usage 'total_tokens #f) (+ input-tokens output-tokens)))

  ;; Get pricing from the model pricing table
  (define pricing (hash-ref model-pricing-table model-name #f))
  (define-values (input-cost-per-1k output-cost-per-1k currency)
    (if pricing
        (values (model-pricing-input-price pricing)
                (model-pricing-output-price pricing)
                (model-pricing-currency pricing))
        ;; Default fallback pricing per 1K tokens
        (values 0.001 0.002 'USD)))

  ;; Calculate costs (pricing is per 1K tokens)
  (define input-cost-usd (/ (* input-tokens input-cost-per-1k) 1000.0))
  (define output-cost-usd (/ (* output-tokens output-cost-per-1k) 1000.0))
  (define total-cost-usd (+ input-cost-usd output-cost-usd))

  ;; Calculate cumulative cost by adding current cost to session total
  (define previous-session-cost (cumulative-session-cost))
  (define subtotal-cost-usd (+ previous-session-cost total-cost-usd))

  ;; Update the cumulative session cost
  (cumulative-session-cost subtotal-cost-usd)

  ;; Calculate tokens per second
  (define tps
    (if (> latency-seconds 0)
        (/ output-tokens latency-seconds)
        0))

  ;; Calculate environmental cost using Wilkins model
  (define env-cost
    (calculate-environmental-cost model-name input-tokens output-tokens latency-seconds))
  (define env-formatted (format-environmental-cost env-cost))

  (hash 'timestamp
        (current-seconds)
        'tokens
        (hash 'input input-tokens 'output output-tokens 'total total-tokens)
        'cost
        (hash 'currency (symbol->string currency) 'amount total-cost-usd)
        'performance
        (hash 'latency_seconds latency-seconds 'tps tps)
        'subtotal
        (hash 'currency (symbol->string currency) 'amount subtotal-cost-usd)
        'environmental
        (hash 'kwh
              (environmental-cost-data-kwh-query env-cost)
              'co2_tco2
              (environmental-cost-data-co2-query env-cost)
              'water_l
              (environmental-cost-data-water-query env-cost)
              'formatted
              env-formatted)))

(module+ test
  (require rackunit)

  (test-case "Conversation Creation"
    (define msgs (list (hash 'role "user" 'content "Hello")))

    (define conv (make-conversation msgs "Be helpful"))

    (check-equal? (conversation-messages conv) msgs)
    (check-equal? (conversation-system-message conv) "Be helpful"))

  (test-case "Invalid Message Format"
    (check-exn exn:fail? (λ () (make-conversation (list (hash 'invalid "key")) "test"))))

  (test-case "Error Formatting for Anthropic"
    (define anthropic-error (hash 'type "rate_limit_error" 'message "Too many requests"))

    (define error-obj (format-provider-error 'anthropic anthropic-error))

    (check-equal? (provider-error-type error-obj) 'rate-limit-error)
    (check-equal? (provider-error-message error-obj) "Too many requests"))

  (test-case "Error Formatting for OpenAI"
    (define openai-error (hash 'error (hash 'type "authentication_error" 'message "Invalid API key")))

    (define error-obj (format-provider-error 'openai openai-error))

    (check-equal? (provider-error-type error-obj) 'authentication-error)
    (check-equal? (provider-error-message error-obj) "Invalid API key")))
