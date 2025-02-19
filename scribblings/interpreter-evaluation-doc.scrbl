#lang scribble/manual

@require[(for-label racket
                    json)]

@title[#:tag "evaluation"]{LLM-MD Evaluation}

@section{Overview}

The evaluation module provides functionality for evaluating parsed LLM-MD abstract syntax trees (ASTs) and converting the resulting conversations to JSON format. It handles system messages from TOML context data and processes agent messages through the interpreter.

@section{Data Structures}

The module works with these core data structures:

@itemlist[
  @item{@racket[llm-md-file?] - Represents a parsed LLM-MD file AST}
  @item{@racket[environment?] - The interpreter environment}
  @item{@racket[conversation?] - The output conversation structure}
]

@section{Main Functions}

@defproc[(evaluate-llm-md [ast llm-md-file?]
                         [env environment?])
         conversation?]{
 Evaluates a parsed LLM-MD file (AST) in the provided interpreter environment.
 
 The function:
 @itemlist[
   @item{Extracts the system message from TOML context data if present}
   @item{Falls back to a default system message if none is specified}
   @item{Processes all non-context messages through the interpreter}
   @item{Constructs message hashes with 'role and 'content keys}
 ]

 The evaluation process:
 @itemlist[
   @item{Scans for context messages containing a "system_message" key}
   @item{Interprets each agent message using @racket[interpret-message]}
   @item{Converts interpreter results to role/content hash tables}
   @item{Builds a final conversation struct with messages and system prompt}
 ]
}

@defproc[(conversation->json [conv conversation?])
         string?]{
 Converts a conversation struct into a JSON string representation.
 
 The output JSON contains:
 @itemlist[
   @item{@tt{messages} - Array of message objects with role/content}
   @item{@tt{system_message} - The conversation's system message}
 ]
}

@section{Constants}

@defthing[default-system-message string?]{
 The default system message used when no TOML context message is defined:
 @racketblock["You are a helpful AI assistant."]
}

@section{Usage}

To use the evaluation module:

@codeblock{
;; Import the module
(require "evaluation.rkt")

;; Create environment and parse input
(define env (make-environment))
(define ast (parse-llm-md input-port))

;; Evaluate the AST
(define conv (evaluate-llm-md ast env))

;; Convert to JSON if needed
(define json-str (conversation->json conv))
}

@section{Error Handling}

The module performs these validations:

@itemlist[
  @item{Checks that @racket[evaluate-llm-md] receives a valid AST}
  @item{Verifies that @racket[conversation->json] receives a valid conversation struct}
  @item{Validates message structure during evaluation}
]

Invalid inputs will raise appropriate error messages with details about the failure.