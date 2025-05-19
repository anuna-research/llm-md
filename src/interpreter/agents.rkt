#lang racket

(require racket/contract
         racket/match
         racket/future
         net/url
         "../logging.rkt"
         "types.rkt"
         "environment.rkt"
         "context.rkt"
         "utils.rkt"
         "../parser/ast.rkt"
         "../parser/parser.rkt"
         "../llms/api.rkt"
         "../llms/types.rkt"
         "../llms/utils.rkt"
         "../llms/providers.rkt"
         "../llms/enhanced-providers.rkt")

(provide (contract-out [resolve-agent (-> (or/c agent? node-reference?) execution-context? string?)]
                       [agent-id->config
                        (-> string? execution-context? (or/c provider-config? path-string? url?))]
                       [interpret-agent-chain (-> agent-chain? environment? any/c)]
                       [interpret-agent (-> (or/c agent? node-reference?) environment? string?)]
                       [interpret-agent-element (-> agent-element? environment? any/c)]
                       [interpret-label (-> (or/c agent-label? #f) environment? (or/c string? #f))]
                       [interpret-operation (-> (or/c operation? #f) environment? (or/c symbol? #f))]
                       [make-agent-state (-> string? agent-state?)]
                       [get-agent-state (-> string? agent-state?)]
                       [update-agent-context! (-> string? any/c any/c void?)]
                       [add-to-agent-history! (-> string? any/c void?)]))

;; @function resolve-agent
;; @param agent An agent struct or agent reference
;; @param context The current execution context
;; @returns The resolved agent identifier or file path
(define (resolve-agent agent context)
  (match agent
    [(? agent? a)
     (define id (agent-id-name (agent-identifier a)))
     (cond
       [(string=? id "assistant") "default"]
       [else id])]

    [(? node-reference? ref)
     (define var-name (agent-id-name (node-reference-identifier ref)))
     (define var-value (lookup-variable var-name (execution-context-variables context)))
     (cond
       [(llm-urn? var-value) (format "~a:~a" (llm-urn-provider var-value) (llm-urn-model var-value))]
       [(string? var-value) var-value] ; Assume file path or URL
       [else (error 'resolve-agent "Invalid agent reference: ~a" var-name)])]))

;; @function agent-id->config
;; @description Converts a resolved agent identifier to the appropriate configuration
;; @param agent-id The resolved agent identifier
;; @param context The current execution context
;; @return Provider config, file path, or URL
;; @throws exn:fail? If an unrecognized agent ID is encountered
(define (agent-id->config agent-id context)
  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Error in agent-id->config: ~a" (exn-message e))
                               (raise e))])
    (cond
      [(string=? agent-id "default") (get-enhanced-provider-config 'anthropic)]

      [(regexp-match? #rx"^([a-zA-Z0-9-]+):([a-zA-Z0-9-]+)$" agent-id)
       (define parts (string-split agent-id ":"))
       (define provider (string->symbol (first parts)))
       (define model (second parts))
       (get-enhanced-provider-config provider model)]

      [(file-exists? agent-id) agent-id]

      [(string->url agent-id) agent-id]

      [else (error 'agent-id->config "Unrecognized agent ID: ~a" agent-id)])))

;; Agent states management
(define agent-states (make-weak-hash))

;; Chain execution state: (chain-id -> hash of results by agent)
(define chain-results (make-hash))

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
  (hash-ref! agent-states agent-id (λ () (make-agent-state agent-id))))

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
  (set-agent-state-history! state (cons entry (agent-state-history state))))

;; @function generate-chain-id
;; @description Generates a unique ID for an agent chain
;; @return A unique chain identifier
(define (generate-chain-id)
  (symbol->string (gensym 'chain)))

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
;; @param chain-id Optional chain ID for tracking in fan-out/fan-in operations
;; @return The result of agent element interpretation
(define (interpret-agent-element element env [chain-id #f])
  (match element
    [(? agent-element? e)
     (define agent-result (interpret-agent (agent-element-agent e) env))
     (define op-result (interpret-operation (agent-element-operation e) env))
     (define label-result (interpret-label (agent-element-label e) env))

     (log-debug "Agent element interpreted: ~a ~a ~a" agent-result op-result label-result)

     ;; Store the result in the chain results if we're tracking a chain
     (when chain-id
       (define results-hash (hash-ref! chain-results chain-id (λ () (make-hash))))
       (hash-set! results-hash agent-result agent-result))

     ;; Record the operation in agent history
     (add-to-agent-history! agent-result
                            (list 'operation op-result 'in-chain (or chain-id 'standalone)))

     agent-result]
    [_ (error 'interpret-agent-element "Invalid agent element: ~a" element)]))

;; @function find-operation-boundaries
;; @description Finds boundaries between different operations in a chain
;; @param elements List of agent elements
;; @param env The current environment
;; @return List of (start-index operation-type end-index) triples
(define (find-operation-boundaries elements env)
  (define boundaries '())
  (define current-op #f)
  (define current-start 0)

  (for ([element elements]
        [index (in-naturals)])
    (define op (and (agent-element? element) (agent-element-operation element)))
    (define op-type (and op (interpret-operation op env)))

    (when (and op-type (not (eq? op-type current-op)))
      ;; Found a new operation type
      (when current-op
        ;; Record the previous operation boundary
        (set! boundaries (cons (list current-start current-op index) boundaries)))
      ;; Start a new boundary
      (set! current-op op-type)
      (set! current-start index)))

  ;; Add the final boundary
  (when current-op
    (set! boundaries (cons (list current-start current-op (length elements)) boundaries)))

  ;; If no operations were found, treat the whole chain as sequential
  (if (null? boundaries)
      (list (list 0 'sequential (length elements)))
      (reverse boundaries)))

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

     ;; Generate a unique chain ID for this execution
     (define chain-id (generate-chain-id))

     ;; Find operation boundaries in the chain
     (define boundaries (find-operation-boundaries elements env))

     ;; Process each operation segment
     (define results '())

     (for ([boundary boundaries])
       (match-define (list start-idx op-type end-idx) boundary)
       (define segment-elements (take (drop elements start-idx) (- end-idx start-idx)))

       (define segment-results
         (case op-type
           [(fan-out) (handle-fan-out segment-elements env chain-id)]
           [(fan-in) (handle-fan-in segment-elements env chain-id)]
           [else (handle-sequential segment-elements env chain-id)]))

       (set! results (append results segment-results)))

     results]
    [_ (error 'interpret-agent-chain "Invalid agent chain: ~a" chain)]))

;; @function handle-fan-out
;; @description Handles fan-out operations by processing elements concurrently
;; @param elements List of agent elements to process
;; @param env The current environment
;; @param chain-id Unique identifier for this chain execution
;; @return List of results from all elements
(define (handle-fan-out elements env chain-id)
  (log-debug "Handling fan-out operation for chain ~a" chain-id)

  ;; Store the operation type in each agent's history
  (for ([element elements])
    (match element
      [(? agent-element? e)
       (define agent-name (agent-id-name (agent-identifier (agent-element-agent e))))
       (add-to-agent-history! agent-name (list 'fan-out-start chain-id))]))

  ;; Process elements concurrently using futures
  (define futures
    (for/list ([element elements])
      (future (λ () (interpret-agent-element element env chain-id)))))

  ;; Wait for all futures to complete and gather results
  (define results (map touch futures))

  ;; Record completion in each agent's history
  (for ([agent-name results])
    (add-to-agent-history! agent-name (list 'fan-out-complete chain-id)))

  results)

;; @function handle-fan-in
;; @description Handles fan-in operations by collecting and combining results
;; @param elements List of agent elements to process
;; @param env The current environment
;; @param chain-id Unique identifier for this chain execution
;; @return Combined results from all input branches
(define (handle-fan-in elements env chain-id)
  (log-debug "Handling fan-in operation for chain ~a" chain-id)

  ;; Identify the target agent (last element)
  (define target-element (last elements))
  (define target-agent-name (interpret-agent (agent-element-agent target-element) env))

  ;; Record fan-in start in target agent's history
  (add-to-agent-history! target-agent-name (list 'fan-in-start chain-id))

  ;; Process all source elements (all but the last element)
  (define source-elements (drop-right elements 1))
  (define source-results
    (for/list ([element source-elements])
      (interpret-agent-element element env chain-id)))

  ;; Create a combined context for the target agent based on source agents
  (for ([source-name source-results])
    (define source-state (get-agent-state source-name))
    (define source-context (agent-state-context source-state))

    ;; Merge this source agent's context into the target agent's context
    (for ([(key value) (in-hash source-context)])
      (update-agent-context! target-agent-name key value)))

  ;; Process the target element with the combined context
  (define target-result (interpret-agent-element target-element env chain-id))

  ;; Record fan-in complete in target agent's history
  (add-to-agent-history! target-agent-name (list 'fan-in-complete chain-id source-results))

  ;; Return all results with the target as the last element
  (append source-results (list target-result)))

;; @function handle-sequential
;; @description Handles sequential operations by processing elements in order
;; @param elements List of agent elements to process
;; @param env The current environment
;; @param chain-id Unique identifier for this chain execution
;; @return List of results from all elements
(define (handle-sequential elements env chain-id)
  (log-debug "Handling sequential operation for chain ~a" chain-id)

  ;; Pass state from one agent to the next
  (define results '())
  (define previous-agent #f)

  (for ([element elements])
    ;; Process this element
    (define agent-name (interpret-agent-element element env chain-id))

    ;; If we have a previous agent, pass its context to this one
    (when previous-agent
      (define prev-state (get-agent-state previous-agent))
      (define prev-context (agent-state-context prev-state))

      ;; Copy relevant context from previous to current
      (for ([(key value) (in-hash prev-context)])
        (when (and (string? key) (string-prefix? key "share:"))
          (update-agent-context! agent-name key value))))

    ;; Record the sequence step
    (add-to-agent-history! agent-name
                           (list 'sequential-step
                                 chain-id
                                 (if previous-agent
                                     (list 'after previous-agent)
                                     'start)))

    ;; Update results and previous agent
    (set! results (append results (list agent-name)))
    (set! previous-agent agent-name))

  results)

;; @function combine-results
;; @description Combines results from multiple agents
;; @param results List of results to combine
;; @return Combined results
(define (combine-results results)
  (cond
    [(null? results) '()]
    [(= (length results) 1) (car results)]
    ;; Simple concatenation for now
    ;; In a real implementation, this might depend on the agent types
    [else results]))

(module+ test
  (require rackunit)

  (test-case "Agent State Management"
    (define state (make-agent-state "test-agent"))
    (check-equal? (agent-state-id state) "test-agent")
    (check-true (hash? (agent-state-context state)))
    (check-true (list? (agent-state-history state)))

    (check-exn exn:fail? (λ () (make-agent-state 'not-a-string))))

  (test-case "Agent Interpretation"
    (define env (make-environment))
    (define test-agent (agent (agent-id "test")))
    (check-equal? (interpret-agent test-agent env) "test")

    (set-variable! "ref-agent" "referenced" env)
    (define ref (node-reference (agent-id "ref-agent")))
    (check-equal? (interpret-agent ref env) "referenced")

    (check-exn exn:fail? (λ () (interpret-agent "invalid" env))))

  (test-case "Operation Interpretation"
    (define env (make-environment))
    (check-eq? (interpret-operation (operation 'fan-out) env) 'fan-out)
    (check-eq? (interpret-operation (operation 'sequential) env) 'sequential)
    (check-eq? (interpret-operation (operation 'fan-in) env) 'fan-in)

    (check-exn exn:fail? (λ () (interpret-operation (operation 'invalid) env))))

  (test-case "Sequential Agent Chain"
    (define env (make-environment))
    (define chain
      (agent-chain (list (agent-element (agent (agent-id "Agent1")) (operation 'sequential) #f)
                         (agent-element (agent (agent-id "Agent2")) #f #f))))

    (define results (interpret-agent-chain chain env))
    (check-equal? results (list "Agent1" "Agent2"))

    ;; Check agent history for sequential execution
    (define agent1-state (get-agent-state "Agent1"))
    (define agent2-state (get-agent-state "Agent2"))

    (check-true (ormap (λ (entry) (and (list? entry) (eq? (car entry) 'sequential-step)))
                       (agent-state-history agent1-state)))

    (check-true (ormap (λ (entry) (and (list? entry) (eq? (car entry) 'sequential-step)))
                       (agent-state-history agent2-state))))

  (test-case "Fan-out Agent Chain"
    (define env (make-environment))
    (define chain
      (agent-chain (list (agent-element (agent (agent-id "SourceAgent")) (operation 'fan-out) #f)
                         (agent-element (agent (agent-id "TargetAgent1")) #f #f)
                         (agent-element (agent (agent-id "TargetAgent2")) #f #f))))

    (define results (interpret-agent-chain chain env))

    ;; Order might vary due to concurrency, so check membership individually
    (check-not-false (member "SourceAgent" results))
    (check-not-false (member "TargetAgent1" results))
    (check-not-false (member "TargetAgent2" results))
    (check-equal? (length results) 3)

    ;; Check that fan-out operations were recorded in history
    (define source-state (get-agent-state "SourceAgent"))
    (check-true (ormap (λ (entry) (and (list? entry) (eq? (car entry) 'fan-out-start)))
                       (agent-state-history source-state))))

  (test-case "Fan-in Agent Chain"
    (define env (make-environment))
    (define chain
      (agent-chain (list (agent-element (agent (agent-id "SourceAgent1")) (operation 'fan-in) #f)
                         (agent-element (agent (agent-id "SourceAgent2")) #f #f)
                         (agent-element (agent (agent-id "TargetAgent")) #f #f))))

    ;; Set some context in source agents to test context merging
    (update-agent-context! "SourceAgent1" "share:data" "value1")
    (update-agent-context! "SourceAgent2" "share:data2" "value2")

    (define results (interpret-agent-chain chain env))

    ;; Check that all agents are in results
    (check-equal? (length results) 3)
    (check-equal? (last results) "TargetAgent")
    (check-not-false (member "SourceAgent1" results))
    (check-not-false (member "SourceAgent2" results))

    ;; Check that target agent received context from sources
    (define target-state (get-agent-state "TargetAgent"))
    (define target-context (agent-state-context target-state))

    (check-equal? (hash-ref target-context "share:data" #f) "value1")
    (check-equal? (hash-ref target-context "share:data2" #f) "value2")

    ;; Check that fan-in operations were recorded in history
    (check-true (ormap (λ (entry) (and (list? entry) (eq? (car entry) 'fan-in-complete)))
                       (agent-state-history target-state))))

  (test-case "Complex Agent Chain with Mixed Operations"
    (define env (make-environment))

    ;; Create a chain with fan-out to two agents, then fan-in to one agent
    (define chain
      (agent-chain ;; First a fan-out from Coordinator to Worker1 and Worker2
       (list (agent-element (agent (agent-id "Coordinator")) (operation 'fan-out) #f)
             (agent-element (agent (agent-id "Worker1")) #f #f)
             (agent-element (agent (agent-id "Worker2")) #f #f)
             ;; Then fan-in from Worker1 and Worker2 to Aggregator
             (agent-element (agent (agent-id "Worker1")) (operation 'fan-in) #f)
             (agent-element (agent (agent-id "Worker2")) #f #f)
             (agent-element (agent (agent-id "Aggregator")) #f #f))))

    ;; Add some context to workers
    (update-agent-context! "Worker1" "share:data" "worker1-result")
    (update-agent-context! "Worker2" "share:data" "worker2-result")

    (define results (interpret-agent-chain chain env))

    ;; Check that the expected agents are in the results
    (check-not-false (member "Coordinator" results))
    (check-not-false (member "Worker1" results))
    (check-not-false (member "Worker2" results))
    (check-not-false (member "Aggregator" results))

    ;; Check that aggregator received combined context
    (define agg-state (get-agent-state "Aggregator"))
    (define agg-context (agent-state-context agg-state))

    (check-equal? (hash-ref agg-context "share:data" #f) "worker2-result")

    ;; Check that operations were recorded in agent histories
    (check-true (ormap (λ (entry) (and (list? entry) (eq? (car entry) 'fan-out-start)))
                       (agent-state-history (get-agent-state "Coordinator"))))

    (check-true (ormap (λ (entry) (and (list? entry) (eq? (car entry) 'fan-in-complete)))
                       (agent-state-history agg-state)))))
