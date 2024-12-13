#lang racket
(require racket/contract
         racket/match
         "types.rkt")

(provide (all-defined-out)
         (contract-out
          [make-environment (->* () ((or/c environment? #f)) environment?)]
          [lookup-variable (-> string? environment? any/c)]
          [set-variable! (-> string? any/c environment? void?)]))

;; Environment management functions

;; @function make-environment
;; @description Creates a new environment with optional parent
(define (make-environment [parent #f])
  (environment (make-hash) parent))

;; @function lookup-variable
;; @description Looks up a variable in the environment chain
(define (lookup-variable name env)
  (cond
    [(hash-ref (environment-bindings env) name #f) => values]
    [(environment-parent env) (lookup-variable name (environment-parent env))]
    [else #f]))

;; @function set-variable!
;; @description Sets a variable's value in the current environment
(define (set-variable! name value env)
  (hash-set! (environment-bindings env) name value))
