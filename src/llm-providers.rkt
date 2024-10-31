#lang racket

;; @title LLM Providers Configuration
;; @description Manages configurations and metadata for LLM service providers
;; @author Hugo O'Connor
;; @version 1.0

(require "llm-types.rkt"
         "llm-models.rkt"
         racket/contract)

(provide 
 (contract-out
  [struct provider-rate-limits ([requests-per-minute exact-positive-integer?]
                               [tokens-per-minute exact-positive-integer?]
                               [max-parallel-requests exact-positive-integer?])]
  [struct provider-config ([endpoint string?]
                          [api-key-env string?]
                          [headers-fn (-> string? (listof string?))]
                          [format-request-fn (-> (listof hash?) string? string? hash?)]
                          [parse-response-fn (-> hash? any/c)]
                          [supported-types (listof symbol?)]
                          [api-version string?]
                          [rate-limits provider-rate-limits?]
                          [supports-streaming boolean?]
                          [token-counter (-> string? exact-nonnegative-integer?)]
                          [features (listof symbol?)])]
  [get-provider-config (-> (or/c llm-urn? symbol?) provider-config?)]
  [get-provider-rate-limits (-> symbol? provider-rate-limits?)]
  [get-provider-features (-> symbol? (listof symbol?))]
  [get-available-models (-> symbol? (listof string?))]
  [valid-model? (-> symbol? string? boolean?)]))

