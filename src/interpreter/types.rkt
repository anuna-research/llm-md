#lang racket
(provide (all-defined-out))

;; Type definitions
(struct environment
        (bindings ; Hash table of variable bindings
         parent) ; Parent environment or #f
  #:mutable
  #:transparent)

(struct agent-state
        (id ; agent identifier
         context ; agent's context hash
         history ; list of agent's historical actions
         last-access) ; last access timestamp
  #:mutable
  #:transparent)

(struct execution-context
        (current-agent ; Currently executing agent
         flow-type ; Current flow control type
         parent-context ; Parent execution context
         variables) ; Current variable environment
  #:mutable
  #:transparent)
