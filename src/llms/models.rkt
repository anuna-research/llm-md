#lang racket

(require "types.rkt"
         racket/contract
         racket/string)

(provide (contract-out [model-context-windows (hash/c string? exact-nonnegative-integer?)]
                       [model-pricing-table (hash/c string? model-pricing?)]
                       [provider-models (hash/c symbol? (listof string?))]
                       [model-capabilities (hash/c string? model-metadata?)]
                       [model-families (hash/c symbol? (listof string?))]))

;; @title LLM Models Configuration
;; @description Provides configurations and metadata for various LLM models and providers
;; @author Hugo O'Connor, Anuna Research
;; @version 1.0

;; @section Model Context Windows
;; Defines the maximum context window size (in tokens) for each model
(define model-context-windows
  ;; OpenAI Models
  (hash "gpt-4"
        8192
        "gpt-4o-2024-08-06"
        128000
        "gpt-4-turbo-preview"
        128000
        "gpt-3.5-turbo"
        16385
        "o3-mini-2025-01-31"
        200000
        "o1-mini-2024-09-12"
        128000
        "o1-2024-12-17"
        200000
        ;; Anthropic Models - Claude 4
        "claude-opus-4-20250514"
        200000
        "claude-sonnet-4-20250514"
        200000
        ;; Anthropic Models - Claude 3.7
        "claude-3-7-sonnet-20250219"
        200000
        ;; Anthropic Models - Claude 3.5
        "claude-3-5-sonnet-20241022"
        200000
        "claude-3-5-haiku-20241022"
        200000
        "claude-3-5-sonnet-20240620"
        200000
        ;; Anthropic Models - Claude 3
        "claude-3-haiku-20240307"
        200000
        "claude-3-opus-20240229"
        200000
        "claude-3-sonnet-20240229"
        200000
        ;; Anthropic Models - Claude 2
        "claude-2.1"
        200000
        "claude-2.0"
        100000
        ;; Google Models
        "gemini-pro"
        32768
        "gemini-pro-vision"
        32768
        ;; Mistral Models
        "mistral-tiny"
        32768
        "mistral-small"
        32768
        "mistral-medium"
        32768
        "mistral-large"
        32768))

