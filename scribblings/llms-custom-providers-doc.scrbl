#lang scribble/manual

@(require (for-label racket/base
                    racket/contract
                    racket/hash
                    racket/string))

@title[]{Custom LLM Provider Configuration}
@author{Anuna Research}

@section{Overview}

The custom provider module enables dynamic registration of user-defined LLM providers and models. This system allows users to configure and use new providers and models without modifying the core code of LLM-MD.

@section{API Reference}

@subsection{Provider Registration Functions}

@defproc[(register-custom-provider! [config-hash hash?]) (or/c symbol? #f)]{
 Registers a custom provider from TOML configuration. Takes a hash table containing provider configuration and returns the registered provider symbol or @racket[#f] on error.
 
 Required configuration fields:
 @itemlist[
   @item{@racket["name"] - Provider name (string)}
   @item{@racket["endpoint"] - API endpoint URL (string)}
   @item{@racket["api_key_env"] - Environment variable name containing the API key (string)}
 ]
 
 Optional configuration fields:
 @itemlist[
   @item{@racket["template"] - Template name for common API patterns (string, one of: "openai-like", "anthropic-like")}
   @item{@racket["response_path"] - Path to extract from response (e.g., "choices[0].message.content")}
   @item{@racket["supported_types"] - List of supported content types (default: '("text-to-text"))}
   @item{@racket["api_version"] - API version string (default: "2024-01")}
   @item{@racket["supports_streaming"] - Boolean indicating streaming support (default: #t)}
   @item{@racket["features"] - List of supported features (default: '("streaming"))}
   @item{@racket["rate_limits"] - Hash with rate limiting configuration}
 ]
 
 @codeblock|{
 ;; Example usage
 (define provider-config 
   (hash "name" "custom-provider"
         "endpoint" "https://api.example.com/v1/chat"
         "api_key_env" "CUSTOM_API_KEY"
         "template" "openai-like"))
 
 (register-custom-provider! provider-config)
 }|
}

@defproc[(register-custom-model! [provider-sym symbol?] [config-hash hash?]) (or/c string? #f)]{
 Registers a custom model for a provider. Takes a provider symbol and a hash table containing model configuration, and returns the model name or @racket[#f] on error.
 
 Required configuration fields:
 @itemlist[
   @item{@racket["name"] - Model name (string)}
 ]
 
 Optional configuration fields:
 @itemlist[
   @item{@racket["context_window"] - Maximum context window size (number, default: 8192)}
   @item{@racket["capabilities"] - List of model capabilities (default: '("text-to-text"))}
   @item{@racket["io-types"] - List of supported input/output types (default: '("text"))}
   @item{@racket["release_date"] - Release date string (default: "2024-01-01")}
   @item{@racket["version"] - Model version string (default: "1.0")}
   @item{@racket["pricing"] - Hash with pricing information}
 ]
 
 @codeblock|{
 ;; Example usage
 (define model-config 
   (hash "name" "custom-model"
         "context_window" 16384
         "pricing" (hash "input_price" 0.001
                         "output_price" 0.002
                         "currency" "USD")))
 
 (register-custom-model! 'custom-provider model-config)
 }|
}

@defproc[(extract-providers-from-context [toml-data hash?]) void?]{
 Extracts and registers providers and models from context TOML data. This function examines the provided hash for provider and model definitions and registers them automatically.
 
 The function looks for the following sections in the TOML data:
 @itemlist[
   @item{@racket["provider"] - A single provider configuration}
   @item{@racket["model"] - A single model configuration}
   @item{@racket["providers"] - A list of provider configurations}
   @item{@racket["models"] - A list of model configurations}
 ]
 
 @codeblock|{
 ;; Example usage
 (define context-toml
   (hash "provider" (hash "name" "custom-provider"
                         "endpoint" "https://api.example.com/v1/chat"
                         "api_key_env" "CUSTOM_API_KEY")
         "models" (list (hash "name" "model-a"
                             "provider" "custom-provider"
                             "context_window" 16384)
                       (hash "name" "model-b"
                             "provider" "custom-provider"
                             "context_window" 32768))))
 
 (extract-providers-from-context context-toml)
 }|
}

@defproc[(remove-custom-provider! [provider-sym symbol?]) boolean?]{
 Removes a custom provider and all its associated models. Returns @racket[#t] if the provider was found and removed, @racket[#f] otherwise.
 
 @codeblock|{
 ;; Example usage
 (remove-custom-provider! 'custom-provider)
 }|
}

@defproc[(remove-custom-model! [model-name string?]) boolean?]{
 Removes a custom model. Returns @racket[#t] if the model was found and removed, @racket[#f] otherwise.
 
 @codeblock|{
 ;; Example usage
 (remove-custom-model! "custom-model")
 }|
}

@subsection{Provider and Model Information Functions}

@defproc[(list-custom-providers) (listof symbol?)]{
 Lists all registered custom providers.
 
 @codeblock|{
 ;; Example usage
 (list-custom-providers) ; => '(custom-provider-1 custom-provider-2)
 }|
}

@defproc[(list-custom-models [provider-sym symbol?]) (listof string?)]{
 Lists all registered custom models for a provider.
 
 @codeblock|{
 ;; Example usage
 (list-custom-models 'custom-provider) ; => '("model-a" "model-b")
 }|
}

@subsection{Configuration Extraction Functions}

@defproc[(extract-provider-config [toml-data hash?]) (or/c hash? #f)]{
 Extracts provider configuration from TOML data. Returns a hash of provider configuration or @racket[#f] if not found.
 
 @codeblock|{
 ;; Example usage
 (define toml-data 
   (hash "provider" (hash "name" "custom-provider"
                         "endpoint" "https://api.example.com/v1/chat"
                         "api_key_env" "CUSTOM_API_KEY")))
 
 (extract-provider-config toml-data)
 }|
}

@defproc[(extract-model-config [toml-data hash?]) (or/c hash? #f)]{
 Extracts model configuration from TOML data. Returns a hash of model configuration or @racket[#f] if not found.
 
 @codeblock|{
 ;; Example usage
 (define toml-data 
   (hash "model" (hash "name" "custom-model"
                      "context_window" 16384)))
 
 (extract-model-config toml-data)
 }|
}

@section{Internal Helper Functions}

The module also provides several internal helper functions that support the public API. These functions handle tasks such as response parsing, validation, and template management.

@defproc[(create-response-parser [response-path string?]) procedure?]{
 Creates a response parser function based on a path expression. Takes a path string (e.g., "choices[0].message.content") and returns a function that extracts content from response objects following that path.
 
 @codeblock|{
 ;; Example usage
 (define parser (create-response-parser "data.results[0].content"))
 (define response (hash 'data (hash 'results (list (hash 'content "Hello")))))
 (parser response) ; => "Hello"
 }|
}

@defproc[(validate-provider-config [config-hash hash?]) (or/c string? #f)]{
 Validates provider configuration. Returns an error message string or @racket[#f] if the configuration is valid.
}

@defproc[(validate-model-config [config-hash hash?]) (or/c string? #f)]{
 Validates model configuration. Returns an error message string or @racket[#f] if the configuration is valid.
}

@section{Provider Templates}

The module includes built-in templates for common API patterns:

@itemlist[
  @item{@bold{openai-like} - Template for OpenAI-compatible APIs}
  @item{@bold{anthropic-like} - Template for Anthropic Claude-compatible APIs}
]

These templates provide default implementations for:
@itemlist[
  @item{Headers generation}
  @item{Request formatting}
  @item{Response parsing}
]

@section{Example: Registering a Custom Provider and Model}

@codeblock|{
;; 1. Create provider configuration
(define provider-config 
  (hash "name" "my-custom-llm"
        "endpoint" "https://api.my-llm-service.com/v1/chat"
        "api_key_env" "MY_LLM_API_KEY"
        "template" "openai-like"))

;; 2. Register the provider
(define provider-sym (register-custom-provider! provider-config))

;; 3. Create model configuration
(define model-config 
  (hash "name" "my-custom-model"
        "context_window" 32768
        "capabilities" '("text-to-text" "function-calling")
        "pricing" (hash "input_price" 0.0005
                        "output_price" 0.0015
                        "currency" "USD")))

;; 4. Register the model
(register-custom-model! provider-sym model-config)

;; 5. Now the custom provider and model can be used with LLM-MD
}|