#lang scribble/manual

@require[racket/sandbox scribble/eval]

@(define evaluator (make-base-eval))
@(evaluator '(require racket/async-channel))

@title[#:tag "llm-api"]{LLM API}

@section{Overview}

This module provides functionality for creating and managing conversations with Language Learning Models (LLMs) through various providers like OpenAI and Anthropic. It includes support for both standard and streaming responses, along with enhanced error handling.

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

 @examples[#:eval evaluator
  (eval:alts
   (define conv 
     (conversation
       (list (hash 'role "user" 'content "Hello"))
       "Be helpful"))
   (void))
 ]
}

@section{Creating Conversations}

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

 @examples[#:eval evaluator
  (eval:alts
   (define conv 
     (make-conversation
       (list (hash 'role "user" 'content "Hi"))
       "You are a helpful assistant."))
   (void))
 ]
}

@section{Sending Prompts}

@defproc[(send-prompt [provider-or-urn (or/c symbol? llm-urn?)]
                      [conv conversation?]
                      [#:model model (or/c #f string?) #f]
                      [#:streaming? streaming? boolean? #f]
                      [#:temperature temperature (real-in 0 1) 0.7]
                      [#:max-tokens max-tokens (or/c #f exact-positive-integer?) #f])
         (or/c string? async-channel?)]{ 
 Sends a prompt to an LLM provider and returns the response.
 
 @bold{Parameters:}
 @itemlist[
   @item{@racket[provider-or-urn] - Either a provider symbol (e.g., 'openai) or an LLM URN}
   @item{@racket[conv] - Conversation struct containing messages and system prompt}
   @item{@racket[model] - Optional model name to use}
   @item{@racket[streaming?] - Whether to use streaming mode if supported}
   @item{@racket[temperature] - Controls randomness (0-1)}
   @item{@racket[max-tokens] - Maximum tokens to generate}
 ]

 @bold{Returns:}
 @itemlist[
   @item{If @racket[streaming?] is false: a string containing the model's response}
   @item{If @racket[streaming?] is true: an async channel that yields response chunks}
 ]

 @bold{Errors:}
 @itemlist[
   @item{Provider doesn't support streaming}
   @item{Invalid provider or model}
   @item{Missing API key}
   @item{API request failures}
 ]

 @examples[#:eval evaluator
  (eval:alts
   (define response
     (send-prompt 'anthropic 
                 my-conversation 
                 #:model "claude-3-opus-20240229"))
   "Paris is the capital of France.")

  (eval:alts
   (define stream-channel
     (send-prompt 'anthropic 
                 my-conversation 
                 #:streaming? #t
                 #:temperature 0.5))
   (make-async-channel))
 ]
}

@defproc[(send-prompt/stream [provider-or-urn (or/c symbol? llm-urn?)]
                            [conv conversation?]
                            [#:model model (or/c #f string?) #f]
                            [#:temperature temperature (real-in 0 1) 0.7]
                            [#:max-tokens max-tokens (or/c #f exact-positive-integer?) #f])
         async-channel?]{ 
 Convenience function for sending streaming requests. This is equivalent to calling
 @racket[send-prompt] with @racket[#:streaming? #t].
 
 Returns an async channel that yields response chunks as they arrive from the provider.
 The final value in the channel will be @racket[eof].
 
 @examples[#:eval evaluator
  (eval:alts
   (define channel (send-prompt/stream 'anthropic my-conversation))
   (make-async-channel))
   
  (eval:alts
   (let loop ()
     (define chunk (async-channel-get channel))
     (unless (eof-object? chunk)
       (display chunk)
       (loop)))
   (void))
 ]
}

@section{Error Handling}

@defproc[(format-provider-error [provider symbol?]
                               [error-data any/c])
         provider-error?]{ 
 Formats provider-specific error responses into standardized error objects.
 
 Handles different error formats from various providers (Anthropic, OpenAI, etc.)
 and maps them to consistent error types.
 
 @examples[#:eval evaluator
  (eval:alts
   (define error-obj
     (format-provider-error 
      'anthropic 
      (hash 'type "rate_limit_error"
            'message "Too many requests")))
   (void))
 ]
}

@defproc[(parse-streaming-response [in input-port?]
                                  [provider symbol?]
                                  [out-channel async-channel?])
         void?]{ 
 Processes a streaming response from an LLM provider and sends chunks to a channel.
 
 Handles the provider-specific streaming formats for:
 @itemlist[
   @item{Anthropic (Claude models)}
   @item{OpenAI (GPT models)}
   @item{Generic server-sent event streams}
 ]
 
 This function is used internally by @racket[send-prompt] when streaming is enabled.
}

@section{Working with Streaming Responses}

When using streaming responses, you can process the chunks as they arrive:

@codeblock|{
(define channel 
  (send-prompt/stream 'anthropic conversation))

;; Process chunks as they arrive
(let loop ()
  (define chunk (async-channel-get channel))
  (cond
    [(eof-object? chunk)
     ;; End of response
     (displayln "\n--- Complete ---")]
    [else
     ;; Display chunk and continue
     (display chunk)
     (flush-output)
     (loop)]))
}|

@section{Complete Example}

Here's a complete example showing how to use the module:

@codeblock|{
;; Create a conversation
(define messages
  (list (hash 'role "user" 
              'content "What is the capital of France?")))

(define conv 
  (make-conversation messages 
                    "You are a helpful geography teacher."))

;; Option 1: Standard response
(define response 
  (send-prompt 'anthropic 
              conv 
              #:model "claude-3-opus-20240229"))

(displayln response)

;; Option 2: Streaming response
(define channel
  (send-prompt/stream 'anthropic 
                     conv 
                     #:model "claude-3-opus-20240229"))

;; Process the streaming response
(let loop ()
  (define chunk (async-channel-get channel))
  (unless (eof-object? chunk)
    (display chunk)
    (flush-output)
    (loop)))
}|