#lang racket
(require racket/contract
         "types.rkt"
         "environment.rkt")

(provide (all-defined-out)
         (contract-out
          [make-execution-context (->* (string?) ((or/c execution-context? #f)) execution-context?)]
          [current-execution-context (parameter/c (or/c execution-context? #f))]))

;; @function make-execution-context
;; @description Creates a new execution context
(define (make-execution-context agent-id [parent #f])
  (execution-context
   agent-id
   'sequential
   parent
   (make-environment
    (and parent (execution-context-variables parent)))))

;; Parameter for Current Execution Context
(define current-execution-context
  (make-parameter #f))
