#lang racket

;; @title LLM Types and Structures
;; @description Core types and structures for LLM interactions
;; @author Hugo O'Connor
;; @version 1.0

(require racket/contract)

(provide (contract-out
          ;; Constants
          [model-types (listof symbol?)]
          [error-types (listof symbol?)]
          [provider-features (listof symbol?)]
          ;; Structures
          (struct provider-config
                  ([endpoint string?] [api-key-env string?]
                                      [headers-fn (-> string? (listof string?))]
                                      [format-request-fn (-> (listof hash?) string? string? hash?)]
                                      [parse-response-fn (-> hash? any/c)]
                                      [supported-types (listof symbol?)]
                                      [api-version string?]
                                      [rate-limits provider-rate-limits?]
                                      [supports-streaming? boolean?]
                                      [token-counter (-> string? exact-nonnegative-integer?)]
                                      [features (listof symbol?)]))
          (struct llm-urn ([provider symbol?] [model string?]))
          (struct provider-error ([type symbol?] [message string?] [details hash?]))
          (struct model-io
                  ([input-types (listof symbol?)] [output-types (listof symbol?)]
                                                  [max-input-size exact-positive-integer?]
                                                  [max-output-size exact-positive-integer?]))
          (struct model-pricing ([input-price (>=/c 0)] [output-price (>=/c 0)] [currency symbol?]))
          (struct provider-rate-limits
                  ([requests-per-minute exact-positive-integer?]
                   [tokens-per-minute exact-positive-integer?]
                   [concurrent-requests exact-positive-integer?]))
          (struct model-metadata
                  ([name string?] [provider symbol?]
                                  [capabilities (listof symbol?)]
                                  [context-window exact-positive-integer?]
                                  [pricing model-pricing?]
                                  [io-specs model-io?]
                                  [release-date string?]
                                  [deprecated? boolean?]
                                  [version string?]))
          ;; Validation Functions
          [valid-text? (-> any/c boolean?)]
          [valid-image? (-> any/c boolean?)]
          [valid-audio? (-> any/c boolean?)]
          [valid-embedding? (-> any/c boolean?)]
          [validate-input (-> any/c symbol? boolean?)]))

;; @section Type Definitions
;; @brief Defines supported model types and their purposes

;; @struct provider-config
;; @brief Configuration for a provider's API
;; @field endpoint API endpoint URL
;; @field api-key-env Environment variable name for API key
;; @field headers-fn Function to generate request headers
;; @field format-request-fn Function to format request payload
;; @field parse-response-fn Function to parse provider response
;; @field supported-types Supported model types
;; @field api-version API version string
;; @field rate-limits Rate limiting configuration
;; @field supports-streaming? Whether streaming is supported
;; @field token-counter Function to count tokens
;; @field features Supported features
(struct provider-config
        (endpoint api-key-env
                  headers-fn
                  format-request-fn
                  parse-response-fn
                  supported-types
                  api-version
                  rate-limits
                  supports-streaming?
                  token-counter
                  features)
  #:transparent)

;; @constant model-types
;; @brief List of supported model types
(define model-types
  '(text-to-text ; Traditional LLMs (input: text, output: text)
    text-to-image ; Image generation (input: text, output: image)
    image-to-text ; Image understanding (input: image, output: text)
    text-to-speech ; TTS (input: text, output: audio)
    speech-to-text ; STT (input: audio, output: text)
    embedding ; Text embeddings (input: text, output: vector)
    multimodal)) ; Multiple input/output types

;; @constant error-types
;; @brief Standard error types for consistent error handling
(define error-types
  '(rate-limit-error authentication-error
                     validation-error
                     context-length-error
                     timeout-error
                     api-error))

;; @constant provider-features
;; @brief Supported provider features
(define provider-features
  '(streaming ; Supports streaming responses
    function-calling ; Supports function calling
    vision ; Supports image input
    tools ; Supports tool use
    fine-tuning ; Supports model fine-tuning
    embedding ; Supports text embeddings
    batch-processing)) ; Supports batch processing

