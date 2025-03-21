#lang scribble/manual

@title[#:tag "wizard-module"]{llm-md file creation wizard}

@defmodule["src/llms/wizard.rkt"]

The wizard module provides functionality for creating new LLM-MD files, either programmatically or through an interactive command-line interface.

@section{Overview}

The wizard module allows users to create LLM-MD files using templates and custom configurations. It can run in interactive mode, prompting the user for configuration options, or it can create files non-interactively with specified parameters.

@section{Templates}

The wizard supports several built-in templates for different use cases:

@itemlist[
  @item{@bold{basic} - A general-purpose assistant template}
  @item{@bold{chat} - A conversational chat assistant}
  @item{@bold{coding} - A programming assistant focusing on software development}
  @item{@bold{creative} - A creative writing assistant}
]

@section{Functions}

@defproc[(create-llm-md-file [file-path path-string?]
                           [#:template template (or/c string? #f) #f])
         void?]{
 Creates a new LLM-MD file at the specified path. If the current input port is a terminal, 
 launches the interactive wizard. Otherwise, creates a file using the default settings or 
 the specified template.
}

@defproc[(create-llm-md-file/interactive [file-path (or/c path-string? #f) #f]
                                       [#:template template (or/c string? #f) #f])
         void?]{
 Creates a new LLM-MD file through an interactive wizard that prompts the user for:
 @itemlist[
   @item{File path (if not provided)}
   @item{LLM provider}
   @item{Model}
   @item{System message}
   @item{Initial user message}
   @item{Model parameters (temperature, max tokens, thinking capabilities)}
 ]
 
 When a template is specified, provides sensible defaults for system and user messages.
}

@defproc[(create-llm-md-file/params [file-path path-string?]
                                  [#:provider provider symbol? 'anthropic]
                                  [#:model model (or/c string? #f) #f]
                                  [#:system-message system-message string? "You are a helpful assistant."]
                                  [#:user-message user-message (or/c string? #f) #f]
                                  [#:parameters parameters (or/c hash? #f) #f]
                                  [#:template template (or/c string? #f) #f])
         void?]{
 Creates a new LLM-MD file with the specified parameters.
 
 @itemlist[
   @item{@racket[file-path] - Path to the output file to create}
   @item{@racket[provider] - The LLM provider to use (e.g., 'anthropic, 'openai)}
   @item{@racket[model] - The model name, or #f to use provider's default}
   @item{@racket[system-message] - The system message to include in the context}
   @item{@racket[user-message] - Optional initial user message}
   @item{@racket[parameters] - Optional hash table of model parameters}
   @item{@racket[template] - Optional template name}
 ]
}

@defproc[(get-template-defaults [template-name (or/c string? #f)])
         (values string? (or/c string? #f))]{
 Returns default system message and optional user message for the specified template.
 
 @itemlist[
   @item{For template "basic": "You are a helpful assistant." and "How can you help me today?"}
   @item{For template "chat": "You are a conversational chat assistant." and "Hello! Let's have a conversation."}
   @item{For template "coding": "You are a programming assistant specializing in software development." and "I need help with the following code problem:"}
   @item{For template "creative": "You are a creative writing assistant." and "Help me write a creative story about:"}
   @item{For any other value: "You are a helpful assistant." and #f}
 ]
}

@section{Command-line Usage}

The wizard can be invoked directly from the command line:

@verbatim{
llm-md create myfile.md
llm-md create myfile.md --template coding
llm-md create --template creative
}

When running interactively, the wizard provides a user-friendly interface for configuring all aspects of the LLM-MD file.