
#lang scribble/manual

@title[#:tag "llm-api"]{LLM API}

@section{Overview}

This module provides functionality for creating and managing conversations with Language Learning Models (LLMs) through various providers like OpenAI, Anthropic, etc.

@section{Core Structures}

@defstruct[conversation ([messages (listof hash?)]
                        [system-message string?])
                        #:transparent]{ 
 Represents a conversation with an LLM.
 
 @bold{Fields:}
 @itemlist[
   @item{@racket[messages] - List of message hashes, each containing 'role and 'content keys}
   @item{@racket[system-message] - System prompt for the conversation}
 ]

 @bold{Example:}
 @codeblock|{
 (define conv 
   (conversation
     (list (hash 'role "user" 
                 'content "Hello"))
     "Be helpful"))
 }|
}

@section{Functions}

@defproc[(make-conversation [messages (listof hash?)]
                           [system-message string?])
         conversation?]{ 
 Creates a validated conversation struct.
 
 @bold{Parameters:}
 @itemlist[
   @item{@racket[messages] - List of message hashes, each must contain 'role and 'content keys}
   @item{@racket[system-message] - System prompt string}
 ]

 Raises an error if any message hash doesn't have the required keys.

 @bold{Example:}
 @codeblock|{
 (define conv 
   (make-conversation
     (list (hash 'role "user" 
                 'content "Hi"))
     "Be helpful"))
 }|
}

@defproc[(send-prompt [provider-or-urn (or/c symbol? llm-urn?)]
                      [conv conversation?]
                      [model-override string? #f])
         any/c]{ 
 Sends a prompt to an LLM provider and returns the response.
 
 @bold{Parameters:}
 @itemlist[
   @item{@racket[provider-or-urn] - Either a provider symbol (e.g., 'openai) or an LLM URN}
   @item{@racket[conv] - Conversation struct containing messages and system prompt}
   @item{@racket[model-override] - Optional model name to override the URN's model}
 ]

 @bold{Behavior:}
 @itemlist[
   @item{Validates the provider and model}
   @item{Gets API key from environment variables}
   @item{Makes HTTP request to provider's API}
   @item{Handles response parsing and errors}
 ]

 Raises errors for:
 @itemlist[
   @item{Missing API keys}
   @item{Invalid provider/model combinations}
   @item{Failed API requests}
 ]

 @bold{Example:}
 @codeblock|{
 (define conv 
   (make-conversation
     (list (hash 'role "user" 
                 'content "What is 2+2?"))
     "You are a math tutor"))

 ; Using provider symbol
 (send-prompt 'openai conv "gpt-4")

 ; Using URN
 (define urn (llm-urn 'openai "gpt-4"))
 (send-prompt urn conv)
 }|
}

@section{Example Usage}

Here's a complete example showing how to use the module:

@codeblock|{
; Create a conversation
(define messages
  (list (hash 'role "user" 
              'content "What is the capital of France?")))

(define conv 
  (make-conversation messages 
                    "You are a helpful geography teacher"))

; Send to OpenAI's GPT-4
(define response 
  (send-prompt 'openai conv "gpt-4"))

; Using a URN
(define anthropic-urn 
  (llm-urn 'anthropic "claude-2"))

(define response2
  (send-prompt anthropic-urn conv))
}|

@section{Error Handling}

The module includes error handling for common scenarios:

@codeblock|{
; Missing API key
(send-prompt 'openai conv)
; Raises error: "API key not found in environment: OPENAI_API_KEY"

; Invalid message format
(make-conversation 
  (list (hash 'invalid "key"))
  "test")
; Raises error: "message hash with 'role and 'content keys"

; Failed API request
(send-prompt 'openai conv "invalid-model")
; Raises error with API response message
}|