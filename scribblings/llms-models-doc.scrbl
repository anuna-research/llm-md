#lang scribble/manual

@title[#:tag "llm-models"]{LLM Models}

@section{Overview}

This module provides implementations and interfaces for different Large Language Models (LLMs). It handles model management, configuration, and interaction with various LLM providers.

@section{Model Configuration}

@defproc[(configure-model! [model-name string?]
                          [#:temperature temp (real-in 0.0 2.0) 0.7]
                          [#:max-tokens max-tokens exact-positive-integer? 150]
                          [#:top-p top-p (real-in 0.0 1.0) 1.0]
                          [#:presence-penalty presence (real-in -2.0 2.0) 0.0]
                          [#:frequency-penalty frequency (real-in -2.0 2.0) 0.0])
         void?]{
Configures settings for a specific model.

@bold{Parameters:}
@itemlist[
  @item{@racket[model-name] - Name of the model to configure}
  @item{@racket[temp] - Temperature for response sampling}
  @item{@racket[max-tokens] - Maximum tokens in response}
  @item{@racket[top-p] - Top-p sampling parameter}
  @item{@racket[presence] - Presence penalty}
  @item{@racket[frequency] - Frequency penalty}
]

@codeblock|{
(configure-model! "gpt-3.5-turbo"
                 #:temperature 0.8
                 #:max-tokens 200)
}|
}

@section{Model Management}

@defproc[(register-model! [name string?]
                         [config model-config?])
         void?]{
Registers a new model with the specified configuration.

@codeblock|{
(define config 
  (make-model-config 
    #:provider 'openai
    #:capabilities '(chat completion)))

(register-model! "gpt-4" config)
}|
}

@defproc[(get-model-config [name string?])
         (or/c model-config? #f)]{
Retrieves the configuration for a specified model.

@codeblock|{
(define config (get-model-config "gpt-3.5-turbo"))
}|
}

@defproc[(list-available-models)
         (listof string?)]{
Returns a list of all registered model names.

@codeblock|{
(define models (list-available-models))
}|
}

@section{Model Interaction}

@defproc[(generate-completion [model string?]
                             [prompt string?]
                             [#:temperature temp (real-in 0.0 2.0) 0.7])
         string?]{
Generates a completion using the specified model.

@codeblock|{
(define response 
  (generate-completion 
    "gpt-3.5-turbo"
    "Translate to French: Hello, world!"
    #:temperature 0.5))
}|
}

@defproc[(generate-chat-completion [model string?]
                                  [messages (listof message?)]
                                  [#:temperature temp (real-in 0.0 2.0) 0.7])
         string?]{
Generates a chat completion using the specified model.

@codeblock|{
(define messages 
  (list (make-message "system" "You are a helpful assistant.")
        (make-message "user" "What's the weather?")))

(define response 
  (generate-chat-completion 
    "gpt-3.5-turbo"
    messages
    #:temperature 0.5))
}|
}

@section{Model Structures}

@defstruct[model-config ([provider symbol?]
                        [capabilities (listof symbol?)]
                        [api-version string?]
                        [default-temperature (real-in 0.0 2.0)]
                        [default-max-tokens exact-positive-integer?])]{
Represents a model's configuration and capabilities.

@bold{Fields:}
@itemlist[
  @item{@racket[provider] - Provider of the model (e.g., 'openai, 'anthropic)}
  @item{@racket[capabilities] - List of model capabilities (e.g., 'chat, 'completion)}
  @item{@racket[api-version] - Version of the API to use}
  @item{@racket[default-temperature] - Default temperature setting}
  @item{@racket[default-max-tokens] - Default maximum tokens}
]

@codeblock|{
(define config 
  (model-config 'openai
                '(chat completion)
                "v1"
                0.7
                150))
}|
}

@section{Utility Functions}

@defproc[(model-supports? [model-name string?]
                         [capability symbol?])
         boolean?]{
Checks if a model supports a specific capability.

@codeblock|{
(define supports-chat? 
  (model-supports? "gpt-3.5-turbo" 'chat))
}|
}

@defproc[(validate-model-config! [config model-config?])
         void?]{
Validates a model configuration, raising an error if invalid.

@codeblock|{
(define config 
  (make-model-config 
    #:provider 'openai
    #:capabilities '(chat)))

(validate-model-config! config)
}|
}

@defproc[(with-model-timeout [timeout-seconds exact-positive-integer?]
                            [thunk (-> any)])
         any]{
Executes operations with a specified timeout.

@codeblock|{
(with-model-timeout 
  30
  (λ () 
    (generate-completion 
      "gpt-3.5-turbo" 
      "Hello")))
}|
}

@section{Parameters}

@defparam[current-model-registry registry hash?]{
Parameter for the current model registry hash table.
}

@defparam[default-model model string?]{
Parameter for the default model to use when none is specified.
}