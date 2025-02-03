#lang scribble/manual

@title[#:tag "llm-types"]{LLM Types and Structures}

@author["Hugo O'Connor"]

@section{Overview}

This module provides core types and structures for LLM (Language Learning Model) interactions,
including provider configurations, model specifications, error handling, and input validation.

@section{Constants}

@defthing[model-types (listof symbol?)]{
List of supported model types:
@itemlist[
  @item{@racket['text-to-text] - Traditional LLMs (input: text, output: text)}
  @item{@racket['text-to-image] - Image generation (input: text, output: image)}
  @item{@racket['image-to-text] - Image understanding (input: image, output: text)}
  @item{@racket['text-to-speech] - TTS (input: text, output: audio)}
  @item{@racket['speech-to-text] - STT (input: audio, output: text)}
  @item{@racket['embedding] - Text embeddings (input: text, output: vector)}
  @item{@racket['multimodal] - Multiple input/output types}
]

@codeblock|{
(require llm-types)
model-types
; => '(text-to-text text-to-image image-to-text 
;     text-to-speech speech-to-text embedding multimodal)
}|
}

@defthing[error-types (listof symbol?)]{
Standard error types for consistent error handling:
@itemlist[
  @item{@racket['rate-limit-error] - Rate limiting errors}
  @item{@racket['authentication-error] - Authentication failures}
  @item{@racket['validation-error] - Input validation errors}
  @item{@racket['context-length-error] - Context length exceeded}
  @item{@racket['timeout-error] - Request timeout errors}
  @item{@racket['api-error] - General API errors}
]
}

@defthing[provider-features (listof symbol?)]{
Supported provider features:
@itemlist[
  @item{@racket['streaming] - Supports streaming responses}
  @item{@racket['function-calling] - Supports function calling}
  @item{@racket['vision] - Supports image input}
  @item{@racket['tools] - Supports tool use}
  @item{@racket['fine-tuning] - Supports model fine-tuning}
  @item{@racket['embedding] - Supports text embeddings}
]
}

@section{Core Structures}

@defstruct[provider-config ([endpoint string?]
                          [api-key-env string?]
                          [headers-fn (-> string? (listof string?))]
                          [format-request-fn (-> (listof hash?) string? string? hash?)]
                          [parse-response-fn (-> hash? any/c)]
                          [supported-types (listof symbol?)]
                          [api-version string?]
                          [rate-limits provider-rate-limits?]
                          [supports-streaming? boolean?]
                          [token-counter (-> string? exact-nonnegative-integer?)]
                          [features (listof symbol?)])]{
Represents configuration for a provider's API.

@codeblock|{
(define config
  (provider-config 
    "https://api.example.com"
    "API_KEY"
    (λ (key) (list (format "Authorization: Bearer ~a" key)))
    (λ (msgs model sys-prompt)
      (hash 'messages msgs 'model model))
    (λ (response) (hash-ref response 'choices))
    '(text-to-text)
    "v1"
    (provider-rate-limits 60 250000 10)
    #t
    (λ (text) (string-length text))
    '(streaming function-calling)))
}|
}

@defstruct[llm-urn ([provider symbol?]
                    [model string?])]{
Unique identifier for LLM models.

@codeblock|{
(define urn (llm-urn 'openai "gpt-4"))
(llm-urn-provider urn) ; => 'openai
(llm-urn-model urn)    ; => "gpt-4"
}|
}

@defstruct[provider-error ([type symbol?]
                          [message string?]
                          [details hash?])]{
Standardized error representation.

@codeblock|{
(define error
  (provider-error 
    'rate-limit-error
    "Too many requests"
    (hash 'retry-after 30)))
}|
}

@defstruct[model-io ([input-types (listof symbol?)]
                     [output-types (listof symbol?)]
                     [max-input-size exact-positive-integer?]
                     [max-output-size exact-positive-integer?])]{
Input/output specifications for models.

@codeblock|{
(define io
  (model-io 
    '(text) 
    '(text) 
    4096 
    4096))
}|
}

@defstruct[model-pricing ([input-price (>=/c 0)]
                         [output-price (>=/c 0)]
                         [currency symbol?])]{
Pricing information for model usage.

@codeblock|{
(define pricing
  (model-pricing 
    0.0015  ; $0.0015 per 1K input tokens
    0.002   ; $0.002 per 1K output tokens
    'USD))
}|
}

@defstruct[provider-rate-limits ([requests-per-minute exact-positive-integer?]
                                [tokens-per-minute exact-positive-integer?]
                                [concurrent-requests exact-positive-integer?])]{
Rate limiting configuration.

@codeblock|{
(define limits
  (provider-rate-limits 
    60      ; 60 requests per minute
    250000  ; 250K tokens per minute
    10))    ; 10 concurrent requests
}|
}

@defstruct[model-metadata ([name string?]
                          [provider symbol?]
                          [capabilities (listof symbol?)]
                          [context-window exact-positive-integer?]
                          [pricing model-pricing?]
                          [io-specs model-io?]
                          [release-date string?]
                          [deprecated? boolean?]
                          [version string?])]{
Comprehensive model metadata.

@codeblock|{
(define metadata
  (model-metadata 
    "gpt-4"
    'openai
    '(text completion chat)
    8192
    (model-pricing 0.03 0.06 'USD)
    (model-io '(text) '(text) 8192 8192)
    "2023-03-14"
    #f
    "1.0"))
}|
}

@section{Input Validation Functions}

@defproc[(valid-text? [content any/c]) boolean?]{
Validates text input. Returns @racket[#t] if @racket[content] is a non-empty string.

@codeblock|{
(valid-text? "hello")     ; => #t
(valid-text? "")          ; => #f
(valid-text? 123)         ; => #f
}|
}

@defproc[(valid-image? [content any/c]) boolean?]{
Validates image input. Returns @racket[#t] if @racket[content] is a byte string.

@codeblock|{
(valid-image? #"image-data")  ; => #t
(valid-image? "not-bytes")    ; => #f
}|
}

@defproc[(valid-audio? [content any/c]) boolean?]{
Validates audio input. Returns @racket[#t] if @racket[content] is a byte string.

@codeblock|{
(valid-audio? #"audio-data")  ; => #t
(valid-audio? "not-bytes")    ; => #f
}|
}

@defproc[(valid-embedding? [content any/c]) boolean?]{
Validates embedding vectors. Returns @racket[#t] if @racket[content] is a non-empty vector.

@codeblock|{
(valid-embedding? (vector 1 2 3))  ; => #t
(valid-embedding? (vector))        ; => #f
(valid-embedding? '(1 2 3))        ; => #f
}|
}

@defproc[(validate-input [content any/c]
                        [type symbol?])
         boolean?]{
Validates input based on type. Supports @racket['text], @racket['image], 
@racket['audio], and @racket['embedding] types.

@codeblock|{
(validate-input "hello" 'text)           ; => #t
(validate-input #"data" 'image)          ; => #t
(validate-input (vector 1 2) 'embedding) ; => #t
(validate-input "data" 'unknown)         ; => #f
}|
}