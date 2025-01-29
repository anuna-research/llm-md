#lang scribble/manual

@title[#:tag "commands"]{Commands}

@section{Overview}

This module provides the core interpretation functionality for LLM-MD commands and expressions.

@section{Command Interpretation}

@defproc[(interpret-command [cmd any/c]
                          [force? boolean?]
                          [env environment?])
         any/c]{
 Interprets an LLM-MD command within the given environment.
 
 The function handles various types of commands including:
 @itemlist[
   @item{Variables - Retrieves variable values from the environment}
   @item{Shell commands - Executes system commands when @racket[force?] is true}
   @item{Variable operations - Handles variable assignments and modifications}
   @item{Assignment statements - Sets variable values in the environment}
   @item{Control flow statements - Handles return, break, and continue}
   @item{Text content - Processes raw text, converting to numbers when possible}
 ]

 @bold{Parameters:}
 @itemlist[
   @item{@racket[cmd] - The command to interpret}
   @item{@racket[force?] - Boolean flag indicating whether to execute shell commands}
   @item{@racket[env] - The current environment context}
 ]

 Returns the result of executing the command, or raises an error for invalid commands.
}

@defproc[(interpret-expression [expr any/c]
                             [env environment?])
         any/c]{
 Evaluates an LLM-MD expression within the given environment.
 
 Handles various expression types including:
 @itemlist[
   @item{Variables - Resolves variable references}
   @item{Text content - Processes raw text}
   @item{Pending responses - Returns 'pending symbol}
   @item{LLM-MD commands - Delegates to interpret-command}
   @item{Primitive values (numbers, strings, booleans)}
 ]

 @bold{Parameters:}
 @itemlist[
   @item{@racket[expr] - The expression to evaluate}
   @item{@racket[env] - The current environment context}
 ]

 Returns the evaluated result, or raises an error for invalid expressions.
}

@defproc[(convert-to-number [val any/c])
         number?]{
 Safely converts a value to a number.
 
 Supports conversion from:
 @itemlist[
   @item{Numbers (returned as-is)}
   @item{Strings (parsed as numbers)}
   @item{Text content structures}
 ]

 @bold{Parameters:}
 @itemlist[
   @item{@racket[val] - The value to convert to a number}
 ]

 Returns the converted number value. Raises an error if conversion fails.
}

@section{Helper Functions}

@defproc[(variable-name [var any/c])
         string?]{
 Extracts the name from a variable structure.
 
 @bold{Parameters:}
 @itemlist[
   @item{@racket[var] - A variable structure}
 ]

 Returns the variable name as a string. Raises an error if given an invalid variable structure.
}
