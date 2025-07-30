#lang racket

;; @title LLM Providers Configuration
;; @description Manages configurations and metadata for LLM service providers
;; @author Hugo O'Connor
;; @version 1.0

(require "types.rkt"
         "models.rkt"
         "../interpreter/utils.rkt"
         "../tools/file-utils.rkt"
         "../logging.rkt"
         racket/pretty
         racket/contract)

(provide (contract-out [get-provider-config
                        (->* ((or/c llm-urn? symbol?)) ((or/c string? #f)) provider-config?)]
                       [get-provider-rate-limits (-> symbol? provider-rate-limits?)]
                       [get-provider-features (-> symbol? (listof symbol?))]
                       [get-available-models (-> symbol? (listof string?))]
                       [provider-configs (hash/c symbol? provider-config?)]
                       [valid-model? (-> symbol? string? boolean?)]))

;; @section Provider Tables
;; Rate limits for each provider
(define provider-rate-limits-table
  (hash 'openai
        (provider-rate-limits 3500 250000 50)
        'anthropic
        (provider-rate-limits 5000 300000 100)
        'google
        (provider-rate-limits 3000 250000 50)))

;; @brief Provider features table
;; Maps providers to their supported features
;; Each feature should be a symbol: 'streaming, 'function-calling, etc.
(define provider-features-table
  (hash 'openai
        '(streaming function-calling vision tools fine-tuning embedding)
        'azure-openai
        '(streaming function-calling tools)
        'anthropic
        '(streaming vision tools batch-processing)
        'google
        '(streaming vision tools)
        'cohere
        '(streaming)
        'mistral
        '(streaming)
        'together
        '(streaming)
        'perplexity
        '(streaming)
        'nomic
        '(embedding)
        'ai21
        '(streaming)
        'stability
        '(vision)
        'deepinfra
        '(streaming)
        'ollama
        '(streaming)
        'lemonfox-ai
        '(streaming)
        'moonshot
        '(streaming)
        'siliconflow
        '(vision)
        'deepbricks
        '(streaming)
        'voyage
        '(streaming)
        'novita
        '(streaming)))

;; @function get-provider-config
;; @brief Get provider configuration
;; @param urn Provider symbol or LLM URN
;; @return Provider configuration struct
;; @example (get-provider-config 'openai)
(define/contract (get-provider-config provider-or-urn [model #f])
  (->* ((or/c symbol? llm-urn?)) ((or/c string? #f)) provider-config?)

  ;; Get the provider symbol
  (define provider-sym
    (if (llm-urn? provider-or-urn)
        (llm-urn-provider provider-or-urn)
        provider-or-urn))

  ;; Get the effective model
  (define effective-model
    (if (llm-urn? provider-or-urn)
        (llm-urn-model provider-or-urn)
        model))

  ;; Get the base config
  (define config
    (hash-ref provider-configs
              provider-sym
              (lambda () (error 'get-provider-config "Unknown provider: ~a" provider-sym))))
  config)

;; @brief Get provider rate limits
;; @param provider Provider symbol
;; @return Provider rate limits struct
(define/contract (get-provider-rate-limits provider)
  (-> symbol? provider-rate-limits?)
  (hash-ref provider-rate-limits-table
            provider
            (λ () (error 'get-provider-rate-limits "Unknown provider: ~a" provider))))

;; @brief Get provider features
;; @param provider Provider symbol
;; @return List of supported feature symbols
(define/contract (get-provider-features provider)
  (-> symbol? (listof symbol?))
  (hash-ref provider-features-table
            provider
            (lambda () (error 'get-provider-features "Unknown provider: ~a" provider))))

;; @brief Get available models for a provider
;; @param provider Provider symbol
;; @return List of model strings
(define/contract (get-available-models provider)
  (-> symbol? (listof string?))
  (hash-ref provider-models
            provider
            (lambda () (error 'get-available-models "Unknown provider: ~a" provider))))

;; @brief Check if a model is valid for a provider
;; @param provider Provider symbol
;; @param model Model string
;; @return Boolean indicating validity
(define/contract (valid-model? provider model)
  (-> symbol? string? boolean?)
  (with-handlers ([exn:fail? (λ (e) #f)])
    (if (member model (get-available-models provider)) #t #f)))

;; @section Provider Configurations
;; Defines API configurations and handlers for each provider
(define provider-configs
  (hash
   'openai
   (provider-config
    "https://api.openai.com/v1/chat/completions"
    "OPENAI_API_KEY"
    (λ (api-key) (list "Content-Type: application/json" (format "Authorization: Bearer ~a" api-key)))
    (λ (messages system-message model)
      (hash 'model
            (or model "gpt-4o")
            'messages
            (cons (hash 'role "developer" 'content system-message)
                  ;; Process messages with potential image content
                  (for/list ([msg messages])
                    (define role (if (equal? (hash-ref msg 'role) "assistant") "assistant" "user"))
                    (define content (hash-ref msg 'content))
                    (cond
                      ;; Check if content contains images or is a mixed array of content
                      [(and (list? content)
                            (ormap (λ (item) (and (list? item) (eq? (car item) 'image))) content))
                       ;; Format as content array with images
                       (hash 'role
                             role
                             'content
                             (for/list ([item content])
                               (if (and (list? item) (eq? (car item) 'image))
                                   ;; Format image object
                                   (let* ([attrs (cadr item)]
                                          [url-orig (cadr (assoc 'url attrs))]
                                          [url (image-path->base64 url-orig)])
                                     (hash 'type "image_url" 'image_url (hash 'url url)))
                                   ;; Text content
                                   (hash 'type
                                         "text"
                                         'text
                                         (if (string? item)
                                             item
                                             (~a item))))))]
                      ;; Regular text content
                      [else (hash 'role role 'content content)])))))
    (λ (response)
      (define message (hash-ref (car (hash-ref response 'choices)) 'message))
      (hash-ref message 'content))
    '(text-to-text)
    "2024-01"
    (provider-rate-limits 3500 250000 50)
    #t
    (λ (text) (* (string-length text) 4))
    (hash-ref provider-features-table 'openai))
   'azure-openai
   (provider-config
    (format "https://~a.openai.azure.com/openai/deployments/~a/chat/completions?api-version=~a"
            (getenv "AZURE_OPENAI_RESOURCE")
            (getenv "AZURE_OPENAI_DEPLOYMENT")
            (getenv "AZURE_OPENAI_API_VERSION"))
    "AZURE_OPENAI_API_KEY"
    (λ (api-key) (list "Content-Type: application/json" (format "api-key: ~a" api-key)))
    (λ (messages system-message model)
      (hash 'messages (cons (hash 'role "system" 'content system-message) messages)))
    (λ (response) (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content))
    '(text-to-text)
    "2024-01"
    (provider-rate-limits 3500 250000 50)
    #t
    (λ (text) (* (string-length text) 4))
    (hash-ref provider-features-table 'azure-openai))
   'anthropic
   (provider-config
    "https://api.anthropic.com/v1/messages"
    "ANTHROPIC_API_KEY"
    ;; Headers with versioning
    (λ (api-key)
      (list "Content-Type: application/json"
            (format "x-api-key: ~a" api-key)
            "anthropic-version: 2023-06-01"))
    ;; Enhanced request formatting
    (λ (messages system-message model)
      (hash
       'model
       (or model "claude-3-5-sonnet-20241022")
       'max_tokens
       4096
       'system
       system-message
       'messages
       (for/list ([msg messages])
         (define role (if (equal? (hash-ref msg 'role) "assistant") "assistant" "user"))
         (define content (hash-ref msg 'content))
         (cond
           ;; Check for image content
           [(and (list? content)
                 (ormap (λ (item) (and (list? item) (eq? (car item) 'image))) content))
            ;; Format multimodal content
            (hash 'role
                  role
                  'content
                  (for/list ([item content])
                    (if (and (list? item) (eq? (car item) 'image))
                        ;; Process image
                        (let* ([attrs (cadr item)]
                               [url-orig (cadr (assoc 'url attrs))]
                               [url (image-path->base64 url-orig)])
                          (if (string-prefix? url "data:")
                              ;; Handle base64 data URLs
                              (let* (;; Split by semicolon to separate MIME type and data
                                     [parts (string-split url ";")]

                                     ;; Extract MIME type part
                                     [mime-part (car parts)]

                                     ;; Remove "data:" prefix from MIME type
                                     [mime-type (if (string-prefix? mime-part "data:")
                                                    (substring mime-part (string-length "data:"))
                                                    mime-part)]

                                     ;; Get base64 data part
                                     [base64-part (if (> (length parts) 1)
                                                      (cadr parts)
                                                      "")]
                                     ;; Extract actual base64 data
                                     [base64-data (if (string-prefix? base64-part "base64,")
                                                      (substring base64-part
                                                                 (string-length "base64,"))
                                                      base64-part)])

                                ;; Create the image object for Anthropic
                                (hash 'type
                                      "image"
                                      'source
                                      (hash 'type "base64" 'media_type mime-type 'data base64-data)))

                              ;; Handle regular URLs
                              (hash 'type "image" 'source (hash 'type "url" 'url url))))

                        ;; Process text
                        (hash 'type
                              "text"
                              'text
                              (if (string? item)
                                  item
                                  (~a item))))))]
           ;; Regular text content
           [else (hash 'role role 'content content)]))))
    ;; Response parsing logic with thinking content included
    (λ (response)
      (cond
        ;; Handle Claude API format with content array
        [(hash-has-key? response 'content)
         (define content-blocks (hash-ref response 'content))
         (cond
           [(pair? content-blocks)
            ;; Extract thinking content (typically just one thinking block)
            (define thinking-content
              (let ([thinking-blocks (for/list ([block content-blocks]
                                                #:when (and (hash? block)
                                                            (hash-has-key? block 'type)
                                                            (equal? (hash-ref block 'type) "thinking")
                                                            (hash-has-key? block 'thinking)))
                                       (hash-ref block 'thinking))])
                (if (null? thinking-blocks)
                    ""
                    (string-join thinking-blocks "\n\n"))))

            ;; Extract text content
            (define text-content
              (let ([text-blocks (for/list ([block content-blocks]
                                            #:when (and (hash? block)
                                                        (hash-has-key? block 'type)
                                                        (equal? (hash-ref block 'type) "text")
                                                        (hash-has-key? block 'text)))
                                   (hash-ref block 'text))])
                (if (null? text-blocks)
                    ;; Try older format where first block directly has text
                    (if (and (pair? content-blocks)
                             (hash? (car content-blocks))
                             (hash-has-key? (car content-blocks) 'text))
                        (hash-ref (car content-blocks) 'text)
                        "No text content found in response")
                    (string-join text-blocks "\n\n"))))

            ;; Combine thinking and response with appropriate headers
            (cond
              [(string=? thinking-content "") (string-append text-content)]
              [(string=? text-content "No text content found in response")
               (string-append "```thinking\n\n" thinking-content "/n```")]
              [else (string-append "```thinking\n\n" thinking-content "\n```\n\n" text-content)])]
           [else "No valid content blocks in response"])]

        ;; Handle legacy completion format
        [(hash-has-key? response 'completion) (hash-ref response 'completion)]

        ;; If we can't find the expected fields
        [else (pretty-format response)]))
    '(text-to-text image-to-text multimodal)
    "2024-01"
    (provider-rate-limits 5000 300000 100)
    #t ;; Supports streaming
    ;; Better token counting for Claude models
    (λ (text)
      ;; Claude tokens are roughly 4 characters per token on average
      (define char-count (string-length text))
      (ceiling (/ char-count 4)))
    (hash-ref provider-features-table 'anthropic))
   'google
   (provider-config
    "https://generativelanguage.googleapis.com/v1/models/gemini-pro:generateContent"
    "GOOGLE_API_KEY"
    (λ (api-key) (list "Content-Type: application/json" (format "x-goog-api-key: ~a" api-key)))
    (λ (messages system-message model)
      (hash 'contents
            (map (λ (msg)
                   (hash 'role
                         (if (equal? (hash-ref msg 'role) "user") "user" "model")
                         'parts
                         (list (hash 'text (hash-ref msg 'content)))))
                 messages)
            'generationConfig
            (hash 'temperature 0.7)))
    (λ (response) (hash-ref (hash-ref (car (hash-ref response 'candidates)) 'content) 'parts))
    '(text-to-text image-to-text multimodal)
    "2024-01"
    (provider-rate-limits 3000 250000 50)
    #t
    (λ (text) (* (string-length text) 4))
    (hash-ref provider-features-table 'google))
   'cohere
   (provider-config
    "https://api.cohere.ai/v1/chat"
    "COHERE_API_KEY"
    (λ (api-key) (list "Content-Type: application/json" (format "Authorization: Bearer ~a" api-key)))
    (λ (messages system-message model)
      (hash 'model (or model "command") 'message system-message 'chat_history messages))
    (λ (response) (hash-ref response 'text))
    '(text-to-text)
    "2024-01"
    (provider-rate-limits 1000 100000 20)
    #t
    (λ (text) (* (string-length text) 4))
    (hash-ref provider-features-table 'cohere))
   'mistral
   (provider-config
    "https://api.mistral.ai/v1/chat/completions"
    "MISTRAL_API_KEY"
    (λ (api-key) (list "Content-Type: application/json" (format "Authorization: Bearer ~a" api-key)))
    (λ (messages system-message model)
      (hash 'model
            (or model "mistral-medium")
            'messages
            (cons (hash 'role "system" 'content system-message) messages)))
    (λ (response) (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content))
    '(text-to-text)
    "2024-01"
    (provider-rate-limits 2000 200000 40)
    #t
    (λ (text) (* (string-length text) 4))
    (hash-ref provider-features-table 'mistral))
   'together
   (provider-config
    "https://api.together.xyz/v1/chat/completions"
    "TOGETHER_API_KEY"
    (λ (api-key) (list "Content-Type: application/json" (format "Authorization: Bearer ~a" api-key)))
    (λ (messages system-message model)
      (hash 'model
            (or model "mistral-8x7b-instruct-v0.1")
            'messages
            (cons (hash 'role "system" 'content system-message)
                  (for/list ([msg messages])
                    (hash 'role
                          (if (equal? (hash-ref msg 'role) "assistant") "assistant" "user")
                          'content
                          (hash-ref msg 'content))))))
    (λ (response) (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content))
    '(text-to-text)
    "2024-01"
    (provider-rate-limits 1500 150000 30)
    #t
    (λ (text) (* (string-length text) 4))
    (hash-ref provider-features-table 'together))
   'perplexity
   (provider-config
    "https://api.perplexity.ai/chat/completions"
    "PERPLEXITY_API_KEY"
    (λ (api-key) (list "Content-Type: application/json" (format "Authorization: Bearer ~a" api-key)))
    (λ (messages system-message model)
      (hash 'model
            (or model "mixtral-8x7b-instruct")
            'messages
            (cons (hash 'role "system" 'content system-message) messages)))
    (λ (response) (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content))
    '(text-to-text)
    "2024-01"
    (provider-rate-limits 2000 200000 40)
    #t
    (λ (text) (* (string-length text) 4))
    (hash-ref provider-features-table 'perplexity))
   'nomic
   (provider-config
    "https://api.nomic.ai/v1/embeddings"
    "NOMIC_API_KEY"
    (λ (api-key) (list "Content-Type: application/json" (format "Authorization: Bearer ~a" api-key)))
    (λ (messages system-message model)
      (hash 'model
            (or model "nomic-embed-text-v1")
            'texts
            (map (λ (msg) (hash-ref msg 'content)) messages)))
    (λ (response) (hash-ref response 'embeddings))
    '(embedding)
    "2024-01"
    (provider-rate-limits 1000 100000 20)
    #f
    (λ (text) (* (string-length text) 4))
    (hash-ref provider-features-table 'nomic))
   'ai21
   (provider-config
    "https://api.ai21.com/studio/v1/complete"
    "AI21_API_KEY"
    (λ (api-key) (list "Content-Type: application/json" (format "Authorization: Bearer ~a" api-key)))
    (λ (messages system-message model)
      (hash 'model
            (or model "j2-ultra")
            'prompt
            (string-join (map (λ (msg) (hash-ref msg 'content)) messages))))
    (λ (response) (hash-ref (car (hash-ref response 'completions)) 'data 'text))
    '(text-to-text)
    "2024-01"
    (provider-rate-limits 1500 150000 30)
    #t
    (λ (text) (* (string-length text) 4))
    (hash-ref provider-features-table 'ai21))
   'stability
   (provider-config
    "https://api.stability.ai/v1/generation"
    "STABILITY_API_KEY"
    (λ (api-key) (list "Content-Type: application/json" (format "Authorization: Bearer ~a" api-key)))
    (λ (messages system-message model)
      (hash 'model
            (or model "stable-diffusion-xl-1024-v1-0")
            'text_prompts
            (map (λ (msg) (hash 'text (hash-ref msg 'content))) messages)))
    (λ (response) (hash-ref (car (hash-ref response 'artifacts)) 'base64))
    '(text-to-image)
    "2024-01"
    (provider-rate-limits 500 50000 10)
    #f
    (λ (text) (* (string-length text) 4))
    (hash-ref provider-features-table 'stability))
   'deepinfra
   (provider-config
    "https://api.deepinfra.com/v1/inference"
    "DEEPINFRA_API_KEY"
    (λ (api-key) (list "Content-Type: application/json" (format "Authorization: Bearer ~a" api-key)))
    (λ (messages system-message model)
      (hash 'model (or model "meta-llama/Llama-2-70b-chat-hf") 'input messages))
    (λ (response) (hash-ref response 'generated_text))
    '(text-to-text)
    "2024-01"
    (provider-rate-limits 1000 100000 20)
    #t
    (λ (text) (* (string-length text) 4))
    (hash-ref provider-features-table 'deepinfra))
   'ollama
   (provider-config "http://localhost:11434/api/chat"
                    "OLLAMA_API_KEY"
                    (λ (api-key) (list "Content-Type: application/json"))
                    (λ (messages system-message model)
                      (hash 'model
                            (or model "llama2")
                            'messages
                            (cons (hash 'role "system" 'content system-message) messages)))
                    (λ (response) (hash-ref response 'message))
                    '(text-to-text)
                    "2024-01"
                    (provider-rate-limits 2000 200000 40)
                    #t
                    (λ (text) (* (string-length text) 4))
                    (hash-ref provider-features-table 'ollama))
   'lemonfox-ai
   (provider-config
    "https://api.lemonfox.ai/v1/chat/completions"
    "LEMONFOX_API_KEY"
    (λ (api-key) (list "Content-Type: application/json" (format "Authorization: Bearer ~a" api-key)))
    (λ (messages system-message model)
      (hash 'model
            (or model "llama-70b-chat")
            'messages
            (cons (hash 'role "system" 'content system-message) messages)))
    (λ (response) (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content))
    '(text-to-text)
    "2024-01"
    (provider-rate-limits 1000 100000 20)
    #t
    (λ (text) (* (string-length text) 4))
    (hash-ref provider-features-table 'lemonfox-ai))
   'moonshot
   (provider-config
    "https://api.moonshot.cn/v1/chat/completions"
    "MOONSHOT_API_KEY"
    (λ (api-key) (list "Content-Type: application/json" (format "Authorization: Bearer ~a" api-key)))
    (λ (messages system-message model)
      (hash 'model
            (or model "moonshot-v1-8k")
            'messages
            (cons (hash 'role "system" 'content system-message) messages)))
    (λ (response) (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content))
    '(text-to-text)
    "2024-01"
    (provider-rate-limits 1500 150000 30)
    #t
    (λ (text) (* (string-length text) 4))
    (hash-ref provider-features-table 'moonshot))
   'siliconflow
   (provider-config
    "https://api.siliconflow.cn/v1/chat/completions"
    "SILICONFLOW_API_KEY"
    (λ (api-key) (list "Content-Type: application/json" (format "Authorization: Bearer ~a" api-key)))
    (λ (messages system-message model)
      (hash 'model
            (or model "ByteDance/SDXL-Lightning")
            'messages
            (cons (hash 'role "system" 'content system-message) messages)))
    (λ (response) (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content))
    '(text-to-image)
    "2024-01"
    (provider-rate-limits 1000 100000 20)
    #f
    (λ (text) (* (string-length text) 4))
    (hash-ref provider-features-table 'siliconflow))
   'deepbricks
   (provider-config
    "https://api.deepbricks.ai/v1/chat/completions"
    "DEEPBRICKS_API_KEY"
    (λ (api-key) (list "Content-Type: application/json" (format "Authorization: Bearer ~a" api-key)))
    (λ (messages system-message model)
      (hash 'model
            (or model "gpt-4")
            'messages
            (cons (hash 'role "system" 'content system-message) messages)))
    (λ (response) (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content))
    '(text-to-text)
    "2024-01"
    (provider-rate-limits 1000 100000 20)
    #t
    (λ (text) (* (string-length text) 4))
    (hash-ref provider-features-table 'deepbricks))
   'voyage
   (provider-config
    "https://api.voyageai.com/v1/chat/completions"
    "VOYAGE_API_KEY"
    (λ (api-key) (list "Content-Type: application/json" (format "Authorization: Bearer ~a" api-key)))
    (λ (messages system-message model)
      (hash 'model
            (or model "voyage-lite-01")
            'messages
            (cons (hash 'role "system" 'content system-message) messages)))
    (λ (response) (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content))
    '(text-to-text)
    "2024-01"
    (provider-rate-limits 1500 150000 30)
    #t
    (λ (text) (* (string-length text) 4))
    (hash-ref provider-features-table 'voyage))
   'novita
   (provider-config
    "https://api.novita.ai/v1/chat/completions"
    "NOVITA_API_KEY"
    (λ (api-key) (list "Content-Type: application/json" (format "Authorization: Bearer ~a" api-key)))
    (λ (messages system-message model)
      (hash 'model
            (or model "gpt-4")
            'messages
            (cons (hash 'role "system" 'content system-message) messages)))
    (λ (response) (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content))
    '(text-to-text)
    "2024-01"
    (provider-rate-limits 1000 100000 20)
    #t
    (λ (text) (* (string-length text) 4))
    (hash-ref provider-features-table 'novita))))

(module+ test
  (require rackunit)

  (define (member? value lst)
    (cond
      [(empty? lst) #f]
      [(equal? (first lst) value) #t]
      [else (member? value (rest lst))]))

  (test-case "Provider rate limits"
    (check-equal? (provider-rate-limits-requests-per-minute (get-provider-rate-limits 'openai)) 3500)
    (check-equal? (provider-rate-limits-tokens-per-minute (get-provider-rate-limits 'anthropic))
                  300000))

  (test-case "Provider features"
    ;; Fixed: member takes an element and a list, not two lists
    (check-true (member? 'streaming (get-provider-features 'openai)))
    (check-false (member? 'streaming (get-provider-features 'nomic)))

    ;; Additional feature tests for completeness
    (check-true (member? 'function-calling (get-provider-features 'openai)))
    (check-true (member? 'vision (get-provider-features 'openai)))
    (check-true (member? 'embedding (get-provider-features 'nomic))))

  (test-case "Configuration validation"
    (define config (get-provider-config 'openai))
    (check-pred provider-config? config)
    (check-equal? (provider-config-api-version config) "2024-01")

    ;; Additional config tests
    (check-equal? (provider-config-api-key-env config) "OPENAI_API_KEY")
    (check-true (provider-config-supports-streaming? config))))
