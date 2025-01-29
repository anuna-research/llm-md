#lang scribble/manual

@title[#:tag "agents"]{Agents}

@section{Overview}

This module provides functionality for interpreting and managing agent-based operations and their states.

@section{Agent State Management}

@defproc[(make-agent-state [id string?]) agent-state?]{
  Creates a new agent state with the given identifier. The state includes context, history, and timestamp information.
  
  @racket[
    (make-agent-state "test-agent")
  ]
}

@defproc[(get-agent-state [agent-id string?]) agent-state?]{
  Retrieves an existing agent state or creates a new one if it doesn't exist.
}

@defproc[(update-agent-context! [agent-id string?] 
                               [key any/c]
                               [value any/c]) void?]{
  Updates the context of an agent with the specified key-value pair.
}

@defproc[(add-to-agent-history! [agent-id string?]
                               [entry any/c]) void?]{
  Adds a new entry to the agent's history.
}

@section{Agent Interpretation}

@defproc[(interpret-agent [agent (or/c agent? node-reference?)]
                         [env environment?]) string?]{
  Interprets an agent or agent reference, returning the agent's identifier.
  
  If given an @racket[agent?], activates the agent and records the activation in its history.
  If given a @racket[node-reference?], looks up the referenced agent in the environment.
}

@defproc[(interpret-operation [op (or/c operation? #f)]
                            [env environment?]) (or/c symbol? #f)]{
  Interprets an operation type, which must be one of @racket['fan-out], @racket['sequential], or @racket['fan-in].
  Returns @racket[#f] if no operation is provided.
}

@defproc[(interpret-label [label (or/c agent-label? #f)]
                         [env environment?]) (or/c string? #f)]{
  Interprets an agent label, returning the label string or @racket[#f] if no label is provided.
}

@section{Agent Chain Processing}

@defproc[(interpret-agent-element [element agent-element?]
                                 [env environment?]) any/c]{
  Interprets a single element in an agent chain, processing its agent, operation, and label components.
}

@defproc[(interpret-agent-chain [chain agent-chain?]
                               [env environment?]) any/c]{
  Interprets a complete agent chain, handling different flow types:
  @itemlist[
    @item{@racket['fan-out]: Processes elements in parallel}
    @item{@racket['fan-in]: Combines results from multiple elements}
    @item{@racket['sequential]: Processes elements in sequence}
  ]
}

@section{Types}

The module uses the following main types:

@itemlist[
  @item{@racket[agent?]: Represents an agent definition}
  @item{@racket[agent-state?]: Represents an agent's current state}
  @item{@racket[agent-chain?]: Represents a sequence of connected agents}
  @item{@racket[agent-element?]: Represents a single element in an agent chain}
  @item{@racket[operation?]: Represents an operation type}
]