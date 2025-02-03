#lang scribble/manual

@title[#:tag "llm-utils"]{LLM Utilities}

@section{Overview}

This module provides utility functions for working with Language Learning Models (LLMs), including string manipulation, rate limiting, error handling, and general helper functions.

@section{String Manipulation}

@defproc[(trim-string [input string?]) string?]{ 
 Removes leading and trailing whitespace from a string.
 
 @codeblock|{
 (trim-string "  hello world  ") ; => "hello world"
 }|
}

@defproc[(normalize-text [input string?]) string?]{ 
 Normalizes text by trimming whitespace and converting to lowercase.
 
 @codeblock|{
 (normalize-text "  Hello World  ") ; => "hello world"
 }|
}

@defproc[(tokenize-text [input string?]) (listof string?)]{ 
 Splits text into a list of tokens.
 
 @codeblock|{
 (tokenize-text "hello world") ; => '("hello" "world")
 }|
}

@section{Rate Limiting}

@defproc[(make-rate-limiter [requests-per-minute exact-positive-integer?]) rate-limiter?]{ 
 Creates a new rate limiter with specified requests per minute.
 
 @codeblock|{
 (define limiter (make-rate-limiter 60))
 }|
}

@defproc[(wait-for-rate-limit [limiter rate-limiter?]) void?]{ 
 Blocks until a request can be made according to the rate limit.
 
 @codeblock|{
 (define limiter (make-rate-limiter 60))
 (wait-for-rate-limit limiter)
 }|
}

@defproc[(with-rate-limiting [limiter rate-limiter?]
                            [thunk (-> any)]) 
         any]{ 
 Executes a thunk with rate limiting applied.
 
 @codeblock|{
 (define limiter (make-rate-limiter 60))
 (with-rate-limiting limiter
   (λ () (make-api-request)))
 }|
}

@section{Error Handling}

@defproc[(with-llm-error-handling [thunk (-> any)]
                                 [#:retry-count retry-count exact-nonnegative-integer? 3]
                                 [#:backoff-ms backoff-ms exact-positive-integer? 1000])
         any]{ 
 Executes a thunk with automatic retries and exponential backoff.
 
 @codeblock|{
 (with-llm-error-handling
   (λ () (make-api-request))
   #:retry-count 5
   #:backoff-ms 2000)
 }|
}

@defstruct[(exn:fail:llm exn:fail) ([message string?]
                                   [context hash?])]{ 
 Represents an LLM-specific exception with additional context.
 
 @codeblock|{
 (raise (exn:fail:llm 
         "API request failed"
         (make-hash '((status . 429)))
         (current-continuation-marks)))
 }|
}

@section{Caching}

@defproc[(cache-result! [key any/c]
                       [value any/c]
                       [#:ttl ttl exact-nonnegative-integer? 3600]) 
         void?]{ 
 Caches a result with optional time-to-live in seconds.
 
 @codeblock|{
 (cache-result! 'api-response 
                "cached data"
                #:ttl 7200)
 }|
}

@defproc[(get-cached-result [key any/c]) 
         (or/c any/c #f)]{ 
 Retrieves a cached result, returns #f if not found or expired.
 
 @codeblock|{
 (get-cached-result 'api-response)
 }|
}

@defproc[(clear-cache!) void?]{ 
 Clears all cached results.
 
 @codeblock|{
 (clear-cache!)
 }|
}

@section{Logging}

@defproc[(log-llm-event [event-type symbol?]
                        [message string?]
                        [#:data data hash? (hash)]) 
         void?]{ 
 Logs an LLM-related event with optional structured data.
 
 @codeblock|{
 (log-llm-event 'api-request 
                "Making API call"
                #:data (hash 'model "gpt-3.5-turbo"))
 }|
}

@section{Validation}

@defproc[(validate-prompt [prompt string?]
                         [#:max-length max-length exact-positive-integer? 4096]) 
         boolean?]{ 
 Validates a prompt string against constraints.
 
 @codeblock|{
 (validate-prompt "User prompt" 
                 #:max-length 2048)
 }|
}

@defproc[(validate-response [response string?]
                           [#:min-length min-length exact-nonnegative-integer? 1]
                           [#:max-length max-length exact-positive-integer? 4096]) 
         boolean?]{ 
 Validates an LLM response against constraints.
 
 @codeblock|{
 (validate-response "Model response"
                   #:min-length 10
                   #:max-length 2048)
 }|
}

@section{Parameters}

@defparam[current-cache-ttl seconds exact-nonnegative-integer? #:value 3600]{ 
 Parameter for the default cache time-to-live in seconds.
}

@defparam[current-rate-limiter limiter (or/c rate-limiter? #f) #:value #f]{ 
 Parameter for the current rate limiter instance.
}

@defparam[current-log-level level symbol? #:value 'info]{ 
 Parameter for the current logging level.
}

@section{Helper Functions}

@defproc[(format-prompt [template string?]
                       [args any/c] ...) 
         string?]{ 
 Formats a prompt template with provided arguments.
 
 @codeblock|{
 (format-prompt "Hello ~a" "world")
 }|
}

@defproc[(ensure-string [value any/c]) 
         string?]{ 
 Converts any value to its string representation.
 
 @codeblock|{
 (ensure-string 42) ; => "42"
 (ensure-string #t) ; => "#t"
 }|
}

@defproc[(compute-token-count [text string?]) 
         exact-nonnegative-integer?]{ 
 Estimates the number of tokens in a text string.
 
 @codeblock|{
 (compute-token-count "Hello, world!")
 }|
}