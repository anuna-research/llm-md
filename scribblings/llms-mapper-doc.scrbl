#lang scribble/manual

@title[#:tag "llm-mapper"]{LLM Mapper}

@section{Overview}

This module provides functionality for mapping inputs to Language Learning Models (LLMs) and managing their responses. It includes utilities for batching requests, handling rate limits, and managing different LLM providers.

@section{Core Functions}

@defproc[(map-to-llm [inputs (listof string?)]
                     [#:model model-name string? "gpt-3.5-turbo"]
                     [#:system-prompt system-prompt string? "You are a helpful assistant."]
                     [#:temperature temperature (real-in 0.0 2.0) 0.7]
                     [#:batch-size batch-size exact-positive-integer? 20]
                     [#:max-retries max-retries exact-nonnegative-integer? 3])
         (listof string?)]{ 
 Maps a list of inputs to LLM responses using the specified model.
 
 @bold{Parameters:}
 @itemlist[
   @item{@racket[inputs] - List of input strings to process}
   @item{@racket[model-name] - Name of the LLM model to use}
   @item{@racket[system-prompt] - System prompt for the LLM}
   @item{@racket[temperature] - Sampling temperature for responses}
   @item{@racket[batch-size] - Number of requests to process in parallel}
   @item{@racket[max-retries] - Maximum number of retries for failed requests}
 ]

 @codeblock|{
 (define inputs 
   '("What is 2+2?" 
     "What is the capital of France?"))
 
 (define responses 
   (map-to-llm inputs
               #:model "gpt-3.5-turbo"
               #:system-prompt "You are a helpful teacher."
               #:temperature 0.5))
 }|
}

@defproc[(batch-process [inputs (listof string?)]
                       [processor (-> string? string?)]
                       [batch-size exact-positive-integer?])
         (listof string?)]{ 
 Processes inputs in batches using the provided processor function.
 
 @bold{Parameters:}
 @itemlist[
   @item{@racket[inputs] - List of input strings to process}
   @item{@racket[processor] - Function that processes a single input}
   @item{@racket[batch-size] - Size of each batch}
 ]

 @codeblock|{
 (define (my-processor input)
   (string-append "Processed: " input))
 
 (define results 
   (batch-process 
     '("input1" "input2" "input3")
     my-processor
     2))
 }|
}

@section{Rate Limiting}

@defproc[(with-rate-limit [thunk (-> any)]
                         [#:requests-per-minute rpm exact-positive-integer?])
         any]{ 
 Executes a thunk with rate limiting applied.
 
 @bold{Parameters:}
 @itemlist[
   @item{@racket[thunk] - The function to execute}
   @item{@racket[rpm] - Maximum requests per minute}
 ]

 @codeblock|{
 (with-rate-limit
   (λ () (map-to-llm inputs))
   #:requests-per-minute 60)
 }|
}

@section{Error Handling}

@defproc[(with-llm-error-handling [thunk (-> any)]
                                 [#:on-error handler (-> string? any) raise])
         any]{ 
 Executes a thunk with LLM-specific error handling.
 
 @bold{Parameters:}
 @itemlist[
   @item{@racket[thunk] - The function to execute}
   @item{@racket[handler] - Error handling function}
 ]

 @codeblock|{
 (with-llm-error-handling
   (λ () (map-to-llm inputs))
   #:on-error (λ (err) 
                (log-error err)
                'default-value))
 }|
}

@section{Response Processing}

@defproc[(process-llm-response [response string?]
                              [#:format format (or/c 'text 'json 'markdown) 'text])
         any]{ 
 Processes an LLM response into the specified format.
 
 @bold{Parameters:}
 @itemlist[
   @item{@racket[response] - Raw response from the LLM}
   @item{@racket[format] - Desired output format}
 ]

 @codeblock|{
 (define formatted-response
   (process-llm-response 
     "Response text"
     #:format 'json))
 }|
}

@section{Configuration}

@defproc[(configure-llm-client! [#:api-key api-key string?]
                               [#:organization org (or/c string? #f) #f]
                               [#:base-url url (or/c string? #f) #f])
         void?]{ 
 Configures the LLM client with the provided settings.
 
 @bold{Parameters:}
 @itemlist[
   @item{@racket[api-key] - API key for the LLM service}
   @item{@racket[org] - Optional organization identifier}
   @item{@racket[url] - Optional base URL for the API}
 ]

 @codeblock|{
 (configure-llm-client!
   #:api-key "sk-..."
   #:organization "org-...")
 }|
}

@section{Parameters}

@defparam[current-llm-client client llm-client?]{ 
 Parameter for the current LLM client instance.
}

@defparam[current-rate-limiter limiter rate-limiter?]{ 
 Parameter for the current rate limiter instance.
}

@section{Structs}

@defstruct[llm-client ([api-key string?]
                       [organization (or/c string? #f)]
                       [base-url string?])]{ 
 Represents a configured LLM client.
}

@defstruct[rate-limiter ([requests-per-minute exact-positive-integer?]
                         [last-request-time exact-integer?]
                         [request-count exact-nonnegative-integer?])]{ 
 Represents a rate limiter configuration.
}

@defstruct[(exn:fail:llm exn:fail) ([message string?]
                                    [response (or/c hash? #f)])]{ 
 Represents an LLM-specific exception.
}