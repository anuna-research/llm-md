#lang scribble/manual

@title[#:tag "parser"]{Parser}

@section{Overview}

The parser module provides functionality to parse LLM-MD files into their abstract syntax tree (AST) representation.
It handles the syntactic analysis of the input and produces structured data according to the AST specification.

@subsection{Primary Functions}

@defproc[(parse-llm-md [input input-port?])
         (values llm-md-file?
                 exact-nonnegative-integer?
                 exact-nonnegative-integer?)]{
 Parses an LLM-MD file from the given input port.
 
 Returns three values:
 @itemlist[
   @item{An @racket[llm-md-file?] containing the parsed AST}
   @item{The starting position in the input}
   @item{The ending position in the input}
 ]

 If parsing fails, raises @racket[exn:fail:llm-md].
}

@subsection{Exceptions}

@defstruct[(exn:fail:llm-md exn:fail:syntax) ([token any/c]
                                             [start-pos exact-nonnegative-integer?]
                                             [end-pos exact-nonnegative-integer?])]{
 Represents a parsing error in LLM-MD syntax.
 
 Fields:
 @itemlist[
   @item{@racket[token] - The token where the error occurred}
   @item{@racket[start-pos] - Starting position of the error}
   @item{@racket[end-pos] - Ending position of the error}
 ]

 Inherits from @racket[exn:fail:syntax], providing standard syntax error functionality.
}

@subsection{Parser Implementation Details}

The parser is implemented using @racket[parser-tools/yacc] and handles:

@itemlist[
 @item{Context messages with TOML data}
 @item{Agent messages with chains and content}
 @item{Operations between agents (fan-out, fan-in, sequential)}
 @item{Message content including text, links, images, and commands}
]

The grammar includes precedence rules for operators:

@itemlist[
 @item{MESSAGE-DELIMITER (lowest precedence)}
 @item{NEWLINE}
 @item{TEXT, URI, VARIABLE-NAME, EQUALS (left associative)}
 @item{COMMAND-END}
 @item{FAN-IN (right associative)}
 @item{SEQUENTIAL-FLOW (right associative)}
 @item{FAN-OUT (right associative)}
]

@subsection{Helper Functions}

@defproc[(extract-agents [text string?]) (listof (cons string? (or/c string? #f)))]{
 Extracts agent names and optional labels from text.
 
 Returns a list of pairs where:
 @itemlist[
   @item{@racket[car] is the agent name}
   @item{@racket[cdr] is either the label or @racket[#f]}
 ]
}

@defproc[(extract-value [pos-token any/c]) any/c]{
 Extracts the value from a position token.
}

@defproc[(parse-context-message [content (listof any/c)]) context-message?]{
 Parses TOML content into a context message.
 
 Returns a @racket[context-message] struct containing the parsed TOML data.
 If parsing fails, returns a context message with an empty hash.
}