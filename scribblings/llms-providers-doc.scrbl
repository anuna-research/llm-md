#lang scribble/manual

@require[racket/sandbox scribble/eval]

@(define evaluator (make-base-eval))

@title[#:tag "llm-providers"]{LLM Providers}

@section{Overview}

This module manages configurations and metadata for various Language Learning Model (LLM) service providers. It provides a centralized system for handling provider-specific settings, rate limits, API configurations, and model capabilities.

@section{Core Provider Functions}

@defproc[(get-provider-config [urn (or/c llm-urn? symbol?)]) 
         provider-config?]{ 
  Gets configuration for a provider specified by URN or symbol.
  
  If a URN is provided, extracts the provider from it. If the provider is not found,
  raises an error with a descriptive message.
  
  @examples[#:eval evaluator
    (eval:alts 
     (get-provider-config 'openai)
     (void))
    (eval:alts 
     (get-provider-config (make-llm-urn 'openai "gpt-4"))
     (void))
  ]
}

@defproc[(get-provider-rate-limits [provider symbol?]) 
         provider-rate-limits?]{ 
  Retrieves rate limit settings for a provider.
  
  Returns a @racket[provider-rate-limits] structure containing the provider's 
  requests per minute, tokens per minute, and concurrent request limits.
  
  @examples[#:eval evaluator
    (eval:alts 
     (define limits (get-provider-rate-limits 'openai))
     (void))
    (eval:alts 
     (provider-rate-limits-requests-per-minute limits)
     3500)
  ]
}

@defproc[(get-provider-features [provider symbol?]) 
         (listof symbol?)]{ 
  Gets list of features supported by a provider.
  
  Returns an empty list if the provider is not found in the features table.
  
  @examples[#:eval evaluator
    (eval:alts 
     (get-provider-features 'openai)
     '(streaming function-calling vision tools fine-tuning embedding))
    (eval:alts 
     (get-provider-features 'anthropic)
     '(streaming vision tools))
  ]
}

@defproc[(get-available-models [provider symbol?]) 
         (listof string?)]{ 
  Returns list of available models for a provider.
  
  @examples[#:eval evaluator
    (eval:alts 
     (get-available-models 'anthropic)
     '("claude-3-opus-20240229" "claude-3-sonnet-20240229" "claude-3-haiku-20240229"))
  ]
}

@defproc[(valid-model? [provider symbol?]
                      [model string?]) 
         boolean?]{ 
  Checks if a model is valid for a provider.
  
  Returns @racket[#t] if the model is in the provider's list of available models,
  otherwise returns @racket[#f].
  
  @examples[#:eval evaluator
    (eval:alts 
     (valid-model? 'openai "gpt-4")
     #t)
    (eval:alts 
     (valid-model? 'anthropic "invalid-model")
     #f)
  ]
}

@section{Provider Configurations}

@defthing[provider-configs (hash/c symbol? provider-config?)]{
  Hash table mapping provider symbols to their configurations.
  
  Each configuration includes:
  
  @itemlist[
    @item{API endpoint URL}
    @item{API key environment variable name}
    @item{Header generation function}
    @item{Request formatting function}
    @item{Response parsing function}
    @item{Supported capabilities}
    @item{API version}
    @item{Rate limits}
    @item{Streaming support flag}
    @item{Token counting function}
    @item{Supported features}
  ]
  
  @bold{Featured Providers:}
  
  @itemlist[
    @item{@racket['openai] - OpenAI API (GPT models)}
    @item{@racket['anthropic] - Anthropic API (Claude models)}
    @item{@racket['google] - Google API (Gemini models)}
    @item{@racket['mistral] - Mistral AI API}
    @item{@racket['azure-openai] - Azure OpenAI Service}
  ]
  
  @bold{Additional Supported Providers:}
  
  Cohere, Together, Perplexity, Nomic, AI21, Stability, DeepInfra, Ollama, LemonFox AI,
  Moonshot, SiliconFlow, DeepBricks, Voyage, and Novita.
}

@section{Enhanced Anthropic Support}

The Anthropic provider configuration includes specialized handling for Claude models:

@itemlist[
  @item{Proper versioning with @racket["anthropic-version: 2023-06-01"] header}
  @item{Role handling that correctly maps between standard and Anthropic-specific formats}
  @item{Comprehensive response parsing that handles different Claude response formats}
  @item{Improved token counting that better approximates Claude's tokenization}
  @item{Full streaming support for incremental responses}
]

@section{Provider Data Structures}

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
  Represents complete configuration for an LLM provider.
  
  @bold{Fields:}
  @itemlist[
    @item{@racket[endpoint] - API endpoint URL}
    @item{@racket[api-key-env] - Environment variable name for API key}
    @item{@racket[headers-fn] - Function that generates request headers given an API key}
    @item{@racket[format-request-fn] - Function that formats messages, system prompt, and model into a request payload}
    @item{@racket[parse-response-fn] - Function that extracts content from provider responses}
    @item{@racket[supported-types] - List of model types supported by the provider}
    @item{@racket[api-version] - API version string}
    @item{@racket[rate-limits] - Rate limit configuration}
    @item{@racket[supports-streaming?] - Whether the provider supports streaming responses}
    @item{@racket[token-counter] - Function that estimates token count for a given text}
    @item{@racket[features] - List of special features supported by the provider}
  ]
}

@defstruct[provider-rate-limits ([requests-per-minute exact-positive-integer?]
                                [tokens-per-minute exact-positive-integer?]
                                [concurrent-requests exact-positive-integer?])]{
  Represents rate limit configuration for a provider.
  
  @bold{Fields:}
  @itemlist[
    @item{@racket[requests-per-minute] - Maximum number of requests allowed per minute}
    @item{@racket[tokens-per-minute] - Maximum number of tokens that can be processed per minute}
    @item{@racket[concurrent-requests] - Maximum number of concurrent requests allowed}
  ]
  
  @examples[#:eval evaluator
    (eval:alts 
     (define openai-limits (provider-rate-limits 3500 250000 50))
     (void))
    (eval:alts 
     (define anthropic-limits (provider-rate-limits 5000 300000 100))
     (void))
  ]
}

@section{Provider Features}

@defthing[provider-features-table (hash/c symbol? (listof symbol?))]{
  Hash table mapping providers to their supported features.
  
  @bold{Common Features:}
  @itemlist[
    @item{@racket['streaming] - Support for streaming responses (incremental generation)}
    @item{@racket['function-calling] - Support for function calling/tool use}
    @item{@racket['vision] - Support for image/visual inputs}
    @item{@racket['tools] - Support for tool use}
    @item{@racket['fine-tuning] - Support for model fine-tuning}
    @item{@racket['embedding] - Support for generating embeddings/vectors}
  ]
  
  @examples[#:eval evaluator
    (eval:alts 
     (hash-ref provider-features-table 'openai)
     '(streaming function-calling vision tools fine-tuning embedding))
    (eval:alts 
     (hash-ref provider-features-table 'anthropic)
     '(streaming vision tools))
  ]
}

@section{Provider Rate Limits}

@defthing[provider-rate-limits-table (hash/c symbol? provider-rate-limits?)]{
  Hash table containing rate limit configurations for each provider.
  
  @examples[#:eval evaluator
    (eval:alts 
     (hash-ref provider-rate-limits-table 'openai)
     (void))
    (eval:alts 
     (hash-ref provider-rate-limits-table 'anthropic)
     (void))
  ]
}

@section{Example Usage}

Creating a custom request to a provider:

@codeblock|{
;; Get the Anthropic provider configuration
(define anthropic-config (get-provider-config 'anthropic))

;; Extract components from the config
(define endpoint (provider-config-endpoint anthropic-config))
(define headers-fn (provider-config-headers-fn anthropic-config))
(define format-request (provider-config-format-request-fn anthropic-config))

;; Build a request
(define messages (list (hash 'role "user" 'content "Hello, Claude!")))
(define system-message "You are Claude, a helpful AI assistant.")
(define request-data (format-request messages system-message "claude-3-opus-20240229"))

;; Check if provider supports streaming
(define supports-streaming? (provider-config-supports-streaming? anthropic-config))
}|

Checking model compatibility:

@codeblock|{
;; Check if a model is valid for a provider
(define valid? (valid-model? 'anthropic "claude-3-opus-20240229"))

;; Get all models for a provider
(define all-models (get-available-models 'anthropic))

;; Get rate limits
(define rate-limits (get-provider-rate-limits 'anthropic))
(define max-rpm (provider-rate-limits-requests-per-minute rate-limits))
}|