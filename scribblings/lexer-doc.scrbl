#lang scribble/manual

@title[#:tag "lexer"]{Lexer}

@section{Overview}

This module provides a lexical analyzer for LLM Markdown, a specialized markdown format for LLM interactions.

@section{Exported Functions and Tokens}

@defproc[(llm-md-lexer) (-> input-port? position-token?)]{
 Creates and returns a lexical analyzer function that processes LLM Markdown syntax.
 The returned function takes an input port and returns position tokens.
 
 Here's a basic example:
 @codeblock|{
 (define lexer (llm-md-lexer))
 (define input-port (open-input-string "### context >>>"))
 (lexer input-port) ; Returns a position-token
 }|
}

@defproc[(un-lex [tokens (list/c position-token?)]) string?]{
 Converts a list of position tokens back into their original text representation.
 This is useful for reconstructing the original input from lexed tokens.
}

@section{Token Types}

@subsection{Syntax Tokens}
The module defines the following syntax tokens through @racket[syntax-tokens]:

@defthing[syntax-tokens symbol?]{
The following token types are included:

@racket[NEWLINE] - Represents a single newline

@racket[DOUBLE-NEWLINE] - Represents two consecutive newlines

@racket[CONTEXT-START] - Matches "### context >>>"

@racket[MESSAGE-DELIMITER] - Matches "###"

@racket[FAN-OUT] - Matches ">>="

@racket[FAN-IN] - Matches "=>>"

@racket[SEQUENTIAL-FLOW] - Matches ">>>"

@racket[AGENT-LOOP] - Matches "!>>"

@racket[LEFT-PAREN] - Matches "("

@racket[RIGHT-PAREN] - Matches ")"

@racket[LINK-START] - Matches "["

@racket[LINK-END] - Matches "]("

@racket[IMAGE-START] - Matches "!["

@racket[COMMAND-START] - Matches "{{"

@racket[COMMAND-END] - Matches "}}"

@racket[FORCE-MODIFIER] - Matches "!!"

@racket[PENDING-RESPONSE] - Matches "??"

@racket[COMMENT-START] - Matches ";;"

@racket[ESCAPED-TEXT] - Matches "```"

@racket[TERMINATOR] - Matches "_"

@racket[SHELL-COMMAND-SEPARATOR] - Matches "$"

@racket[COLON] - Matches ":"

@racket[STRING-DELIMITER] - Matches "\""

@racket[RETURN-KEYWORD] - Matches "@"@"return"

@racket[BREAK-KEYWORD] - Matches "@"@"break"

@racket[CONTINUE-KEYWORD] - Matches "@"@"continue"

@racket[INPUT-KEYWORD] - Matches "@"@"input"

@racket[EVAL-KEYWORD] - Matches "eval!"

@racket[EQUALS] - Matches "="

@racket[CONTEXT] - Represents a context marker

@racket[EOF] - Represents end of file
}

@subsection{Value Tokens}
The module defines the following value tokens through @racket[value-tokens]:

@defthing[value-tokens symbol?]{
The following token types are included:

@racket[TEXT] - Regular text content

@racket[URI] - URI/URL strings

@racket[VARIABLE-NAME] - Variable names (prefixed with @"@")
}

@section{Implementation Details}

The lexer uses @racket[parser-tools/lex] for lexical analysis and implements:

@itemlist[
 @item{URI parsing according to RFC 3986}
 @item{Special character handling}
 @item{Whitespace management}
 @item{Command and control structure recognition}
 @item{Variable and text content parsing}
]

The lexer is designed to handle the full LLM Markdown syntax, including:
@itemlist[
 @item{Context markers and message delimiters}
 @item{Flow control operators (>>>, >>=, =>>)}
 @item{Links and images}
 @item{Commands and variables}
 @item{Comments and escaped text}
 @item{TOML-style configuration syntax}
]