;; @section Model Pricing
;; Defines pricing information per 1K tokens for input and output
(define model-pricing-table
  ;; OpenAI Pricing
  (hash "gpt-4"
        (model-pricing 0.03 0.06 'USD)
        "gpt-4-turbo-preview"
        (model-pricing 0.01 0.03 'USD)
        "gpt-4o-2024-08-06"
        (model-pricing 0.025 0.1 'USD)
        "gpt-3.5-turbo"
        (model-pricing 0.0005 0.0015 'USD)
        "o3-mini-2025-01-31"
        (model-pricing 0.0011 0.0044 'USD)
        ;; Anthropic Pricing - Claude 4
        "claude-opus-4-20250514"
        (model-pricing 0.015 0.075 'USD)
        "claude-sonnet-4-20250514"
        (model-pricing 0.003 0.015 'USD)
        ;; Anthropic Pricing - Claude 3.7
        "claude-3-7-sonnet-20250219"
        (model-pricing 0.003 0.015 'USD)
        ;; Anthropic Pricing - Claude 3.5
        "claude-3-5-sonnet-20241022"
        (model-pricing 0.003 0.015 'USD)
        "claude-3-5-haiku-20241022"
        (model-pricing 0.0008 0.004 'USD)
        "claude-3-5-sonnet-20240620"
        (model-pricing 0.003 0.015 'USD)
        ;; Anthropic Pricing - Claude 3
        "claude-3-haiku-20240307"
        (model-pricing 0.00025 0.00125 'USD)
        "claude-3-opus-20240229"
        (model-pricing 0.015 0.075 'USD)
        "claude-3-sonnet-20240229"
        (model-pricing 0.003 0.015 'USD)
        ;; Anthropic Pricing - Claude 2
        "claude-2.1"
        (model-pricing 0.008 0.024 'USD)
        "claude-2.0"
        (model-pricing 0.008 0.024 'USD)))

;; @section Provider Models
;; Maps providers to their available models
(define provider-models
  (hash 'openai
        '("o4-mini-2025-04-16" "gpt-4.1-2025-04-14"
                               "gpt-4.1-nano-2025-04-14"
                               "o3-2025-04-16"
                               "gpt-4"
                               "gpt-4-turbo-preview"
                               "gpt-image-1"
                               "gpt-4o-2024-08-06"
                               "gpt-3.5-turbo"
                               "o3-mini-2025-01-31"
                               "gpt-4o-mini-2024-07-18"
                               "o1-pro-2025-03-19"
                               "o1-2024-12-17"
                               "o1-mini-2024-09-12")
        'azure-openai
        '("gpt-4" "gpt-35-turbo" "gpt-4-turbo")
        'anthropic
        '("claude-opus-4-20250514" "claude-sonnet-4-20250514"
                                   "claude-3-7-sonnet-20250219"
                                   "claude-3-5-sonnet-20241022"
                                   "claude-3-5-haiku-20241022"
                                   "claude-3-5-sonnet-20240620"
                                   "claude-3-haiku-20240307"
                                   "claude-3-opus-20240229"
                                   "claude-3-sonnet-20240229"
                                   "claude-2.1"
                                   "claude-2.0")
        'google
        '("gemini-pro" "gemini-pro-vision" "chat-bison")
        'mistral
        '("mistral-tiny" "mistral-small" "mistral-medium" "mistral-large")))

;; @section Model Capabilities
;; Defines detailed metadata and capabilities for each model
(define model-capabilities
  (hash "gpt-4"
        (model-metadata "gpt-4"
                        'openai
                        '(text-to-text)
                        8192
                        (hash-ref model-pricing-table "gpt-4")
                        (model-io '(text) '(text) 8192 8192)
                        "2023-03-14"
                        #f
                        "1.0")
        ;; Claude 4 Models
        "claude-opus-4-20250514"
        (model-metadata "claude-opus-4-20250514"
                        'anthropic
                        '(text-to-text image-to-text multimodal)
                        200000
                        (hash-ref model-pricing-table "claude-opus-4-20250514")
                        (model-io '(text image) '(text) 200000 200000)
                        "2025-05-14"
                        #f
                        "4.0")
        "claude-sonnet-4-20250514"
        (model-metadata "claude-sonnet-4-20250514"
                        'anthropic
                        '(text-to-text image-to-text multimodal)
                        200000
                        (hash-ref model-pricing-table "claude-sonnet-4-20250514")
                        (model-io '(text image) '(text) 200000 200000)
                        "2025-05-14"
                        #f
                        "4.0")
        ;; Claude 3.7 Models
        "claude-3-7-sonnet-20250219"
        (model-metadata "claude-3-7-sonnet-20250219"
                        'anthropic
                        '(text-to-text image-to-text multimodal)
                        200000
                        (hash-ref model-pricing-table "claude-3-7-sonnet-20250219")
                        (model-io '(text image) '(text) 200000 200000)
                        "2025-02-19"
                        #f
                        "3.7")
        ;; Claude 3.5 Models
        "claude-3-5-sonnet-20241022"
        (model-metadata "claude-3-5-sonnet-20241022"
                        'anthropic
                        '(text-to-text image-to-text multimodal)
                        200000
                        (hash-ref model-pricing-table "claude-3-5-sonnet-20241022")
                        (model-io '(text image) '(text) 200000 200000)
                        "2024-10-22"
                        #f
                        "3.5")
        "claude-3-5-haiku-20241022"
        (model-metadata "claude-3-5-haiku-20241022"
                        'anthropic
                        '(text-to-text image-to-text multimodal)
                        200000
                        (hash-ref model-pricing-table "claude-3-5-haiku-20241022")
                        (model-io '(text image) '(text) 200000 200000)
                        "2024-10-22"
                        #f
                        "3.5")
        "claude-3-5-sonnet-20240620"
        (model-metadata "claude-3-5-sonnet-20240620"
                        'anthropic
                        '(text-to-text image-to-text multimodal)
                        200000
                        (hash-ref model-pricing-table "claude-3-5-sonnet-20240620")
                        (model-io '(text image) '(text) 200000 200000)
                        "2024-06-20"
                        #f
                        "3.5")
        ;; Claude 3 Models
        "claude-3-haiku-20240307"
        (model-metadata "claude-3-haiku-20240307"
                        'anthropic
                        '(text-to-text image-to-text multimodal)
                        200000
                        (hash-ref model-pricing-table "claude-3-haiku-20240307")
                        (model-io '(text image) '(text) 200000 200000)
                        "2024-03-07"
                        #f
                        "3.0")
        "claude-3-opus-20240229"
        (model-metadata "claude-3-opus-20240229"
                        'anthropic
                        '(text-to-text image-to-text multimodal)
                        200000
                        (hash-ref model-pricing-table "claude-3-opus-20240229")
                        (model-io '(text image) '(text) 200000 200000)
                        "2024-02-29"
                        #f
                        "3.0")
        "claude-3-sonnet-20240229"
        (model-metadata "claude-3-sonnet-20240229"
                        'anthropic
                        '(text-to-text image-to-text multimodal)
                        200000
                        (hash-ref model-pricing-table "claude-3-sonnet-20240229")
                        (model-io '(text image) '(text) 200000 200000)
                        "2024-02-29"
                        #f
                        "3.0")
        ;; Claude 2 Models
        "claude-2.1"
        (model-metadata "claude-2.1"
                        'anthropic
                        '(text-to-text)
                        200000
                        (hash-ref model-pricing-table "claude-2.1")
                        (model-io '(text) '(text) 200000 200000)
                        "2023-11-21"
                        #f
                        "2.1")
        "claude-2.0"
        (model-metadata "claude-2.0"
                        'anthropic
                        '(text-to-text)
                        100000
                        (hash-ref model-pricing-table "claude-2.0")
                        (model-io '(text) '(text) 100000 100000)
                        "2023-07-11"
                        #f
                        "2.0")))

;; @section Model Families
;; Groups related models into families
(define model-families
  (hash 'gpt
        (list "gpt-4" "gpt-4-turbo-preview" "gpt-3.5-turbo")
        'claude
        (list "claude-opus-4-20250514"
              "claude-sonnet-4-20250514"
              "claude-3-7-sonnet-20250219"
              "claude-3-5-sonnet-20241022"
              "claude-3-5-haiku-20241022"
              "claude-3-5-sonnet-20240620"
              "claude-3-haiku-20240307"
              "claude-3-opus-20240229"
              "claude-3-sonnet-20240229"
              "claude-2.1"
              "claude-2.0")
        'gemini
        (list "gemini-pro" "gemini-pro-vision")
        'mistral
        (list "mistral-tiny" "mistral-small" "mistral-medium" "mistral-large")
        'llama
        (list "llama2" "llama-2-70b-chat" "codellama")))

;; Helper Functions

;; @function get-model-context-window
;; @param model-id String identifying the model
;; @return The context window size for the given model
;; @raises exn:fail if model not found
(define/contract (get-model-context-window model-id)
  (-> string? exact-nonnegative-integer?)
  (hash-ref model-context-windows
            model-id
            (λ () (error 'get-model-context-window "Unknown model: ~a" model-id))))

;; @function get-model-pricing
;; @param model-id String identifying the model
;; @return The pricing information for the given model
;; @raises exn:fail if model not found
(define/contract (get-model-pricing model-id)
  (-> string? model-pricing?)
  (hash-ref model-pricing-table
            model-id
            (λ () (error 'get-model-pricing "Unknown model: ~a" model-id))))

;; Tests
(module+ test
  (require rackunit)

  (define (member? value lst)
    (cond
      [(empty? lst) #f]
      [(equal? (first lst) value) #t]
      [else (member? value (rest lst))]))

  (test-case "Model Context Windows"
    (check-equal? (hash-ref model-context-windows "gpt-4") 8192)
    (check-equal? (hash-ref model-context-windows "claude-3-opus-20240229") 200000))

  (test-case "Model Pricing"
    (let ([gpt4-pricing (hash-ref model-pricing-table "gpt-4")])
      (check-equal? (model-pricing-input-price gpt4-pricing) 0.03)
      (check-equal? (model-pricing-output-price gpt4-pricing) 0.06)
      (check-equal? (model-pricing-currency gpt4-pricing) 'USD)))

  (test-case "Provider Models"
    (check-true (member? "gpt-4" (hash-ref provider-models 'openai)))
    (check-true (member? "claude-3-opus-20240229" (hash-ref provider-models 'anthropic))))

  (test-case "Model Capabilities"
    (let ([gpt4-metadata (hash-ref model-capabilities "gpt-4")])
      (check-equal? (model-metadata-provider gpt4-metadata) 'openai)
      (check-equal? (model-metadata-context-window gpt4-metadata) 8192)))

  (test-case "Helper Functions"
    (check-equal? (get-model-context-window "gpt-4") 8192)
    (check-exn exn:fail? (λ () (get-model-context-window "nonexistent-model")))))
