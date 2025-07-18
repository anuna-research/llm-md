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
         "utils.rkt")
(define current-send-prompt-proc (make-parameter #f))

(provide (contract-out (struct conversation ([messages (listof hash?)] [system-message string?]))
                       [make-conversation (-> (listof hash?) string? conversation?)]
                       [current-send-prompt-proc (parameter/c (or/c #f procedure?))]
                       [send-prompt
                        (->* ((or/c symbol? llm-urn?) conversation?)
                             (#:model string?
                                      #:streaming? boolean?
                                      #:temperature (or/c #f (real-in 0 1))
                                      #:max-completion-tokens (or/c #f exact-positive-integer?)
                                      #:reasoning-effort (or/c #f symbol?))
                             (or/c string? async-channel?))]
                       [send-prompt/stream
                        (->* ((or/c symbol? llm-urn?) conversation?)
                             (#:model string?
                                      #:temperature (or/c #f (real-in 0 1))
                                      #:max-completion-tokens (or/c #f exact-positive-integer?)
                                      #:reasoning-effort (or/c #f symbol?))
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

    (when (positive? bytes-read)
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
;; @return Provider response (string or async-channel)
(define/contract (send-prompt provider-or-urn
                              conv
                              #:model [model #f]
                              #:streaming? [streaming? #f]
                              #:temperature [temperature #f]
                              #:max-completion-tokens [max-completion-tokens #f]
                              #:reasoning-effort [reasoning-effort #f])
  (->* ((or/c symbol? llm-urn?) conversation?)
       (#:model string?
                #:streaming? boolean?
                #:temperature (or/c #f (real-in 0 1))
                #:max-completion-tokens (or/c #f exact-positive-integer?)
                #:reasoning-effort (or/c #f symbol?))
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
  (define final-temperature
    (or temperature (and model-params (hash-ref model-params 'temperature 0.8))))
  (define final-max-completion-tokens
    (or max-completion-tokens
        (and model-params (hash-ref model-params 'max_completion_tokens 5000))
        (and model-params (hash-ref model-params 'max_tokens 5000)) ;; pick a default
        (and model-params (hash-ref model-params 'max-tokens #f)))) ;; Legacy fallback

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
                      #:max-completion-tokens final-max-completion-tokens
                      #:reasoning-effort reasoning-effort)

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
        ;; Handle max_tokens -> max_completion_tokens transition for older custom configs
        (when (hash-has-key? request-data 'max_tokens)
          (unless (hash-has-key? request-data 'max_completion_tokens)
            (hash-set! request-data 'max_completion_tokens (hash-ref request-data 'max_tokens)))
          (hash-remove! request-data 'max_tokens))

        ;; Apply explicit parameters if provided, overriding model defaults
        (when final-temperature
          (log-debug "Setting temperature from parameter to: ~a" final-temperature)
          (hash-set! request-data 'temperature final-temperature))

        (when final-max-completion-tokens
          (log-debug "Setting max_completion_tokens from parameter to: ~a"
                     final-max-completion-tokens)
          (hash-set! request-data 'max_completion_tokens final-max-completion-tokens))
        (when reasoning-effort
          (log-debug "Setting reasoning effort to: ~a" reasoning-effort)
          (hash-set! request-data 'reasoning (hash 'effort (symbol->string reasoning-effort))))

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

        (define-values (status headers in)
          (http-sendrecv host
                         path-string
                         #:ssl? #t
                         #:method "POST"
                         #:headers ((provider-config-headers-fn config) api-key)
                         #:data request-body))

        ;; Read the response body regardless of status code
        (define response-body (port->string in))

        ;; Try to parse the response as JSON
        (define response-data
          (with-handlers ([exn:fail? (λ (e)
                                       (log-error "Failed to parse response body as JSON: ~a\n"
                                                  (exn->string e))
                                       #f)])
            (string->jsexpr response-body)))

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
;; @return Async channel with response chunks
(define/contract (send-prompt/stream provider-or-urn
                                     conv
                                     #:model [model #f]
                                     #:temperature [temperature #f]
                                     #:max-completion-tokens [max-completion-tokens #f]
                                     #:reasoning-effort [reasoning-effort #f])
  (->* ((or/c symbol? llm-urn?) conversation?)
       (#:model string?
                #:temperature (or/c #f (real-in 0 1))
                #:max-completion-tokens (or/c #f exact-positive-integer?)
                #:reasoning-effort (or/c #f symbol?))
       async-channel?)
  (send-prompt provider-or-urn
               conv
               #:model model
               #:streaming? #t
               #:temperature temperature
               #:max-completion-tokens max-completion-tokens
               #:reasoning-effort reasoning-effort))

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
