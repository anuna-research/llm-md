#lang racket

(require json
         net/url
         net/http-client)

(provide process-conversation
         send-to-llm)

;; LLM Provider Configurations
(define provider-configs
  (hash 'anthropic
        (hash 'endpoint "https://api.anthropic.com/v1/messages"
              'api-key-env "ANTHROPIC_API_KEY"
              'headers (lambda (api-key)
                        (list "Content-Type: application/json"
                              (format "x-api-key: ~a" api-key)
                              "anthropic-version: 2023-06-01"))
              'format-request (lambda (messages system-message)
                               (hash 'model "claude-3-opus-20240229"
                                     'max_tokens 4096
                                     'system system-message
                                     'messages messages))
              'parse-response (lambda (response)
                               (hash-ref (car (hash-ref response 'content)) 'text)))
        
        'openai
        (hash 'endpoint "https://api.openai.com/v1/chat/completions"
              'api-key-env "OPENAI_API_KEY"
              'headers (lambda (api-key)
                        (list "Content-Type: application/json"
                              (format "Authorization: Bearer ~a" api-key)))
              'format-request (lambda (messages system-message)
                               (hash 'model "gpt-4"
                                     'messages (cons (hash 'role "system"
                                                         'content system-message)
                                                   messages)))
              'parse-response (lambda (response)
                               (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content))))

;; @brief Maps interpreter output to LLM API format
;; @param conversation-data Output from the interpreter
;; @return [values messages system-message] Formatted messages and system message
(define (process-conversation conversation-data)
  (define messages
    (for/list ([msg (hash-ref conversation-data 'messages)])
      (hash 'role (hash-ref msg 'role)
            'content (hash-ref msg 'content))))
  
  (define system-message
    (hash-ref conversation-data 'system-message ""))
  
  (values messages system-message))

;; @brief Sends formatted messages to the specified LLM provider
;; @param formatted-data [values messages system-message]
;; @param provider-name Symbol identifying the LLM provider ('anthropic or 'openai)
;; @return Response from the LLM
(define (send-to-llm formatted-data provider-name)
  (define provider-config (hash-ref provider-configs provider-name))
  (define api-key (getenv (hash-ref provider-config 'api-key-env)))
  
  (unless api-key
    (error 'send-to-llm "API key not found in environment: ~a" 
           (hash-ref provider-config 'api-key-env)))
  
  (define-values (messages system-message) formatted-data)
  
  (define request-body
    (jsexpr->string
     ((hash-ref provider-config 'format-request) messages system-message)))
  
  (define-values (status headers in)
    (http-sendrecv (url-host (string->url (hash-ref provider-config 'endpoint)))
                   (url-path (string->url (hash-ref provider-config 'endpoint)))
                   #:ssl? #t
                   #:method "POST"
                   #:headers ((hash-ref provider-config 'headers) api-key)
                   #:data request-body))
  
  (define response-body (port->string in))
  
  (if (equal? (substring (bytes->string/utf
