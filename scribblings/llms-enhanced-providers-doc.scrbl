#lang scribble/manual

@(require (for-label racket/base
                     racket/contract
                     racket/hash
                     racket/string))

@title[]{Enhanced LLM Provider Configuration}

@section{Overview}

The enhanced provider module serves as a bridge between built-in and custom LLM providers, applying model-specific parameters and configurations. It provides functionality to enhance provider configurations with custom parameters while maintaining compatibility with the base provider interface.

@section{API Reference}

@defproc[(get-enhanced-provider-config [provider-or-urn (or/c symbol? llm-urn?)]
                                      [model (or/c string? #f) #f])
         provider-config?]{
 Returns an enhanced provider configuration that incorporates both base provider settings and any custom model parameters.
 
 The function accepts either a provider symbol or an LLM URN, and optionally a model name. When using an LLM URN,
 the model parameter is extracted from the URN itself.
 
 If custom parameters exist for the specified model, they are merged with the base provider configuration,
 enhancing the request formatter to include these parameters.

 @codeblock|{
 ; Using a provider symbol
 (get-enhanced-provider-config 'openai "gpt-4")
 
 ; Using an LLM URN
 (get-enhanced-provider-config 
   (llm-urn #:provider 'openai 
            #:model "gpt-4"
            #:version "1"))
 
 ; Example with custom parameters
 (define base-config
   (get-enhanced-provider-config 'anthropic "claude-2"))
 
 ; The enhanced config will include custom model parameters
 ; if they exist for "claude-2"
 (define messages 
   (list (hash 'role "user" 
               'content "Hello")))
 
 ((provider-config-format-request-fn base-config)
  messages
  "Be helpful"
  "claude-2")
 ; Returns a request hash with merged custom parameters
 }|
}

@section{Internal Behavior}

The enhanced provider configuration system follows these steps:

@itemize[
@item{Extracts the provider symbol from either the direct symbol input or LLM URN}
@item{Determines the effective model from either the explicit model parameter or LLM URN}
@item{Retrieves the base configuration from either built-in or custom provider configs}
@item{If custom model parameters exist:
  @itemize[
    @item{Creates an enhanced request formatter that preserves the original formatter's behavior}
    @item{Merges custom model parameters into the request}
    @item{Maintains mutable hash compatibility for request objects}
  ]
}
@item{Returns either the enhanced or original configuration based on parameter availability}
]

@section{Error Handling}

The function will raise an error in the following cases:

@itemize[
@item{When the specified provider is not found in either built-in or custom configurations}
@item{If the provider configuration format is invalid or missing required components}
]

@section{Logging}

The module implements informational logging for:

@itemize[
@item{When custom parameters are being applied to a model}
@item{The specific parameters being merged into requests}
]

This logging helps track configuration enhancement operations during development and debugging.