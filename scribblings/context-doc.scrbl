#lang scribble/manual

@title[#:tag "context"]{Context}

@section{Overview}

This module provides functionality for managing execution contexts in a program. 
Execution contexts help track the current execution state, including agent information 
and hierarchical relationships between different execution contexts.

@section{Core Functions}

@defproc[(make-execution-context [agent-id string?]
                                [parent (or/c execution-context? #f) #f])
         execution-context?]{
 Creates a new execution context with the specified @racket[agent-id] and optional @racket[parent] context.
 
 The context includes:
 @itemlist[
   @item{The agent identifier as a string}
   @item{A flow type (always 'sequential)}
   @item{An optional parent context}
   @item{A new environment that inherits from the parent's environment if present}
 ]

 @codeblock|{
          (require context)
          (define ctx (make-execution-context "agent-1"))
          (execution-context? ctx)
 }|
}

@defparam[current-execution-context context (or/c execution-context? #f)]{
 A parameter that holds the current execution context. The default value is @racket[#f].
 This parameter is typically managed using @racket[with-new-context] rather than being
 set directly.
}

@defproc[(with-new-context [agent-id string?]
                          [thunk (-> any)])
         any]{
 Executes the given @racket[thunk] within a new execution context created with the specified
 @racket[agent-id]. The new context is set as the current context for the duration of the
 @racket[thunk]'s execution and uses the previous context (if any) as its parent.

 @codeblock|{
          (require context)
          (with-new-context "agent-1"
            (λ () 
              (define ctx (current-execution-context))
              (execution-context-current-agent ctx)))
 }|
}

@section{Structure Types}

The module relies on the following structure types defined in @racket["types.rkt"]:

@defstruct[execution-context ([current-agent string?]
                             [flow-type symbol?]
                             [parent-context (or/c execution-context? #f)]
                             [variables environment?])]{
 Represents an execution context with the following fields:
 @itemlist[
   @item{@racket[current-agent]: The identifier of the current agent}
   @item{@racket[flow-type]: The type of execution flow (always 'sequential)}
   @item{@racket[parent-context]: The parent execution context, if any}
   @item{@racket[variables]: An environment containing context variables}
 ]
}

@section{Usage Examples}

Here's an example demonstrating nested contexts:

@codeblock|{
(with-new-context "parent-agent"
  (λ ()
    (with-new-context "child-agent"
      (λ ()
        (define ctx (current-execution-context))
        (list
         (execution-context-current-agent ctx)
         (execution-context-current-agent 
          (execution-context-parent-context ctx)))))))
; Returns '("child-agent" "parent-agent")
}|

@section{Contracts}

All exported functions are protected by contracts:

@itemlist[
  @item{@racket[make-execution-context]: @racket[(->* (string?) ((or/c execution-context? #f)) execution-context?)]}
  @item{@racket[current-execution-context]: @racket[(parameter/c (or/c execution-context? #f))]}
  @item{@racket[with-new-context]: @racket[(-> string? (-> any) any)]}
]

@section{Error Handling}

The module includes proper error checking:
@itemlist[
  @item{Both @racket[make-execution-context] and @racket[with-new-context] will raise an error if the @racket[agent-id] is not a string}
  @item{Contract violations will be reported for any invalid arguments to the exported functions}
]