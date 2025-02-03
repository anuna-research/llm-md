#lang scribble/manual

@title[#:tag "llm-types"]{LLM Types}

@section{Overview}

This module provides type definitions and utilities for working with Language Learning Model (LLM) data structures, including model configurations, response formats, and message types.

@section{Model Configuration Types}

@defstruct[llm-config ([model-name string?]
                       [temperature (real-in 0.0 2.0)]
                       [max-tokens exact-positive-integer?]
                       [top-p (real-in 0.0 1.0)]
                       [frequency-penalty (real-in -2.0 2.0)]
                       [presence-penalty (real-in -2.0 2.0)])]{ 
 Represents configuration settings for an LLM model.
 
 @bold{Fields:}
 @itemlist[
   @item{@racket[model-name] - Name of the LLM model to use}
   @item{@racket[temperature] - Sampling temperature (0.0 to 2.0)}
   @item{@racket[max-tokens] - Maximum number of tokens in the response}
   @item{@racket[top-p] - Nucleus sampling parameter (0.0 to 1.0)}
   @item{@racket[frequency-penalty] - Penalty for frequent token usage (-2.0 to 2.0)}
   @item{@racket[presence-penalty] - Penalty for token presence (-2.0 to 2.0)}
 ]

 @codeblock|{
 (define config 
   (llm-config "gpt-3.5-turbo"
               0.7
               150
               1.0
               0.0
               0.0))
 }|
}

@section{Message Types}

@defstruct[llm-message ([role string?]
                        [content string?])]{ 
 Represents a message in an LLM conversation.
 
 @bold{Fields:}
 @itemlist[
   @item{@racket[role] - Role of the message sender (e.g., "system", "user", "assistant")}
   @item{@racket[content] - Content of the message}
 ]

 @codeblock|{
 (define msg 
   (llm-message "user" 
                "What is the weather like?"))
 }|
}

@defstruct[llm-conversation ([messages (listof llm-message?)]
                            [config llm-config?])]{ 
 Represents an LLM conversation with its configuration.
 
 @bold{Fields:}
 @itemlist[
   @item{@racket[messages] - List of messages in the conversation}
   @item{@racket[config] - Configuration for the conversation}
 ]

 @codeblock|{
 (define conv
   (llm-conversation 
     (list (llm-message "system" "You are helpful.")
           (llm-message "user" "Hello!"))
     config))
 }|
}

@section{Response Types}

@defstruct[llm-response ([content string?]
                         [usage response-usage?]
                         [finish-reason string?])]{ 
 Represents a response from an LLM.
 
 @bold{Fields:}
 @itemlist[
   @item{@racket[content] - The response content}
   @item{@racket[usage] - Token usage statistics}
   @item{@racket[finish-reason] - Reason for response completion}
 ]

 @codeblock|{
 (define response
   (llm-response 
     "The weather is sunny."
     (response-usage 10 20 30)
     "stop"))
 }|
}

@defstruct[response-usage ([prompt-tokens exact-nonnegative-integer?]
                          [completion-tokens exact-nonnegative-integer?]
                          [total-tokens exact-nonnegative-integer?])]{ 
 Represents token usage statistics for an LLM response.
 
 @bold{Fields:}
 @itemlist[
   @item{@racket[prompt-tokens] - Number of tokens in the prompt}
   @item{@racket[completion-tokens] - Number of tokens in the completion}
   @item{@racket[total-tokens] - Total number of tokens used}
 ]

 @codeblock|{
 (define usage 
   (response-usage 50 30 80))
 }|
}

@section{Utility Functions}

@defproc[(make-default-config [#:model model string? "gpt-3.5-turbo"]
                             [#:temperature temp (real-in 0.0 2.0) 0.7]
                             [#:max-tokens max exact-positive-integer? 150])
         llm-config?]{ 
 Creates an LLM configuration with default values.
 
 @bold{Parameters:}
 @itemlist[
   @item{@racket[model] - Model name (default: "gpt-3.5-turbo")}
   @item{@racket[temp] - Temperature (default: 0.7)}
   @item{@racket[max] - Maximum tokens (default: 150)}
 ]

 @codeblock|{
 (define default-config 
   (make-default-config))
 
 (define custom-config
   (make-default-config 
     #:model "gpt-4"
     #:temperature 0.5
     #:max-tokens 200))
 }|
}

@defproc[(copy-config [config llm-config?]
                      [#:temperature temp (or/c (real-in 0.0 2.0) #f) #f]
                      [#:max-tokens max (or/c exact-positive-integer? #f) #f])
         llm-config?]{ 
 Creates a copy of an LLM configuration with optional modifications.
 
 @bold{Parameters:}
 @itemlist[
   @item{@racket[config] - Original configuration to copy}
   @item{@racket[temp] - Optional new temperature value}
   @item{@racket[max] - Optional new max tokens value}
 ]

 @codeblock|{
 (define original-config 
   (make-default-config))
 
 (define modified-config
   (copy-config original-config
                #:temperature 0.8))
 }|
}

@section{Predicate Functions}

@defproc[(valid-role? [role string?]) boolean?]{ 
 Checks if a role string is valid for LLM messages.
 
 Valid roles are: "system", "user", "assistant"

 @codeblock|{
 (valid-role? "system") ; => #t
 (valid-role? "invalid") ; => #f
 }|
}

@defproc[(valid-finish-reason? [reason string?]) boolean?]{ 
 Checks if a finish reason is valid for LLM responses.
 
 Valid reasons are: "stop", "length", "content_filter"

 @codeblock|{
 (valid-finish-reason? "stop") ; => #t
 (valid-finish-reason? "unknown") ; => #f
 }|
}

@defproc[(validate-config! [config llm-config?]) void?]{ 
 Validates an LLM configuration, raising an error if invalid.
 
 Checks:
 @itemlist[
   @item{Model name is non-empty}
   @item{Temperature is within valid range}
   @item{Max tokens is positive}
   @item{Penalties are within valid ranges}
 ]

 @codeblock|{
 (define config (make-default-config))
 (validate-config! config) ; => void or error
 }|
}