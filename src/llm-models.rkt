#lang racket

(require "llm-types.rkt"
         racket/contract
         racket/string)

(provide
 (contract-out
  [model-context-windows (hash/c string? exact-nonnegative-integer?)]
  [model-pricing-table (hash/c string? model-pricing?)]
  [provider-models (hash/c symbol? (listof string?))]
  [model-capabilities (hash/c string? model-metadata?)]
  [provider-configs (hash/c symbol? provider-config?)]
  [model-families (hash/c symbol? (listof string?))]))

;; @title LLM Models Configuration
;; @description Provides configurations and metadata for various LLM models and providers
;; @author Hugo O'Connor, Anuna Research
;; @version 1.0

;; @section Model Context Windows
;; Defines the maximum context window size (in tokens) for each model
(define model-context-windows
  (hash
   ;; OpenAI Models
   "gpt-4" 8192
   "gpt-4-turbo-preview" 128000
   "gpt-3.5-turbo" 16385
   
   ;; Anthropic Models
   "claude-3-opus-20240229" 200000
   "claude-3-sonnet-20240229" 200000
   "claude-3-haiku-20240229" 200000
   
   ;; Google Models
   "gemini-pro" 32768
   "gemini-pro-vision" 32768
   
   ;; Mistral Models
   "mistral-tiny" 32768
   "mistral-small" 32768
   "mistral-medium" 32768
   "mistral-large" 32768))

;; @section Model Pricing
;; Defines pricing information per 1K tokens for input and output
(define model-pricing-table
  (hash
   ;; OpenAI Pricing
   "gpt-4" (model-pricing 0.03 0.06 'USD)
   "gpt-4-turbo-preview" (model-pricing 0.01 0.03 'USD)
   "gpt-3.5-turbo" (model-pricing 0.0005 0.0015 'USD)
   
   ;; Anthropic Pricing
   "claude-3-opus-20240229" (model-pricing 0.015 0.075 'USD)
   "claude-3-sonnet-20240229" (model-pricing 0.003 0.015 'USD)
   "claude-3-haiku-20240229" (model-pricing 0.00025 0.00125 'USD)))

;; @section Provider Models
;; Maps providers to their available models
(define provider-models
  (hash 
   'openai '("gpt-4" "gpt-4-turbo-preview" "gpt-3.5-turbo")
   'azure-openai '("gpt-4" "gpt-35-turbo" "gpt-4-turbo")
   'anthropic '("claude-3-opus-20240229" "claude-3-sonnet-20240229" "claude-3-haiku-20240229")
   'google '("gemini-pro" "gemini-pro-vision" "chat-bison")
   'mistral '("mistral-tiny" "mistral-small" "mistral-medium" "mistral-large")))

;; @section Model Capabilities
;; Defines detailed metadata and capabilities for each model
(define model-capabilities
  (hash
   "gpt-4" 
   (model-metadata
    "gpt-4"
    'openai
    '(text-to-text)
    8192
    (hash-ref model-pricing-table "gpt-4")
    (model-io '(text) '(text) 8192 8192)
    "2023-03-14"
    #f
    "1.0")

   "claude-3-opus-20240229"
   (model-metadata
    "claude-3-opus-20240229"
    'anthropic
    '(text-to-text image-to-text multimodal)
    200000
    (hash-ref model-pricing-table "claude-3-opus-20240229")
    (model-io '(text image) '(text) 200000 200000)
    "2024-02-29"
    #f
    "3.0")))

;; @section Provider Configurations
;; Defines API configurations and handlers for each provider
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
      (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content)))

   'anthropic
   (provider-config
    "https://api.anthropic.com/v1/messages"
    "ANTHROPIC_API_KEY"
    (λ (api-key)
      (list "Content-Type: application/json"
            (format "x-api-key: ~a" api-key)
            "anthropic-version: 2023-06-01"))
    (λ (messages system-message model)
      (hash 'model (or model "claude-3-opus-20240229")
            'max_tokens 4096
            'system system-message
            'messages messages))
    (λ (response)
      (hash-ref (car (hash-ref response 'content)) 'text)))))

;; @section Model Families
;; Groups related models into families
(define model-families
  (hash
   'gpt (list "gpt-4" "gpt-4-turbo-preview" "gpt-3.5-turbo")
   'claude (list "claude-3-opus-20240229" "claude-3-sonnet-20240229" "claude-3-haiku-20240229")
   'gemini (list "gemini-pro" "gemini-pro-vision")
   'mistral (list "mistral-tiny" "mistral-small" "mistral-medium" "mistral-large")
   'llama (list "llama2" "llama-2-70b-chat" "codellama")))

;; Helper Functions

;; @function get-model-context-window
;; @param model-id String identifying the model
;; @return The context window size for the given model
;; @raises exn:fail if model not found
(define/contract (get-model-context-window model-id)
  (-> string? exact-nonnegative-integer?)
  (hash-ref model-context-windows model-id
            (λ () (error 'get-model-context-window
                        "Unknown model: ~a" model-id))))

;; @function get-model-pricing
;; @param model-id String identifying the model
;; @return The pricing information for the given model
;; @raises exn:fail if model not found
(define/contract (get-model-pricing model-id)
  (-> string? model-pricing?)
  (hash-ref model-pricing-table model-id
            (λ () (error 'get-model-pricing
                        "Unknown model: ~a" model-id))))

;; Tests
(module+ test
  (require rackunit)
  
  (test-case "Model Context Windows"
    (check-equal? (hash-ref model-context-windows "gpt-4") 8192)
    (check-equal? (hash-ref model-context-windows "claude-3-opus-20240229") 200000))
  
  (test-case "Model Pricing"
    (let ([gpt4-pricing (hash-ref model-pricing-table "gpt-4")])
      (check-equal? (model-pricing-input gpt4-pricing) 0.03)
      (check-equal? (model-pricing-output gpt4-pricing) 0.06)
      (check-equal? (model-pricing-currency gpt4-pricing) 'USD)))
  
  (test-case "Provider Models"
    (check-true (member "gpt-4" (hash-ref provider-models 'openai)))
    (check-true (member "claude-3-opus-20240229" (hash-ref provider-models 'anthropic))))
  
  (test-case "Model Capabilities"
    (let ([gpt4-metadata (hash-ref model-capabilities "gpt-4")])
      (check-equal? (model-metadata-provider gpt4-metadata) 'openai)
      (check-equal? (model-metadata-context-window gpt4-metadata) 8192)))
  
  (test-case "Helper Functions"
    (check-equal? (get-model-context-window "gpt-4") 8192)
    (check-exn exn:fail? (λ () (get-model-context-window "nonexistent-model")))))
