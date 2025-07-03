#lang scribble/manual

@require[@for-label[racket/base
                    racket/contract]]

@title[#:tag "ast"]{Abstract Syntax Tree (AST)}

@section{Core Structures}

@defstruct[llm-md-file ([messages (listof message?)])]{
 Represents an LLM-MD file containing multiple messages.
}

@defstruct[message ()]{
 Base structure for all message types.
}

@defstruct[(agent-message message) ([agent-chain agent-chain?]
                                   [content any/c])]{
 Represents a message from an agent.
}

@defstruct[(context-message message) ([toml-data hash?])]{
 Represents a context message containing TOML data.
}

@defstruct[agent-chain ([elements (listof agent-element?)])]{
 Represents a chain of agents.
}

@section{Agent Elements}

@defstruct[agent-element ([agent agent-type?]
                         [operation (or/c operation? #f)]
                         [label (or/c agent-label? #f)])]{
 Represents an element in an agent chain.
}

@defstruct[agent ([identifier agent-id?])]{
 Represents an agent in the system.
}

@defstruct[eval-agent ()]{
 Represents an evaluation agent that executes LLM-MD commands within an agent loop iteration.
 
 The eval agent is a special agent type that evaluates commands submitted during an agent loop iteration
 and updates the iteration state. This enables dynamic execution of commands, conditional logic,
 and variable manipulation at runtime.
}

@defstruct[terminator ()]{
 Represents a terminator in the agent chain.
}

@defstruct[agent-id ([name string?])]{
 Represents an agent identifier.
}

@section{Operations and Chains}

@defstruct[operation ([type symbol?])]{
 Represents an operation between agents.
}

@defstruct[fan-out-chain ([source agent-element?]
                         [targets (listof agent-element?)])]{
 Represents a fan-out operation chain.
}

@defstruct[fan-in-chain ([sources (listof agent-element?)]
                        [target agent-element?])]{
 Represents a fan-in operation chain.
}

@defstruct[sequential-chain ([agents (listof agent-element?)])]{
 Represents a sequential chain of agents.
}

@defstruct[agent-loop-chain ([head agent-element?]
                             [body (listof agent-element?)]
                             [constraints hash?])]{
  Represents a loop operation in the agent chain. The @racket[head] agent controls the loop, 
  the @racket[body] contains the agents that execute on each iteration, and @racket[constraints]
  specifies execution limits such as maximum iterations or budget.
}

@section{Content Structures}

@defstruct[text-content ([text string?])]{
 Represents plain text in message content.
}

@defstruct[string-text ([text string?])]{
 Represents quoted text in message content.
}

@defstruct[link ([text string?]
                 [url string?]
                 [title (or/c string? #f)])]{
 Represents a link in message content.
}

@defstruct[image ([alt-text string?]
                  [url string?]
                  [title (or/c string? #f)])]{
 Represents an image in message content.
}

@section{Commands and Operations}

@defstruct[llm-md-command ([force-modifier? boolean?]
                          [content command-content?])]{
 Represents an LLM-MD command.
}

@defstruct[shell-command ([shell (or/c string? #f)]
                         [command string?])]{
 Represents a shell command.
}

@defstruct[variable-operation ([name string?]
                              [value any/c])]{
 Represents a variable operation.
}

@defstruct[eval-command ([expression any/c])]{
  Represents an eval! command, which dynamically executes LLM-MD syntax at runtime.
}

@defstruct[pending-response ()]{
 Represents a pending response placeholder.
}

@defstruct[comment ([text string?])]{
 Represents a comment in the message content.
}

@defstruct[escaped-text ([text string?])]{
 Represents escaped text in the message content.
}

@defstruct[newline-content ()]{
 Represents a newline in the message content.
}

@section{Labels and References}

@defstruct[agent-label ([name string?])]{
 Represents a label for an agent.
}

@defstruct[node-reference ([identifier any/c])]{
 Represents a reference to a node.
}

@defstruct[variable ([id any/c])]{
 Represents a variable.
}

@section{Control Flow Structures}

@defstruct[assignment ([variable any/c]
                      [operator any/c]
                      [value any/c])]{
 Represents a variable assignment.
}

@defstruct[return-statement ([expression any/c])]{
 Represents a return statement.
}

@defstruct[break-statement ()]{
 Represents a break statement.
}

@defstruct[continue-statement ()]{
 Represents a continue statement.
}

@section{Helper Functions}

@defproc[(message-content-item? [x any/c]) boolean?]{
 Checks if @racket[x] is a valid message content item.
 
 The following are considered valid message content items:
 @itemlist[
   @item{@racket[text-content?]}
   @item{@racket[string-text?]}
   @item{@racket[link?]}
   @item{@racket[image?]}
   @item{@racket[llm-md-command?]}
   @item{@racket[comment?]}
   @item{@racket[escaped-text?]}
   @item{@racket[newline-content?]}
 ]
}

@defproc[(agent-type? [x any/c]) boolean?]{
 Checks if @racket[x] is a valid agent type.
 
 Valid agent types include:
 @itemlist[
   @item{@racket[agent?]}
   @item{@racket[terminator?]}
   @item{@racket[agent-chain?]}
   @item{@racket[agent-loop-chain?]}
   @item{@racket[node-reference?]}
   @item{@racket[eval-agent?]}
 ]
}

@defproc[(command-content? [x any/c]) boolean?]{
 Checks if @racket[x] is valid command content.
 
 Valid command content includes:
 @itemlist[
   @item{@racket[shell-command?]}
   @item{@racket[variable-operation?]}
   @item{@racket[assignment?]}
   @item{@racket[return-statement?]}
   @item{@racket[break-statement?]}
   @item{@racket[continue-statement?]}
   @item{@racket[pending-response?]}
   @item{@racket[eval-command?]}
   @item{@racket[comment?]}
   @item{@racket[text-content?]}
   @item{@racket[variable?]}
 ]
}

@defproc[(valid-toml-data? [data any/c]) boolean?]{
 Validates that the given data is a valid TOML data structure.
 
 A valid TOML data structure must:
 @itemlist[
   @item{Be a hash table (@racket[hash?])}
   @item{Have string keys (@racket[string?])}
   @item{Have values that are one of:
     @itemlist[
       @item{Strings (@racket[string?])}
       @item{Numbers (@racket[number?])}
       @item{Booleans (@racket[boolean?])}
       @item{Hash tables (@racket[hash?])}
       @item{Lists (@racket[list?])}
     ]
   }
 ]
}
