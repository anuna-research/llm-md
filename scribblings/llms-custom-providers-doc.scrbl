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

@subsection{Provider and Model Reference Functions}

@defproc[(lookup-provider-by-reference [ref-name symbol?]) (or/c symbol? #f)]{
 Looks up a provider symbol by its reference name. Returns the provider symbol or @racket[#f] if not found.
 
 @codeblock|{
 (define provider-config 
   (hash "name" "test-provider"
         "endpoint" "https://api.test.com/v1/chat"
         "api_key_env" "TEST_API_KEY"
         "reference" "my-provider"))
 
 (register-custom-provider! provider-config)
 (lookup-provider-by-reference 'my-provider) ; => 'test-provider
 }|
}

@defproc[(lookup-model-by-reference [ref-name symbol?]) (or/c string? #f)]{
 Looks up a model name by its reference name. Returns the model name or @racket[#f] if not found.
 
 @codeblock|{
 (define model-config 
   (hash "name" "test-model"
         "context_window" 16384
         "reference" "my-model"))
 
 (register-custom-model! 'test-provider model-config)
 (lookup-model-by-reference 'my-model) ; => "test-model"
 }|
}

@subsection{Configuration Extraction Functions}

@defproc[(extract-request-parameters [toml-data hash?]) (or/c hash? #f)]{
 Extracts request parameters from TOML data. Returns a hash of request parameters with symbol keys or an empty hash if not found.
 
 @codeblock|{
 (define toml-data 
   (hash "request_parameters" 
         (hash "temperature" 0.7
               "max_tokens" 1024
               "thinking" (hash "enabled" #t))))
 
 (extract-request-parameters toml-data)
 ; => #hash((temperature . 0.7)
 ;         (max_tokens . 1024)
 ;         (thinking . #hash((enabled . #t))))
 }|
}

@defproc[(extract-providers-list [toml-data hash?]) (or/c (listof hash?) #f)]{
 Extracts providers list from TOML data. Returns a list of provider configurations or @racket[#f].
 
 @codeblock|{
 (define toml-data 
   (hash "providers" 
         (list (hash "name" "provider1"
                    "endpoint" "https://api1.test.com")
               (hash "name" "provider2"
                    "endpoint" "https://api2.test.com"))))
 
 (extract-providers-list toml-data)
 }|
}

@defproc[(extract-models-list [toml-data hash?]) (or/c (listof hash?) #f)]{
 Extracts models list from TOML data. Returns a list of model configurations or @racket[#f].
 
 @codeblock|{
 (define toml-data 
   (hash "models" 
         (list (hash "name" "model1"
                    "context_window" 8192)
               (hash "name" "model2"
                    "context_window" 16384))))
 
 (extract-models-list toml-data)
 }|
}

@subsection{Helper Functions}

@defproc[(string-keys->symbol-keys [h hash?]) hash?]{
 Recursively converts all string keys in a hash table to symbol keys.
 
 @codeblock|{
 (define h (hash "temperature" 0.7
                 "nested" (hash "enabled" #t)))
 
 (string-keys->symbol-keys h)
 ; => #hash((temperature . 0.7)
 ;         (nested . #hash((enabled . #t))))
 }|
}

@defproc[(get-hash-value [h hash?] [key any/c] [default any/c]) any/c]{
 Safely gets a value from a hash with different key formats (string/symbol).
 
 @codeblock|{
 (define h (hash 'temperature 0.7
                 "max_tokens" 1024))
 
 (get-hash-value h 'temperature 0.5) ; => 0.7
 (get-hash-value h "max_tokens" 512) ; => 1024
 (get-hash-value h 'unknown 0) ; => 0
 }|
}

@section{Request Formatting and Response Parsing}

@defproc[(create-request-format-fn [base-fn procedure?] [provider-sym symbol?]) procedure?]{
 Creates a request format function that incorporates custom parameters.
 
 @codeblock|{
 (define my-base-fn 
   (lambda (messages system-message model)
     (hash 'messages messages
           'model model
           'system_message system-message)))
 
 (define enhanced-fn 
   (create-request-format-fn my-base-fn 'test-provider))
 }|
}

@defproc[(create-response-parser [response-path string?]) procedure?]{
 Creates a response parser function based on a path expression.
 
 @codeblock|{
 (define parser 
   (create-response-parser "choices[0].message.content"))
 
 (define response 
   (hash 'choices 
         (list (hash 'message 
                    (hash 'content "Hello world")))))
 
 (parser response) ; => "Hello world"
 }|
}

@section{Default Functions}

@defproc[(default-headers-fn [api-key string?]) (listof string?)]{
 Default function for generating request headers.
 
 @codeblock|{
 (default-headers-fn "sk-1234")
 ; => (list "Content-Type: application/json"
 ;         "Authorization: Bearer sk-1234")
 }|
}

@defproc[(default-request-format-fn [messages (listof hash?)]
                                  [system-message string?]
                                  [model string?]) hash?]{
 Default function for formatting request payload.
 
 @codeblock|{
 (default-request-format-fn 
   (list (hash 'role "user" 'content "Hi"))
   "Be helpful"
   "gpt-4")
 }|
}

@defproc[(default-response-parse-fn [response hash?]) string?]{
 Default function for parsing response data with fallbacks for common formats.
 
 @codeblock|{
 (define response 
   (hash 'choices 
         (list (hash 'message 
                    (hash 'content "Hello")))))
 
 (default-response-parse-fn response) ; => "Hello"
 }|
}

@defproc[(default-token-counter-fn [text string?]) exact-nonnegative-integer?]{
 Default function for counting tokens in text (simple approximation).
 
 @codeblock|{
 (default-token-counter-fn "Hello, world!") ; => 4
 }|
}

@section{Provider Templates}

The module includes built-in templates for common API patterns:

@itemize[
@item{@bold{openai-like}: For OpenAI-compatible APIs with the following defaults:
  @codeblock|{
  (hash 'headers-fn
        (lambda (api-key)
          (list "Content-Type: application/json"
                (format "Authorization: Bearer ~a" api-key)))
        'request-format-fn
        (lambda (messages system-message model)
          (hash 'model model
                'messages (cons (hash 'role "system"
                                    'content system-message)
                              messages)))
        'response-parse-fn
        (lambda (response)
          (hash-ref (hash-ref (car (hash-ref response 'choices)) 
                            'message) 
                  'content)))
  }|
}

@item{@bold{anthropic-like}: For Anthropic-compatible APIs with the following defaults:
  @codeblock|{
  (hash 'headers-fn
        (lambda (api-key)
          (list "Content-Type: application/json"
                (format "x-api-key: ~a" api-key)
                "anthropic-version: 2023-06-01"))
        'request-format-fn
        (lambda (messages system-message model)
          (hash 'model model
                'max_tokens 4096
                'system system-message
                'messages
                (for/list ([msg messages])
                  (hash 'role (if (equal? (hash-ref msg 'role) 
                                        "assistant")
                                "assistant"
                                "user")
                        'content (hash-ref msg 'content)))))
        'response-parse-fn
        (lambda (response)
          (cond
            [(hash-has-key? response 'completion)
             (hash-ref response 'completion)]
            [(hash-has-key? response 'content)
             (hash-ref (car (hash-ref response 'content)) 
                      'text)]
            [else "Error: Unable to parse response"])))
  }|
}
]

@section{Rate Limits}

@defstruct[provider-rate-limits ([requests_per_minute exact-nonnegative-integer?]
                                [tokens_per_minute exact-nonnegative-integer?]
                                [concurrent_requests exact-nonnegative-integer?])]{
 Structure defining provider rate limits.
 
 @codeblock|{
 (provider-rate-limits 1000 100000 20)
 }|
}