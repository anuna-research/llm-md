#lang scribble/manual

@title[#:tag "interpreter-types"]{Interpreter Types}

@section{Overview}

This module provides the core type definitions used throughout the interpreter implementation. These types handle environment management, agent state tracking, and execution context management.

@section{Environment}

@defstruct[environment ([bindings hash?]
                       [parent (or/c environment? #f)])
                       #:mutable
                       #:transparent]{
 Represents a mutable environment that maintains variable bindings and supports lexical scoping.

 @bold{Fields:}
 @itemlist[
   @item{@racket[bindings] - A hash table containing variable bindings}
   @item{@racket[parent] - Reference to parent environment or @racket[#f] if this is the root environment}
 ]

 @bold{Example Usage:}
 @codeblock|{
 (define root-env 
   (environment (make-hash) #f))
 
 (define child-env 
   (environment (make-hash) root-env))
 
 ; Modify bindings
 (hash-set! (environment-bindings root-env) 'x 42)
 }|
}

@section{Agent State}

@defstruct[agent-state ([id string?]
                       [context hash?]
                       [history list?]
                       [last-access exact-integer?])
                       #:mutable
                       #:transparent]{
 Represents the mutable state of an agent in the system.

 @bold{Fields:}
 @itemlist[
   @item{@racket[id] - String identifier for the agent}
   @item{@racket[context] - Hash table containing the agent's context}
   @item{@racket[history] - List of historical actions performed by the agent}
   @item{@racket[last-access] - Timestamp of the agent's last access}
 ]

 @bold{Example Usage:}
 @codeblock|{
 (define agent1-state
   (agent-state "agent1" 
                (make-hash)
                '() 
                (current-seconds)))
 
 ; Update context
 (hash-set! (agent-state-context agent1-state) 
            'status 
            'active)
 
 ; Update history
 (set-agent-state-history! 
   agent1-state
   (cons 'new-action 
         (agent-state-history agent1-state)))
 }|
}

@section{Execution Context}

@defstruct[execution-context ([current-agent string?]
                            [flow-type symbol?]
                            [parent-context (or/c execution-context? #f)]
                            [variables environment?])
                            #:mutable
                            #:transparent]{
 Represents a mutable execution context that tracks the current state of execution.

 @bold{Fields:}
 @itemlist[
   @item{@racket[current-agent] - Identifier of the currently executing agent}
   @item{@racket[flow-type] - Symbol indicating the current flow control type (e.g., 'sequential, 'fan-out)}
   @item{@racket[parent-context] - Reference to parent execution context or @racket[#f] if this is the root context}
   @item{@racket[variables] - Environment containing variables for this execution context}
 ]

 @bold{Example Usage:}
 @codeblock|{
 (define root-context
   (execution-context 
     "main-agent"
     'sequential
     #f
     (environment (make-hash) #f)))
 
 (define child-context
   (execution-context
     "sub-agent"
     'fan-out
     root-context
     (environment (make-hash) 
                 (execution-context-variables root-context))))
 
 ; Update current agent
 (set-execution-context-current-agent! 
   child-context 
   "new-agent")
 }|
}

@section{Type Predicates}

@defproc[(environment? [v any/c]) boolean?]{
 Returns @racket[#t] if @racket[v] is an @racket[environment] struct, @racket[#f] otherwise.
}

@defproc[(agent-state? [v any/c]) boolean?]{
 Returns @racket[#t] if @racket[v] is an @racket[agent-state] struct, @racket[#f] otherwise.
}

@defproc[(execution-context? [v any/c]) boolean?]{
 Returns @racket[#t] if @racket[v] is an @racket[execution-context] struct, @racket[#f] otherwise.
}