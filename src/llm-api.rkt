#lang racket

(require json
         net/url
         net/http-client
         racket/contract
         racket/match
         "llm-providers.rkt"
         "llm-types.rkt"
         "llm-utils.rkt")

(provide 
 (contract-out
  [struct conversation ([messages (listof hash?)]
                       [system-message string?])]
  [make-conversation (-> (listof hash?) string? conversation?)]
  [send-prompt (-> (or/c string? llm-urn?) 
                  conversation? 
                  string? 
                  any/c)]))

;; @brief Represents a conversation with an LLM
;; @field messages List of message hashes with role and content
;; @field system-message System prompt for the conversation
(struct conversation (messages system-message) #:transparent)

;; @brief Creates a conversation struct with validation
;; @param messages List of message hashes
;; @param system-message System prompt string
;; @returns conversation struct
;; @example (make-conversation (list (hash 'role "user" 'content "Hi")) "Be helpful")
(define/contract (make-conversation messages system-message)
  (-> (listof hash?) string? conversation?)
  
  ; Validate message format
  (for ([msg messages])
    (unless (and (hash-has-key? msg 'role)
                 (hash-has-key? msg 'content))
      (raise-argument-error 'make-conversation
                           "message hash with 'role and 'content keys"
                           msg)))
  
  (conversation messages system-message))

;; @brief Sends a prompt to an LLM provider
;; @param provider-or-urn Provider symbol or LLM URN
;; @param conv Conversation struct
;; @param [model-override] Optional model override string
;; @returns Provider-specific response
;; @example (send-prompt 'openai my-conversation "gpt-4")
(define/contract (send-prompt provider-or-urn conv [model-override #f])
  (->* ((or/c symbol? llm-urn?) conversation?)
       (string?)
       any/c)
  
  ; Get provider info
  (define-values (provider model)
    (if (llm-urn? provider-or-urn)
        (values (llm-urn-provider provider-or-urn)
                (or model-override (llm-urn-model provider-or-urn)))
        (values provider-or-urn model-override)))
  
  ; Get provider configuration
  (define config (get-provider-config provider))
  
  ; Validate provider and model
  (validate-urn (llm-urn provider (or model "")))
  
  ; Get API key from environment
  (define api-key 
    (getenv (provider-config-api-key-env config)))
  
  (unless api-key
    (raise-user-error 'send-prompt
                      "API key not found in environment: ~a"
                      (provider-config-api-key-env config)))

  ; Format request data
  (define request-body
    (jsexpr->string
     ((provider-config-format-request-fn config) ; Use format-request-fn instead of format-fn
      (conversation-messages conv)
      (conversation-system-message conv)
      model)))

  ; Make HTTP request
  (define-values (status headers in)
    (http-sendrecv 
     (url-host (string->url (provider-config-endpoint config)))
     (url-path (string->url (provider-config-endpoint config)))
     #:ssl? #t
     #:method "POST"
     #:headers ((provider-config-headers-fn config) api-key)
     #:data request-body))

  ; Handle response
  (define response-body (port->string in))
  
  (cond
    [(equal? (substring (number->string status) 0 1) "2")
     ; Success - parse response using provider's parser
     ((provider-config-parse-response-fn config) ; Use parse-response-fn instead of parse-fn
      (string->jsexpr response-body))]
    [else
     ; Error - return error message
     (raise-user-error 'send-prompt
                      "API request failed: ~a"
                      response-body)]))

(module+ test
  (require rackunit)
  
  (test-case "conversation creation"
             (define msgs 
               (list (hash 'role "user" 
                          'content "Hello")))
             
             (define conv 
               (make-conversation msgs "Be helpful"))
             
             (check-equal? (conversation-messages conv) msgs)
             (check-equal? (conversation-system-message conv) "Be helpful"))
  
  (test-case "invalid message format"
             (check-exn
              exn:fail?
              (λ () 
                (make-conversation
                 (list (hash 'invalid "key"))
                 "test"))))
  
  (test-case "missing API key"
             (check-exn
              exn:fail?
              (λ ()
                (send-prompt 'openai
                            (make-conversation '() "test")))))) 
