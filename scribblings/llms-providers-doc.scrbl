#lang scribble/manual

@title[#:tag "llm-providers"]{LLM Providers}

@section{Overview}

This module manages configurations and metadata for various Language Learning Model (LLM) service providers. It handles provider-specific settings, rate limits, features, and model configurations.

@section{Core Functions}

@defproc[(get-provider-config [urn (or/c llm-urn? symbol?)]) 
         provider-config?]{ 
Gets configuration for a provider specified by URN or symbol.

@bold{Parameters:}
@itemlist[
  @item{@racket[urn] - Provider identifier as URN or symbol}
]

@codeblock|{
(get-provider-config 'openai)
(get-provider-config (make-llm-urn 'openai "gpt-4"))
}|
}

@defproc[(get-provider-rate-limits [provider symbol?]) 
         provider-rate-limits?]{ 
Retrieves rate limit settings for a provider.

@codeblock|{
(define limits (get-provider-rate-limits 'openai))
(provider-rate-limits-requests-per-minute limits)
}|
}

@defproc[(get-provider-features [provider symbol?]) 
         (listof symbol?)]{ 
Gets list of features supported by a provider.

@codeblock|{
(get-provider-features 'openai)
; Returns '(streaming function-calling vision tools fine-tuning embedding)
}|
}

@defproc[(get-available-models [provider symbol?]) 
         (listof string?)]{ 
Returns list of available models for a provider.

@codeblock|{
(get-available-models 'openai)
}|
}

@defproc[(valid-model? [provider symbol?]
                      [model string?]) 
         boolean?]{ 
Checks if a model is valid for a provider.

@codeblock|{
(valid-model? 'openai "gpt-4")
}|
}

@section{Provider Configurations}

@defthing[provider-configs hash?]{
Hash table mapping provider symbols to their configurations. Each configuration includes:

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

Supported providers include:
@itemlist[
  @item{OpenAI (@racket['openai])}
  @item{Azure OpenAI (@racket['azure-openai])}
  @item{Anthropic (@racket['anthropic])}
  @item{Google (@racket['google])}
  @item{Cohere (@racket['cohere])}
  @item{Mistral (@racket['mistral])}
  @item{Together (@racket['together])}
  @item{Perplexity (@racket['perplexity])}
  @item{Nomic (@racket['nomic])}
  @item{AI21 (@racket['ai21])}
  @item{Stability (@racket['stability])}
  @item{DeepInfra (@racket['deepinfra])}
  @item{Ollama (@racket['ollama])}
  @item{LemonFox AI (@racket['lemonfox-ai])}
  @item{Moonshot (@racket['moonshot])}
  @item{SiliconFlow (@racket['siliconflow])}
  @item{DeepBricks (@racket['deepbricks])}
  @item{Voyage (@racket['voyage])}
  @item{Novita (@racket['novita])}
]
}

@section{Provider Features}

@defthing[provider-features-table hash?]{
Hash table mapping providers to their supported features. Features include:

@itemlist[
  @item{@racket['streaming] - Streaming response support}
  @item{@racket['function-calling] - Function calling capability}
  @item{@racket['vision] - Image processing capability}
  @item{@racket['tools] - Tool use capability}
  @item{@racket['fine-tuning] - Model fine-tuning support}
  @item{@racket['embedding] - Text embedding support}
]
}

@section{Rate Limits}

@defthing[provider-rate-limits-table hash?]{
Hash table containing rate limit configurations for each provider. Includes:

@itemlist[
  @item{Requests per minute}
  @item{Tokens per minute}
  @item{Concurrent request limit}
]

@codeblock|{
(hash-ref provider-rate-limits-table 'openai)
; Returns (provider-rate-limits 3500 250000 50)
}|
}

@section{Provider Configuration Structure}

@defstruct[provider-config ([endpoint string?]
                           [api-key-env string?]
                           [make-headers (-> string? (listof string?))]
                           [format-request (-> (listof hash?) string? string? hash?)]
                           [parse-response (-> hash? any/c)]
                           [capabilities (listof symbol?)]
                           [api-version string?]
                           [rate-limits provider-rate-limits?]
                           [supports-streaming? boolean?]
                           [count-tokens (-> string? exact-nonnegative-integer?)]
                           [features (listof symbol?)])]{
Represents complete configuration for an LLM provider.

@bold{Fields:}
@itemlist[
  @item{@racket[endpoint] - API endpoint URL}
  @item{@racket[api-key-env] - Environment variable name for API key}
  @item{@racket[make-headers] - Function to generate request headers}
  @item{@racket[format-request] - Function to format request payload}
  @item{@racket[parse-response] - Function to parse API response}
  @item{@racket[capabilities] - List of provider capabilities}
  @item{@racket[api-version] - API version string}
  @item{@racket[rate-limits] - Rate limit configuration}
  @item{@racket[supports-streaming?] - Whether streaming is supported}
  @item{@racket[count-tokens] - Function to count tokens in text}
  @item{@racket[features] - List of supported features}
]
}

@section{Rate Limits Structure}

@defstruct[provider-rate-limits ([requests-per-minute exact-positive-integer?]
                                [tokens-per-minute exact-positive-integer?]
                                [concurrent-requests exact-positive-integer?])]{
Represents rate limit configuration for a provider.

@bold{Fields:}
@itemlist[
  @item{@racket[requests-per-minute] - Maximum requests per minute}
  @item{@racket[tokens-per-minute] - Maximum tokens per minute}
  @item{@racket[concurrent-requests] - Maximum concurrent requests}
]
}
