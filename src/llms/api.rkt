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
         racket/async-channel
         "providers.rkt"
         "types.rkt"
         "utils.rkt")

(provide 
 (contract-out
  [struct conversation ([messages (listof hash?)]
                        [system-message string?]
                        [parameters (or/c hash? #f)])]
  [make-conversation (->* ((listof hash?) string?) ((or/c hash? #f)) conversation?)]
  
  [send-prompt (->* ((or/c symbol? llm-urn?) conversation?)
                    (#:model string?
                     #:streaming? boolean?
                     #:temperature (real-in 0 1)
                     #:max-tokens (or/c #f exact-positive-integer?)
                     )
                    (or/c string? async-channel?))]
  [send-prompt/stream (->* ((or/c symbol? llm-urn?) conversation?)
                           (#:model string?
                            #:temperature (real-in 0 1)
                            #:max-tokens (or/c #f exact-positive-integer?)
                            )
                           async-channel?)]
  [format-provider-error (-> symbol? any/c provider-error?)]
  [parse-streaming-response (-> input-port? symbol? async-channel? void?)]))


;; @struct conversation
;; @description Represents a conversation with an LLM
;; @field messages List of message hashes with role and content
;; @field system-message System prompt for the conversation
;; @field parameters Optional hash of model-specific parameters
(struct conversation (messages system-message [parameters #:mutable]) #:transparent)

;; @function make-conversation
;; @description Creates a conversation struct with validation
;; @param messages List of message hashes
;; @param system-message System prompt string
;; @param parameters [optional] Hash of model parameters
;; @return A validated conversation struct
(define/contract (make-conversation messages system-message [parameters #f])
  (->* ((listof hash?) string?) ((or/c hash? #f)) conversation?)
  
  ;; Validate message format
  (for ([msg messages])
    (unless (and (hash-has-key? msg 'role)
                 (hash-has-key? msg 'content))
      (raise-argument-error 'make-conversation
                            "message hash with 'role and 'content keys"
                            msg)))
  
  (conversation messages system-message parameters))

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
       (hash-ref 
        (hash "rate_limit_error" 'rate-limit-error
              "authentication_error" 'authentication-error
              "invalid_request_error" 'validation-error
              "context_length_exceeded" 'context-length-error)
        error-type 'api-error))
     (provider-error mapped-type error-message error-data)]
    
    [(openai)
     (define error (hash-ref error-data 'error (hash)))
     (define error-type (hash-ref error 'type "server_error"))
     (define error-message (hash-ref error 'message "Unknown error"))
     (define mapped-type
       (hash-ref 
        (hash "invalid_request_error" 'validation-error
              "authentication_error" 'authentication-error
              "rate_limit_exceeded" 'rate-limit-error
              "context_length_exceeded" 'context-length-error)
        error-type 'api-error))
     (provider-error mapped-type error-message error)]
    
    [else (provider-error 'api-error 
                          (format "API Error: ~a" error-data) 
                          (if (hash? error-data) error-data (hash 'raw error-data)))]))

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
          => (λ (m) 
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
          => (λ (m)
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
          => (λ (m) (second m))]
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
                              #:temperature [temperature 0.7]
                              #:max-tokens [max-tokens #f])
  (->* ((or/c symbol? llm-urn?) conversation?)
       (#:model string?
        #:streaming? boolean?
        #:temperature (real-in 0 1)
        #:max-tokens (or/c #f exact-positive-integer?))
       (or/c string? async-channel?))

  ;; Get provider info
  (define-values (provider model-name)
    (if (llm-urn? provider-or-urn)
        (values (llm-urn-provider provider-or-urn)
                (or model (llm-urn-model provider-or-urn)))
        (values provider-or-urn model)))

  (displayln (format "send-prompt received model: ~a" model-name))
  
  ;; Get provider configuration
  (define config (get-provider-config provider))

  ;; Check if streaming is requested but not supported
  (when (and streaming? (not (provider-config-supports-streaming? config)))
    (raise-user-error 'send-prompt
                      "Provider ~a does not support streaming responses"
                      provider))
  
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
    (raise-user-error 'send-prompt
                      "API key not found in environment: ~a"
                      api-key-env))

  ;; Format request data
  (define request-fn (provider-config-format-request-fn config))
  (define messages (conversation-messages conv))
  (define system-message (conversation-system-message conv))

  ;; Get the original request data and create a mutable copy
  (define original-request-data
    (request-fn messages system-message (or model-name "")))

  (displayln (format "Model after request formatting: ~a"
                     (hash-ref original-request-data 'model)))

  (define request-data
    (make-hash (hash->list original-request-data)))
  
  ;; Add common parameters
  (hash-set! request-data 'temperature temperature)
  (when max-tokens
    (hash-set! request-data 'max_tokens max-tokens))
  
  ;; Add streaming flag if supported and requested
  (when (and streaming? (provider-config-supports-streaming? config))
    (hash-set! request-data 'stream #t))

  ;; Check for parameters in the conversation
  (define params (conversation-parameters conv))
  
  ;; Add parameters to request data
  (when params
    (displayln (format "Adding parameters from conversation: ~a" 
                       (string-join
                        (for/list ([(k v) (in-hash params)])
                          (format "~a: ~a" k v))
                        ", ")))
    (for ([(key value) (in-hash params)])
      (hash-set! request-data 
                 (if (symbol? key) key (string->symbol key)) 
                 value)))

  ;; For Anthropic: validate the model against known models
  (when (eq? provider 'anthropic)
    (define valid-models (get-available-models 'anthropic))
    (displayln (format "Checking model '~a' against valid models: ~a"
                       (hash-ref request-data 'model)
                       valid-models))
    (unless (member (hash-ref request-data 'model) valid-models)
      (displayln (format "Warning: Model '~a' is not in the list of known Anthropic models."
                         (hash-ref request-data 'model)))
      ;; If model is invalid, fall back to a known model
      (hash-set! request-data 'model "claude-3-7-sonnet-20250219")))


  (define request-body (jsexpr->string request-data))
  
  ;; Debug output for troubleshooting
  (displayln (format "Sending request to ~a API with model: ~a" 
                     provider (hash-ref request-data 'model)))
  
  ;; Make HTTP request
  (define endpoint-url (string->url (provider-config-endpoint config)))
  (define host (url-host endpoint-url))
  (define path-string
    (string-join
     (map path/param-path (url-path endpoint-url))
     "/"
     #:before-first "/"))
  
  (define-values (status headers in)
    (http-sendrecv
     host
     path-string
     #:ssl? #t
     #:method "POST"
     #:headers ((provider-config-headers-fn config) api-key)
     #:data request-body))
  
  ;; Read the response body regardless of status code
  (define response-body (port->string in))
  
  ;; Try to parse the response as JSON
  (define response-data
    (with-handlers ([exn:fail? (λ (e) #f)])
      (string->jsexpr response-body)))
  
  ;; If we have a valid JSON response with content, use it
  (cond
    ;; Handle Anthropic specific response format
    [(and (eq? provider 'anthropic)
          (hash? response-data)
          (hash-has-key? response-data 'content))
     ;; We have content, even if status code was an error
     (define content-blocks (hash-ref response-data 'content))
     (cond
       [(and (pair? content-blocks)
             (hash? (car content-blocks))
             (hash-has-key? (car content-blocks) 'text))
        (hash-ref (car content-blocks) 'text)]
       [else "Error: Unable to extract text from response"])]
    
    ;; Try standard response parsing
    [(hash? response-data)
     (with-handlers ([exn:fail? 
                      (λ (e) 
                        (displayln "Failed to parse response with standard parser")
                        (displayln response-body)
                        "Error: Unable to parse provider response")])
       ((provider-config-parse-response-fn config) response-data))]
    
    ;; If we can't parse it as JSON, it's a real error
    [else
     (displayln (format "Error response: ~a" response-body))
     (raise-user-error 'send-prompt
                       "API request failed: ~a"
                       response-body)]))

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
                                     #:temperature [temperature 0.7]
                                     #:max-tokens [max-tokens #f]
                                     )
  (->* ((or/c symbol? llm-urn?) conversation?)
       (#:model string?
        #:temperature (real-in 0 1)
        #:max-tokens (or/c #f exact-positive-integer?)
        )
       async-channel?)
  (send-prompt provider-or-urn 
               conv 
               #:model model 
               #:streaming? #t
               #:temperature temperature
               #:max-tokens max-tokens))

(module+ test
  (require rackunit)
  
  (test-case "Conversation Creation"
    (define msgs 
      (list (hash 'role "user" 'content "Hello")))
    
    (define conv 
      (make-conversation msgs "Be helpful"))
    
    (check-equal? (conversation-messages conv) msgs)
    (check-equal? (conversation-system-message conv) "Be helpful"))
  
  (test-case "Invalid Message Format"
    (check-exn
     exn:fail?
     (λ () 
       (make-conversation
        (list (hash 'invalid "key"))
        "test"))))

  (test-case "Error Formatting for Anthropic"
    (define anthropic-error
      (hash 'type "rate_limit_error"
            'message "Too many requests"))
    
    (define error-obj
      (format-provider-error 'anthropic anthropic-error))
    
    (check-equal? (provider-error-type error-obj) 'rate-limit-error)
    (check-equal? (provider-error-message error-obj) "Too many requests"))

  (test-case "Error Formatting for OpenAI"
    (define openai-error
      (hash 'error (hash 'type "authentication_error"
                         'message "Invalid API key")))
    
    (define error-obj
      (format-provider-error 'openai openai-error))
    
    (check-equal? (provider-error-type error-obj) 'authentication-error)
    (check-equal? (provider-error-message error-obj) "Invalid API key")))
