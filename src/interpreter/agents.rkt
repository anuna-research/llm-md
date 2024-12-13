#lang racket

(require racket/contract
         racket/match
         "types.rkt"
         "environment.rkt"
         "context.rkt"
         "utils.rkt"
         "../parser/ast.rkt")

(provide
 (contract-out
  [interpret-agent-chain (-> agent-chain? environment? any/c)]
  [interpret-agent (-> (or/c agent? node-reference?) environment? string?)]
  [interpret-agent-element (-> agent-element? environment? any/c)]
  [interpret-label (-> (or/c agent-label? #f) environment? (or/c string? #f))]
  [interpret-operation (-> (or/c operation? #f) environment? (or/c symbol? #f))]
  [make-agent-state (-> string? agent-state?)]
  [get-agent-state (-> string? agent-state?)]
  [update-agent-context! (-> string? any/c any/c void?)]
  [add-to-agent-history! (-> string? any/c void?)]))

;; Agent states management
(define agent-states (make-weak-hash))

;; @function make-agent-state
;; @description Creates a new agent state
;; @param id The agent identifier
;; @return A new agent state instance
(define (make-agent-state id)
  (unless (string? id)
    (error 'make-agent-state "Agent ID must be a string: ~v" id))
  (agent-state id (make-hash) '() (current-seconds)))

;; @function get-agent-state
;; @description Retrieves or creates an agent state
;; @param agent-id The agent identifier
;; @return The agent state instance
(define (get-agent-state agent-id)
  (unless (string? agent-id)
    (error 'get-agent-state "Agent ID must be a string: ~v" agent-id))
  (hash-ref! agent-states agent-id
             (λ () (make-agent-state agent-id))))

;; @function update-agent-context!
;; @description Updates an agent's context
;; @param agent-id The agent identifier
;; @param key Context key
;; @param value Context value
(define (update-agent-context! agent-id key value)
  (define state (get-agent-state agent-id))
  (touch-agent-state! state)
  (hash-set! (agent-state-context state) key value))

;; @function add-to-agent-history!
;; @description Adds an entry to an agent's history
;; @param agent-id The agent identifier
;; @param entry The history entry to add
(define (add-to-agent-history! agent-id entry)
  (define state (get-agent-state agent-id))
  (touch-agent-state! state)
  (set-agent-state-history!
   state
   (cons entry (agent-state-history state))))

;; @function interpret-agent
;; @description Interprets an agent reference or definition
;; @param agent The agent to interpret
;; @param env The current environment
;; @return The agent's identifier
(define (interpret-agent agent env)
  (match agent
    [(? agent? a)
     (define agent-id-obj (agent-identifier a))
     (define agent-name (agent-id-name agent-id-obj))
     (log-debug "Interpreting agent: ~a" agent-name)
     (define state (get-agent-state agent-name))
     (touch-agent-state! state)
     (add-to-agent-history! agent-name 'activated)
     agent-name]
    [(? node-reference? ref)
     (define ref-id-obj (node-reference-identifier ref))
     (define ref-name (agent-id-name ref-id-obj))
     (or (lookup-variable ref-name env)
         (error 'interpret-agent "Undefined agent reference: ~a" ref-name))]
    [_ (error 'interpret-agent "Invalid agent type: ~a" agent)]))

;; @function interpret-operation
;; @description Interprets an operation type
;; @param op The operation to interpret
;; @param env The current environment
;; @return The operation symbol or #f
(define (interpret-operation op env)
  (match op
    [#f #f]
    [(? operation? o)
     (define type (operation-type o))
     (unless (memq type '(fan-out sequential fan-in))
       (error 'interpret-operation "Invalid operation type: ~a" type))
     type]))

;; @function interpret-label
;; @description Interprets an agent label
;; @param label The label to interpret
;; @param env The current environment
;; @return The label string or #f
(define (interpret-label label env)
  (match label
    [#f #f]
    [(? agent-label? l) (agent-label-name l)]
    [_ (error 'interpret-label "Invalid label type: ~a" label)]))

;; @function interpret-agent-element
;; @description Interprets a single agent element in a chain
;; @param element The agent element to interpret
;; @param env The current environment
;; @return The result of agent element interpretation
(define (interpret-agent-element element env)
  (match element
    [(? agent-element? e)
     (define agent-result (interpret-agent (agent-element-agent e) env))
     (define op-result (interpret-operation (agent-element-operation e) env))
     (define label-result (interpret-label (agent-element-label e) env))
     (log-debug "Agent element interpreted: ~a ~a ~a"
                agent-result op-result label-result)
     agent-result]
    [_ (error 'interpret-agent-element "Invalid agent element: ~a" element)]))

;; @function interpret-agent-chain
;; @description Interprets an agent chain and its operations
;; @param chain The agent chain to interpret
;; @param env The current environment
;; @return The result of chain interpretation
(define (interpret-agent-chain chain env)
  (match chain
    [(? agent-chain? c)
     (define elements (agent-chain-elements c))
     (unless (pair? elements)
       (error 'interpret-agent-chain "Empty agent chain"))
     
     (define first-element (car elements))
     (define first-op (and (agent-element? first-element)
                          (agent-element-operation first-element)))
     
     (define flow-type 
       (if first-op
           (operation-type first-op)
           'sequential))
     
     (case flow-type
       [(fan-out) (handle-fan-out elements env)]
       [(fan-in) (handle-fan-in elements env)]
       [else (handle-sequential elements env)])]
    [_ (error 'interpret-agent-chain "Invalid agent chain: ~a" chain)]))

;; Helper functions for chain interpretation
(define (handle-fan-out elements env)
  (log-debug "Handling fan-out operation")
  (for/list ([element elements])
    (interpret-agent-element element env)))

(define (handle-fan-in elements env)
  (log-debug "Handling fan-in operation")
  (define results
    (for/list ([element elements])
      (interpret-agent-element element env)))
  (combine-results results))

(define (handle-sequential elements env)
  (log-debug "Handling sequential operation")
  (for/list ([element elements])
    (interpret-agent-element element env)))

(define (combine-results results)
  (if (null? results)
      '()
      results))

(module+ test
  (require rackunit)

  (test-case "Agent State Management"
    (define state (make-agent-state "test-agent"))
    (check-equal? (agent-state-id state) "test-agent")
    (check-true (hash? (agent-state-context state)))
    (check-true (list? (agent-state-history state)))
    
    (check-exn
     exn:fail?
     (λ () (make-agent-state 'not-a-string))))

  (test-case "Agent Interpretation"
    (define env (make-environment))
    (define test-agent (agent (agent-id "test")))
    (check-equal? (interpret-agent test-agent env) "test")
    
    (set-variable! "ref-agent" "referenced" env)
    (define ref (node-reference (agent-id "ref-agent")))
    (check-equal? (interpret-agent ref env) "referenced")
    
    (check-exn
     exn:fail?
     (λ () (interpret-agent "invalid" env))))

  (test-case "Operation Interpretation"
    (define env (make-environment))
    (check-eq? (interpret-operation (operation 'fan-out) env) 'fan-out)
    (check-eq? (interpret-operation (operation 'sequential) env) 'sequential)
    (check-eq? (interpret-operation (operation 'fan-in) env) 'fan-in)
    
    (check-exn
     exn:fail?
     (λ () (interpret-operation (operation 'invalid) env))))

  (test-case "Agent Chain Interpretation"
    (define env (make-environment))
    (define chain
      (agent-chain
       (list
        (agent-element (agent (agent-id "Agent1")) (operation 'sequential) #f)
        (agent-element (agent (agent-id "Agent2")) #f #f))))
    
    (check-equal?
     (interpret-agent-chain chain env)
     (list "Agent1" "Agent2"))))