;; @section Rate Limits Structure
;; @brief Represents rate limits for a provider
;; @field requests-per-minute Maximum requests per minute
;; @field tokens-per-minute Maximum tokens per minute
;; @field max-parallel-requests Maximum parallel requests allowed
(struct provider-rate-limits
  (requests-per-minute
   tokens-per-minute
   max-parallel-requests)
  #:transparent)

;; @section Provider Configuration Structure
;; @brief Represents provider configuration
;; @field endpoint API endpoint URL
;; @field api-key-env Environment variable name for API key
;; @field headers-fn Function to generate request headers
;; @field format-request-fn Function to format request body
;; @field parse-response-fn Function to parse response
;; @field supported-types List of supported model types
;; @field api-version API version string
;; @field rate-limits Provider rate limits
;; @field supports-streaming Whether streaming is supported
;; @field token-counter Function to count tokens
;; @field features List of supported features
(struct provider-config
  (endpoint
   api-key-env
   headers-fn
   format-request-fn
   parse-response-fn
   supported-types
   api-version
   rate-limits
   supports-streaming
   token-counter
   features)
  #:transparent)

;; @section Provider Tables
;; Rate limits for each provider
(define provider-rate-limits-table
  (hash 'openai (provider-rate-limits 3500 250000 50)
        'anthropic (provider-rate-limits 5000 300000 100)
        'google (provider-rate-limits 3000 250000 50)))

;; @brief Provider features table
(define provider-features-table
  (hash
   'openai '(streaming function-calling vision tools fine-tuning embedding)
   'anthropic '(streaming vision tools)
   'google '(streaming vision tools)
   'mistral '(streaming)
   'nomic '(embedding)))

;; @function get-provider-config
;; @brief Get provider configuration
;; @param urn Provider symbol or LLM URN
;; @return Provider configuration struct
;; @example (get-provider-config 'openai)
(define/contract (get-provider-config urn)
  (-> (or/c llm-urn? symbol?) provider-config?)
  (define provider 
    (if (llm-urn? urn)
        (llm-urn-provider urn)
        urn))
  (hash-ref provider-configs provider
            (λ () (error 'get-provider-config 
                        "Unknown provider: ~a" provider))))

;; @brief Get provider rate limits
;; @param provider Provider symbol
;; @return Provider rate limits struct
(define/contract (get-provider-rate-limits provider)
  (-> symbol? provider-rate-limits?)
  (hash-ref provider-rate-limits-table provider
            (λ () (error 'get-provider-rate-limits
                        "Unknown provider: ~a" provider))))

;; @brief Get provider features
;; @param provider Provider symbol
;; @return List of supported feature symbols
(define/contract (get-provider-features provider)
  (-> symbol? (listof symbol?))
  (hash-ref provider-features-table provider '()))

;; @brief Get available models for a provider
;; @param provider Provider symbol
;; @return List of model strings
(define/contract (get-available-models provider)
  (-> symbol? (listof string?))
  (hash-ref provider-models provider '()))

;; @brief Check if a model is valid for a provider
;; @param provider Provider symbol
;; @param model Model string
;; @return Boolean indicating validity
(define/contract (valid-model? provider model)
  (-> symbol? string? boolean?)
  (member model (get-available-models provider)))

(module+ test
  (require rackunit)

  (test-case "Provider rate limits"
    (check-equal? 
     (provider-rate-limits-requests-per-minute
      (get-provider-rate-limits 'openai))
     3500)
    (check-equal?
     (provider-rate-limits-tokens-per-minute
      (get-provider-rate-limits 'anthropic))
     300000))

  (test-case "Provider features"
    (check-true (member 'streaming (get-provider-features 'openai)))
    (check-false (member 'streaming (get-provider-features 'nomic))))

  (test-case "Model validation"
    (check-true (valid-model? 'openai "gpt-4"))
    (check-false (valid-model? 'openai "invalid-model"))))

;; @section Provider Configurations
(define provider-configs
  (hash
   'openai
   (provider-config
    "https://api.openai.com/v1/chat/completions"
    "OPENAI_API_KEY"
    (λ (api-key)
      (list "Content-Type: application/json"
            (format "Authorization: Bearer ~a" api-key)))
    (λ (messages system-message model)
      (hash 'model (or model "gpt-4")
            'messages (cons (hash 'role "system"
                                'content system-message)
                          messages)))
    (λ (response)
      (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content))
    '(text-to-text multimodal)
    "2024-01"
    (hash-ref provider-rate-limits-table 'openai)
    #t
    (λ (text) (* (string-length text) 4)) ; Simplified token counter
    (hash-ref provider-features-table 'openai))
        ;; Additional providers would be defined here
   ))


(module+ test
  (require rackunit)

  (test-case "Provider rate limits"
    (check-equal? 
     (provider-rate-limits-requests-per-minute
      (get-provider-rate-limits 'openai))
     3500)
    (check-equal?
     (provider-rate-limits-tokens-per-minute
      (get-provider-rate-limits 'anthropic))
     300000))

  (test-case "Provider features"
    (check-true (member 'streaming (get-provider-features 'openai)))
    (check-false (member 'streaming (get-provider-features 'nomic))))

  (test-case "Configuration validation"
    (define config (get-provider-config 'openai))
    (check-pred provider-config? config)
    (check-equal? (provider-config-api-version config) "2024-01")))


;; ;;;
;; (provide 
;;  (contract-out
;;   [struct llm-urn ([provider symbol?]
;;                    [model string?])]
;;   [struct provider-config ([endpoint string?]
;;                           [api-key-env string?]
;;                           [headers-fn (-> string? (listof string?))]
;;                           [format-fn (-> (listof hash?) string? string? hash?)]
;;                           [parse-fn (-> hash? any/c)])]
;;   [parse-llm-urn (-> string? llm-urn?)]
;;   [get-provider-config (-> (or/c llm-urn? symbol?) provider-config?)]
;;   [get-available-models (-> symbol? (listof string?))]
;;   [validate-urn (-> llm-urn? void?)]))

;; ;; @brief Represents a Language Model URN
;; ;; @field provider The provider symbol (e.g., 'openai)
;; ;; @field model The model identifier string
;; (struct llm-urn (provider model) #:transparent)

;; (define model-types
;;   '(text-to-text       ; Traditional LLMs (input: text, output: text)
;;     text-to-image      ; Image generation (input: text, output: image)
;;     image-to-text      ; Image understanding (input: image, output: text)
;;     text-to-speech     ; TTS (input: text, output: audio)
;;     speech-to-text     ; STT (input: audio, output: text)
;;     embedding          ; Text embeddings (input: text, output: vector)
;;     multimodal))       ; Multiple input/output types

;; ;; @brief Configuration for an LLM provider
;; ;; @field endpoint API endpoint URL
;; ;; @field api-key-env Environment variable name containing API key
;; ;; @field headers-fn Function to generate request headers
;; ;; @field format-fn Function to format request payload
;; ;; @field parse-fn Function to parse provider response
;; ;; @field model-types Supported model type
;; (struct provider-config (endpoint 
;;                         api-key-env 
;;                         headers-fn 
;;                         format-fn 
;;                         parse-fn
;;                         [model-types #:auto])
;;   #:transparent)

;; ;; @brief Creates a provider configuration 
;; ;; @param endpoint The API endpoint URL
;; ;; @param api-key-env Environment variable name for API key 
;; ;; @param headers-fn Function generating request headers
;; ;; @param format-request-fn Function formatting request body
;; ;; @param parse-response-fn Function parsing provider response
;; ;; @param types Model capability
;; ;; @returns A provider configuration struct
;; (define/contract (make-provider-config endpoint 
;;                                      api-key-env 
;;                                      headers-fn 
;;                                      format-fn 
;;                                      parse-fn
;;                                      [model-types '(chat)])
;;   (->* (string? string? 
;;         (-> string? (listof string?))
;;         (-> (listof hash?) string? string? hash?)
;;         (-> hash? any/c))
;;        ((listof symbol?))
;;        provider-config?)
;;   (provider-config endpoint api-key-env headers-fn format-fn parse-fn types))

;; (define provider-models
;;   (hash 
;;    'openai '("gpt-4" "gpt-4-turbo-preview" "gpt-3.5-turbo")
;;    'azure-openai '("gpt-4" "gpt-35-turbo" "gpt-4-turbo")
;;    'anyscale '("mistral-7b-instruct" "llama-2-70b-chat" "codellama-34b-instruct")
;;    'google '("gemini-pro" "gemini-pro-vision" "chat-bison")
;;    'anthropic '("claude-3-opus-20240229" "claude-3-sonnet-20240229" "claude-3-haiku-20240229")
;;    'cohere '("command" "command-light" "command-nightly")
;;    'together '("mistral-8x7b-instruct-v0.1" "llama-2-70b-chat" "yi-34b-chat")
;;    'perplexity '("mixtral-8x7b-instruct" "codellama-34b-instruct" "sonar-small-chat")
;;    'mistral '("mistral-tiny" "mistral-small" "mistral-medium" "mistral-large")
;;    'nomic '("nomic-embed-text-v1" "nomic-embed-text-v1.5")
;;    'ai21 '("j2-ultra" "j2-mid" "j2-light")
;;    'stability '("stable-diffusion-xl-1024-v1-0" "stable-diffusion-xl-1024-v1-1")
;;    'deepinfra '("meta-llama/Llama-2-70b-chat-hf" 
;;                 "mistralai/Mixtral-8x7B-Instruct-v0.1" 
;;                 "codellama/CodeLlama-34b-Instruct-hf")
;;    'ollama '("llama2" "mistral" "codellama" "neural-chat" "gemma")
;;    'lemonfox-ai '("llama-8b-chat" "llama-70b-chat" "mixtral-chat")
;;    'novita '("gpt-4" "gpt-3.5-turbo")))

;; ;; Model capabilities mapping
;; (define model-capabilities
;;   (hash
;;    ;; OpenAI models
;;    "gpt-4" '(text-to-text)
;;    "gpt-4-turbo-preview" '(text-to-text)
;;    "gpt-3.5-turbo" '(text-to-text)
   
;;    ;; Azure OpenAI models
;;    "gpt-35-turbo" '(text-to-text)
;;    "gpt-4-turbo" '(text-to-text)
   
;;    ;; Anyscale models
;;    "mistral-7b-instruct" '(text-to-text)
;;    "llama-2-70b-chat" '(text-to-text)
;;    "codellama-34b-instruct" '(text-to-text)
   
;;    ;; Google models
;;    "gemini-pro" '(text-to-text)
;;    "gemini-pro-vision" '(text-to-text image-to-text multimodal)
;;    "chat-bison" '(text-to-text)
   
;;    ;; Anthropic models
;;    "claude-3-opus-20240229" '(text-to-text image-to-text multimodal)
;;    "claude-3-sonnet-20240229" '(text-to-text image-to-text multimodal)
;;    "claude-3-haiku-20240229" '(text-to-text)
   
;;    ;; Cohere models
;;    "command" '(text-to-text)
;;    "command-light" '(text-to-text)
;;    "command-nightly" '(text-to-text)
   
;;    ;; Together models
;;    "mistral-8x7b-instruct-v0.1" '(text-to-text)
;;    "llama-2-70b-chat" '(text-to-text)
;;    "yi-34b-chat" '(text-to-text)
   
;;    ;; Perplexity models
;;    "mixtral-8x7b-instruct" '(text-to-text)
;;    "codellama-34b-instruct" '(text-to-text)
;;    "sonar-small-chat" '(text-to-text)
   
;;    ;; Mistral models
;;    "mistral-tiny" '(text-to-text)
;;    "mistral-small" '(text-to-text)
;;    "mistral-medium" '(text-to-text)
;;    "mistral-large" '(text-to-text)
   
;;    ;; Nomic models (embeddings)
;;    "nomic-embed-text-v1" '(embedding)
;;    "nomic-embed-text-v1.5" '(embedding)
   
;;    ;; AI21 models
;;    "j2-ultra" '(text-to-text)
;;    "j2-mid" '(text-to-text)
;;    "j2-light" '(text-to-text)
   
;;    ;; Stability models (image generation)
;;    "stable-diffusion-xl-1024-v1-0" '(text-to-image)
;;    "stable-diffusion-xl-1024-v1-1" '(text-to-image)
   
;;    ;; DeepInfra models
;;    "meta-llama/Llama-2-70b-chat-hf" '(text-to-text)
;;    "mistralai/Mixtral-8x7B-Instruct-v0.1" '(text-to-text)
;;    "codellama/CodeLlama-34b-Instruct-hf" '(text-to-text)
   
;;    ;; Ollama models
;;    "llama2" '(text-to-text)
;;    "mistral" '(text-to-text)
;;    "codellama" '(text-to-text)
;;    "neural-chat" '(text-to-text)
;;    "gemma" '(text-to-text)
   
;;    ;; LemonFox AI models
;;    "llama-8b-chat" '(text-to-text)
;;    "llama-70b-chat" '(text-to-text)
;;    "mixtral-chat" '(text-to-text)
   
;;    ;; Novita models (OpenAI compatible)
;;    "gpt-4" '(text-to-text)
;;    "gpt-3.5-turbo" '(text-to-text)))

;; ;; Provider configurations
;; (define provider-configs
;;   (hash
;;    'openai
;;    (provider-config
;;     "https://api.openai.com/v1/chat/completions"
;;     "OPENAI_API_KEY"
;;     (λ (api-key)
;;       (list "Content-Type: application/json"
;;             (format "Authorization: Bearer ~a" api-key)))
;;     (λ (messages system-message model)
;;       (hash 'model (or model "gpt-4")
;;             'messages (cons (hash 'role "system"
;;                                 'content system-message)
;;                           messages)))
;;     (λ (response)
;;       (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content)))

;;    'azure-openai
;;    (provider-config
;;     (format "https://~a.openai.azure.com/openai/deployments/~a/chat/completions?api-version=~a"
;;             (getenv "AZURE_OPENAI_RESOURCE")
;;             (getenv "AZURE_OPENAI_DEPLOYMENT")
;;             (getenv "AZURE_OPENAI_API_VERSION"))
;;     "AZURE_OPENAI_API_KEY"
;;     (λ (api-key)
;;       (list "Content-Type: application/json"
;;             (format "api-key: ~a" api-key)))
;;     (λ (messages system-message model)
;;       (hash 'messages (cons (hash 'role "system"
;;                                 'content system-message)
;;                           messages)))
;;     (λ (response)
;;       (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content)))

;;    'anyscale
;;    (provider-config
;;     "https://api.anyscale.com/v1/chat/completions"
;;     "ANYSCALE_API_KEY"
;;     (λ (api-key)
;;       (list "Content-Type: application/json"
;;             (format "Authorization: Bearer ~a" api-key)))
;;     (λ (messages system-message model)
;;       (hash 'model (or model "mistral-7b-instruct")
;;             'messages (cons (hash 'role "system"
;;                                 'content system-message)
;;                           messages)))
;;     (λ (response)
;;       (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content)))

;;    'google
;;    (provider-config
;;     "https://generativelanguage.googleapis.com/v1/models/gemini-pro:generateContent"
;;     "GOOGLE_API_KEY"
;;     (λ (api-key)
;;       (list "Content-Type: application/json"
;;             (format "x-goog-api-key: ~a" api-key)))
;;     (λ (messages system-message model)
;;       (hash 'contents
;;             (map (λ (msg)
;;                    (hash 'role (if (equal? (hash-ref msg 'role) "user")
;;                                  "user"
;;                                  "model")
;;                          'parts (list (hash 'text (hash-ref msg 'content)))))
;;                  messages)
;;             'generationConfig (hash 'temperature 0.7)))
;;     (λ (response)
;;       (hash-ref (hash-ref (car (hash-ref response 'candidates))
;;                          'content)
;;                 'parts)))

;;    'anthropic
;;    (provider-config
;;     "https://api.anthropic.com/v1/messages"
;;     "ANTHROPIC_API_KEY"
;;     (λ (api-key)
;;       (list "Content-Type: application/json"
;;             (format "x-api-key: ~a" api-key)
;;             "anthropic-version: 2023-06-01"))
;;     (λ (messages system-message model)
;;       (hash 'model (or model "claude-3-opus-20240229")
;;             'max_tokens 4096
;;             'system system-message
;;             'messages messages))
;;     (λ (response)
;;       (hash-ref (car (hash-ref response 'content)) 'text)))

;;    'cohere
;;    (provider-config
;;     "https://api.cohere.ai/v1/chat"
;;     "COHERE_API_KEY"
;;     (λ (api-key)
;;       (list "Content-Type: application/json"
;;             (format "Authorization: Bearer ~a" api-key)))
;;     (λ (messages system-message model)
;;       (hash 'model (or model "command")
;;             'message system-message
;;             'chat_history messages))
;;     (λ (response)
;;       (hash-ref response 'text)))

;;    'together
;;    (provider-config
;;     "https://api.together.xyz/v1/chat/completions"
;;     "TOGETHER_API_KEY"
;;     (λ (api-key)
;;       (list "Content-Type: application/json"
;;             (format "Authorization: Bearer ~a" api-key)))
;;     (λ (messages system-message model)
;;       (hash 'model (or model "mistral-8x7b-instruct-v0.1")
;;             'messages (cons (hash 'role "system"
;;                                 'content system-message)
;;                           messages)))
;;     (λ (response)
;;       (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content)))

;;    'perplexity
;;    (provider-config
;;     "https://api.perplexity.ai/chat/completions"
;;     "PERPLEXITY_API_KEY"
;;     (λ (api-key)
;;       (list "Content-Type: application/json"
;;             (format "Authorization: Bearer ~a" api-key)))
;;     (λ (messages system-message model)
;;       (hash 'model (or model "mixtral-8x7b-instruct")
;;             'messages (cons (hash 'role "system"
;;                                 'content system-message)
;;                           messages)))
;;     (λ (response)
;;       (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content)))

;;    'mistral
;;    (provider-config
;;     "https://api.mistral.ai/v1/chat/completions"
;;     "MISTRAL_API_KEY"
;;     (λ (api-key)
;;       (list "Content-Type: application/json"
;;             (format "Authorization: Bearer ~a" api-key)))
;;     (λ (messages system-message model)
;;       (hash 'model (or model "mistral-medium")
;;             'messages (cons (hash 'role "system"
;;                                 'content system-message)
;;                           messages)))
;;     (λ (response)
;;       (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content)))

;;    'nomic
;;    (provider-config
;;     "https://api.nomic.ai/v1/embeddings"
;;     "NOMIC_API_KEY"
;;     (λ (api-key)
;;       (list "Content-Type: application/json"
;;             (format "Authorization: Bearer ~a" api-key)))
;;     (λ (messages system-message model)
;;       (hash 'model (or model "nomic-embed-text-v1")
;;             'texts (map (λ (msg) (hash-ref msg 'content)) messages)))
;;     (λ (response)
;;       (hash-ref response 'embeddings)))

;;    'ai21
;;    (provider-config
;;     "https://api.ai21.com/studio/v1/complete"
;;     "AI21_API_KEY"
;;     (λ (api-key)
;;       (list "Content-Type: application/json"
;;             (format "Authorization: Bearer ~a" api-key)))
;;     (λ (messages system-message model)
;;       (hash 'model (or model "j2-ultra")
;;             'prompt (string-join 
;;                     (map (λ (msg) (hash-ref msg 'content)) 
;;                          messages))))
;;     (λ (response)
;;       (hash-ref (car (hash-ref response 'completions)) 'data 'text)))

;;    'stability
;;    (provider-config
;;     "https://api.stability.ai/v1/generation"
;;     "STABILITY_API_KEY"
;;     (λ (api-key)
;;       (list "Content-Type: application/json"
;;             (format "Authorization: Bearer ~a" api-key)))
;;     (λ (messages system-message model)
;;       (hash 'model (or model "stable-diffusion-xl-1024-v1-0")
;;             'text_prompts (map (λ (msg) 
;;                                (hash 'text (hash-ref msg 'content)))
;;                              messages)))
;;     (λ (response)
;;       (hash-ref (car (hash-ref response 'artifacts)) 'base64)))

;;    'deepinfra
;;    (provider-config
;;     "https://api.deepinfra.com/v1/inference"
;;     "DEEPINFRA_API_KEY"
;;     (λ (api-key)
;;       (list "Content-Type: application/json"
;;             (format "Authorization: Bearer ~a" api-key)))
;;     (λ (messages system-message model)
;;       (hash 'model (or model "meta-llama/Llama-2-70b-chat-hf")
;;             'input messages))
;;     (λ (response)
;;       (hash-ref response 'generated_text)))

;;    'ollama
;;    (provider-config
;;     "http://localhost:11434/api/chat"
;;     "OLLAMA_API_KEY"
;;     (λ (api-key)
;;       (list "Content-Type: application/json"))
;;     (λ (messages system-message model)
;;       (hash 'model (or model "llama2")
;;             'messages (cons (hash 'role "system"
;;                                 'content system-message)
;;                           messages)))
;;     (λ (response)
;;       (hash-ref response 'message)))
;;     (hash
;;     'moonshot
;;     (provider-config
;;      "https://api.moonshot.cn"
;;      "MOONSHOT_API_KEY"  
;;      (λ (api-key)
;;        (list "Authorization" (format "Bearer ~a" api-key)))
;;      (λ (messages system-message model)
;;        (hash 'model (or model "moonshot-v1-8k") 
;;              'messages (cons (hash 'role "system"
;;                                  'content system-message)
;;                              messages)))
;;      (λ (response)
;;        (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content)))

;;     'siliconflow
;;     (provider-config
;;      "https://api.siliconflow.cn/v1"
;;      "SILICONFLOW_API_KEY"
;;      (λ (api-key)
;;        (list "Authorization" (format "Bearer ~a" api-key)))
;;      (λ (messages system-message model)
;;        (hash 'model (or model "ByteDance/SDXL-Lightning")
;;              'messages (cons (hash 'role "system"
;;                                    'content system-message)
;;                              messages)))
;;      (λ (response)
;;        (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content)))

;;     'lemonfox-ai
;;     (provider-config
;;      "https://api.lemonfox.ai/v1"
;;      "LEMONFOX_API_KEY"
;;      (λ (api-key)
;;        (list "Authorization" (format "Bearer ~a" api-key)))
;;      (λ (messages system-message model)
;;        (hash 'model (or model "zephyr-chat")
;;              'messages (cons (hash 'role "system"
;;                                    'content system-message)
;;                              messages)))
;;      (λ (response)
;;        (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content)))

;;     'deepbricks
;;     (provider-config
;;      "https://api.deepbricks.ai/v1"
;;      "DEEPBRICKS_API_KEY"
;;      (λ (api-key)
;;        (list "Authorization" (format "Bearer ~a" api-key)))
;;      (λ (messages system-message model)
;;        (hash 'model (or model "gpt-4")
;;              'messages (cons (hash 'role "system"
;;                                    'content system-message)
;;                              messages)))
;;      (λ (response)
;;        (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content)))

;;     'voyage
;;     (provider-config
;;      "https://api.voyageai.com/v1"
;;      "VOYAGE_API_KEY"
;;      (λ (api-key)
;;        (list "Authorization" (format "Bearer ~a" api-key)))
;;      (λ (messages system-message model)
;;        (hash 'model (or model "voyage-lite-01")
;;              'messages (cons (hash 'role "system"
;;                                  'content system-message)
;;                            messages)))
;;      (λ (response)
;;        (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content)))

;;    'novita
;;    (provider-config
;;     "https://api.novita.ai/v1/chat/completions"
;;     "NOVITA_API_KEY"
;;     (λ (api-key)
;;       (list "Content-Type: application/json"
;;             (format "Authorization: Bearer ~a" api-key)))
;;     (λ (messages system-message model)
;;       (hash 'model (or model "gpt-4")
;;             'messages (cons (hash 'role "system"
;;                                 'content system-message)
;;                           messages)))
;;     (λ (response)
;;       (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content)))))

;; ;; @brief Get available models for a provider
;; ;; @param provider The provider symbol
;; ;; @returns List of supported model strings
;; ;; @example (get-available-models 'openai)
;; (define/contract (get-available-models provider)
;;   (-> symbol? (listof string?))
;;   (hash-ref provider-models provider empty))

;; ;; @brief Check if a model is valid for a provider
;; ;; @param provider The provider symbol
;; ;; @param model The model string to validate
;; ;; @returns Boolean indicating validity
;; (define/contract (valid-model? provider model)
;;   (-> symbol? string? boolean?)
;;   (member model (get-available-models provider)))

;; ;; @brief Check if a model supports a specific type
;; ;; @param model The model identifier string
;; ;; @param type The type to check
;; ;; @returns Boolean indicating support
;; (define/contract (model-supports-type? model type)
;;   (-> string? symbol? boolean?)
;;   (member type (get-model-types model)))

;; ;; @brief Get all models supporting a specific type for a provider
;; ;; @param provider The provider symbol
;; ;; @param type The desired model type
;; ;; @returns List of model strings supporting the type
;; (define/contract (get-models-by-type provider type)
;;   (-> symbol? symbol? (listof string?))
;;   (filter 
;;    (λ (model)
;;      (model-supports-type? model type))
;;    (get-available-models provider)))  

;; ;; @brief Parse a LLM URN string into a structured representation
;; ;; @param urn-string URN string in format "llm:provider:model"
;; ;; @returns llm-urn struct
;; ;; @example (parse-llm-urn "llm:openai:gpt-4")
;; (define/contract (parse-llm-urn urn-string)
;;   (-> string? llm-urn?)
;;   (match (string-split urn-string ":")
;;     [(list "llm" provider model) 
;;      (llm-urn (string->symbol provider) model)]
;;     [_ (raise-argument-error 'parse-llm-urn
;;                             "URN in format 'llm:provider:model'"
;;                             urn-string)]))

;; ;; @brief Get provider configuration
;; ;; @param urn LLM URN or provider symbol
;; ;; @returns Provider configuration struct
;; ;; @example (get-provider-config 'openai)
;; (define/contract (get-provider-config urn)
;;   (-> (or/c llm-urn? symbol?) provider-config?)
;;   (define provider (if (llm-urn? urn)
;;                       (llm-urn-provider urn)
;;                       urn))
;;   (hash-ref provider-configs provider))


;; ;; @brief Validate a LLM URN
;; ;; @param llm-urn The URN to validate
;; ;; @throws Argument error if provider or model is invalid
;; (define/contract (validate-urn llm-urn)
;;   (-> llm-urn? void?)
;;   (define provider (llm-urn-provider llm-urn))
;;   (define model (llm-urn-model llm-urn))
  
;;   (unless (hash-has-key? provider-configs provider)
;;     (raise-argument-error 
;;      'validate-urn
;;      (format "supported provider (~a)"
;;              (string-join 
;;               (map symbol->string (hash-keys provider-configs)) 
;;               ", "))
;;      provider))
  
;;   (when (and model (not (valid-model? provider model)))
;;     (raise-argument-error 
;;      'validate-urn
;;      (format "supported model for provider ~a (~a)"
;;              provider
;;              (string-join (get-available-models provider) ", "))
;;      model)))

;; (module+ test
;;   (test-case "URN parsing"
;;     (define urn (parse-llm-urn "llm:openai:gpt-4"))
;;     (check-equal? (llm-urn-provider urn) 'openai)
;;     (check-equal? (llm-urn-model urn) "gpt-4"))
  
;;   (test-case "Provider config retrieval"
;;     (define config (get-provider-config 'openai))
;;     (check-pred provider-config? config))
  
;;   (test-case "Model validation"
;;     (check-true (valid-model? 'openai "gpt-4"))
;;     (check-false (valid-model? 'openai "invalid-model"))))
