#lang racket

(provide (all-defined-out))

;; Base I/O types
(define model-types
  '(text-to-text       ; Traditional LLMs (input: text, output: text)
    text-to-image      ; Image generation (input: text, output: image)
    image-to-text      ; Image understanding (input: image, output: text)
    text-to-speech     ; TTS (input: text, output: audio)
    speech-to-text     ; STT (input: audio, output: text)
    embedding          ; Text embeddings (input: text, output: vector)
    multimodal))       ; Multiple input/output types

;; Error types for consistent error handling
(define error-types
  '(rate-limit-error
    authentication-error
    validation-error
    context-length-error
    timeout-error
    api-error))

;; Provider features
(define provider-features
  '(streaming          ; Supports streaming responses
    function-calling   ; Supports function calling
    vision            ; Supports image input
    tools             ; Supports tool use
    fine-tuning       ; Supports model fine-tuning
    embedding))       ; Supports text embeddings

;; Basic structures
(struct llm-urn (provider model) #:transparent)
(struct provider-error (type message details) #:transparent)
(struct model-io (input-types output-types max-input-size max-output-size) #:transparent)
(struct model-pricing (input-price output-price currency) #:transparent)
(struct provider-rate-limits (requests-per-minute tokens-per-minute concurrent-requests) #:transparent)

;; Comprehensive model metadata
(struct model-metadata (name
                       provider
                       capabilities
                       context-window
                       pricing
                       io-specs
                       release-date
                       deprecated?
                       version)
  #:transparent)

;; Enhanced provider configuration
(struct provider-config (endpoint 
                        api-key-env 
                        headers-fn 
                        format-fn 
                        parse-fn
                        [model-types #:auto]
                        [api-version #:auto]
                        [rate-limits #:auto]
                        [supports-streaming? #:auto]
                        [token-counter #:auto]
                        [features #:auto])
  #:transparent)

;; Input validation predicates
(define (valid-text? content)
  (and (string? content) (not (string=? content ""))))

(define (valid-image? content)
  (bytes? content))

(define (valid-audio? content)
  (bytes? content))

(define (valid-embedding? content)
  (and (vector? content) (> (vector-length content) 0)))

;; Type validation
(define/contract (validate-input content type)
  (-> any/c symbol? boolean?)
  (case type
    [(text) (valid-text? content)]
    [(image) (valid-image? content)]
    [(audio) (valid-audio? content)]
    [(embedding) (valid-embedding? content)]
    [else #f]))