;; @section Core Structures

;; @struct llm-urn
;; @brief Unique identifier for LLM models
;; @field provider The provider symbol (e.g., 'openai)
;; @field model The specific model identifier
(struct llm-urn (provider model) #:transparent)

;; @struct provider-error
;; @brief Standardized error representation
;; @field type Error type from error-types
;; @field message Human-readable error message
;; @field details Additional error context
(struct provider-error (type message details) #:transparent)

;; @struct model-io
;; @brief Input/output specifications for models
;; @field input-types List of supported input types
;; @field output-types List of supported output types
;; @field max-input-size Maximum input size in tokens
;; @field max-output-size Maximum output size in tokens
(struct model-io (input-types output-types max-input-size max-output-size) #:transparent)

;; @struct model-pricing
;; @brief Pricing information for model usage
;; @field input-price Cost per 1K tokens for input
;; @field output-price Cost per 1K tokens for output
;; @field currency Currency symbol (e.g., 'USD)
(struct model-pricing (input-price output-price currency) #:transparent)

;; @struct provider-rate-limits
;; @brief Rate limiting configuration
;; @field requests-per-minute Maximum requests per minute
;; @field tokens-per-minute Maximum tokens per minute
;; @field concurrent-requests Maximum concurrent requests
(struct provider-rate-limits (requests-per-minute tokens-per-minute concurrent-requests)
  #:transparent)

;; @struct model-metadata
;; @brief Comprehensive model metadata
(struct model-metadata
        (name provider capabilities context-window pricing io-specs release-date deprecated? version)
  #:transparent)

;; @section Input Validation

;; @function valid-text?
;; @brief Validates text input
;; @param content The content to validate
;; @return Boolean indicating validity
(define/contract (valid-text? content)
  (-> any/c boolean?)
  (and (string? content) (not (string=? content ""))))

;; @function valid-image?
;; @brief Validates image input
;; @param content The content to validate
;; @return Boolean indicating validity
(define/contract (valid-image? content)
  (-> any/c boolean?)
  (bytes? content))

;; @function valid-audio?
;; @brief Validates audio input
;; @param content The content to validate
;; @return Boolean indicating validity
(define/contract (valid-audio? content)
  (-> any/c boolean?)
  (bytes? content))

;; @function valid-embedding?
;; @brief Validates embedding vectors
;; @param content The content to validate
;; @return Boolean indicating validity
(define/contract (valid-embedding? content)
  (-> any/c boolean?)
  (and (vector? content) (> (vector-length content) 0)))

;; @function validate-input
;; @brief Validates input based on type
;; @param content The content to validate
;; @param type The type to validate against
;; @return Boolean indicating validity
(define/contract (validate-input content type)
  (-> any/c symbol? boolean?)
  (case type
    [(text) (valid-text? content)]
    [(image) (valid-image? content)]
    [(audio) (valid-audio? content)]
    [(embedding) (valid-embedding? content)]
    [else #f]))

;; @section Tests
(module+ test
  (require rackunit)

  (test-case "Input Validation"
    (check-true (valid-text? "hello"))
    (check-false (valid-text? ""))
    (check-false (valid-text? 123))

    (check-true (valid-image? #"image-data"))
    (check-false (valid-image? "not-bytes"))

    (check-true (valid-embedding? (vector 1 2 3)))
    (check-false (valid-embedding? (vector)))
    (check-false (valid-embedding? '(1 2 3))))

  (test-case "Structure Creation"
    (define urn (llm-urn 'openai "gpt-4"))
    (check-equal? (llm-urn-provider urn) 'openai)
    (check-equal? (llm-urn-model urn) "gpt-4")

    (define error (provider-error 'rate-limit-error "Too many requests" (hash 'retry-after 30)))
    (check-equal? (provider-error-type error) 'rate-limit-error)

    (define io (model-io '(text) '(text) 4096 4096))
    (check-equal? (model-io-input-types io) '(text))))
