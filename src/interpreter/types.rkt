#lang racket
(provide (all-defined-out))

;; Critical context error exception
(struct exn:fail:context exn:fail () #:transparent)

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

;; Variable contract
(struct variable-contract
        (name ; symbol
         type ; 'string, 'number, 'object, 'array, 'boolean
         description ; string
         scope ; 'shared, 'loop, 'local
         required? ; boolean
         auto? ; boolean - auto_managed flag
         init ; any/c or #f
         schema ; json-schema? or #f
         validation-ex ; string or #f
         example) ; any/c
  #:transparent)

;; Agent contract
(struct agent-contract
        (name ; symbol
         prompt-prefix ; string or #f
         description ; string
         requires ; (listof symbol)
         provides ; (listof symbol)
         runs-after ; (listof symbol)
         actions ; (listof symbol)
         constraints ; hash
         preconditions ; (listof string)
         postconditions ; (listof string)
         tools ; (listof string)
         max-runtime ; number
         ;; Agent definition type and configuration
         type ; symbol: 'inline, 'file, 'url, 'urn, or 'default
         config) ; hash containing any agent definition fields (model, provider, system, parameters, source, etc.)
  #:transparent)
