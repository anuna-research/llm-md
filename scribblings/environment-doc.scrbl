#lang scribble/manual

@title[#:tag "environment"]{Environment}

@section{Overview}

This module implements a lexical environment system for managing variable bindings with support for nested scopes.

@section{Data Structures}

@defstruct[environment ([bindings hash?]
                       [parent (or/c environment? #f)])]{
 Represents an environment that holds variable bindings.
 @itemlist[
   @item{@racket[bindings] - A hash table containing the variable bindings}
   @item{@racket[parent] - Reference to parent environment or @racket[#f] if none}
 ]
}

@section{Functions}

@defproc[(make-environment [parent (or/c environment? #f)])
         environment?]{
 Creates a new environment with an optional parent environment.
 
 @codeblock|{
 ; Create a base environment
 (define base-env (make-environment #f))
 
 ; Create a child environment
 (define child-env (make-environment base-env))
 }|
}

@defproc[(lookup-variable [name string?]
                         [env environment?])
         any/c]{
 Looks up a variable's value in the environment chain. Searches the current environment
 and then proceeds up through parent environments if not found.
 
 @codeblock|{
 (define env (make-environment #f))
 (set-variable! "x" 42 env)
 (lookup-variable "x" env) ; Returns 42
 }|
}

@defproc[(set-variable! [name string?]
                       [value any/c]
                       [env environment?])
         void?]{
 Sets a variable's value in the specified environment.
 
 @codeblock|{
 (define env (make-environment #f))
 (set-variable! "x" 42 env)
 }|
}

@defproc[(extend-environment [vars (listof string?)]
                           [vals (listof any/c)]
                           [base-env environment?])
         environment?]{
 Creates a new environment extending @racket[base-env] with the given variables and values.
 Raises an error if the number of variables doesn't match the number of values.
 
 @codeblock|{
 (define base-env (make-environment #f))
 (define extended-env 
   (extend-environment 
     '("x" "y") 
     '(1 2) 
     base-env))
 }|
}

@defproc[(define-variable! [var string?]
                          [val any/c]
                          [env environment?])
         void?]{
 Defines a new variable with the given value in the specified environment.
 Raises an error if the variable name is not a string.
 
 @codeblock|{
 (define env (make-environment #f))
 (define-variable! "x" 42 env)
 }|
}

@defproc[(find-defining-environment [name string?]
                                  [env environment?])
         (or/c environment? #f)]{
 Finds and returns the environment where the specified variable is defined.
 Returns @racket[#f] if the variable is not found in the environment chain.
 
 @codeblock|{
 (define parent-env (make-environment #f))
 (define child-env (make-environment parent-env))
 (define-variable! "x" 42 parent-env)
 (find-defining-environment "x" child-env) ; Returns parent-env
 }|
}

@section{Examples}

Here are some examples demonstrating the usage of the environment system:

@codeblock|{
; Create a base environment
(define base-env (make-environment #f))

; Define some variables
(define-variable! "x" 42 base-env)
(define-variable! "y" 100 base-env)

; Create a child environment
(define child-env (make-environment base-env))

; Variables from parent are accessible
(lookup-variable "x" child-env) ; => 42

; Define new variable in child
(define-variable! "z" 200 child-env)

; Parent can't see child's variables
(lookup-variable "z" base-env) ; => #f

; Extend environment with multiple bindings
(define extended-env 
  (extend-environment 
    '("a" "b") 
    '(1 2) 
    base-env))
}|

@section{Contracts}

All exported functions are protected by contracts:

@itemlist[
  @item{@racket[make-environment]: @racket[(->* () ((or/c environment? #f)) environment?)]}
  @item{@racket[lookup-variable]: @racket[(-> string? environment? any/c)]}
  @item{@racket[set-variable!]: @racket[(-> string? any/c environment? void?)]}
  @item{@racket[extend-environment]: @racket[(-> (listof string?) (listof any/c) environment? environment?)]}
  @item{@racket[define-variable!]: @racket[(-> string? any/c environment? void?)]}
  @item{@racket[find-defining-environment]: @racket[(-> string? environment? (or/c environment? #f))]}
]