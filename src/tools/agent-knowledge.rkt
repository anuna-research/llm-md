#lang racket

#|
 @title{Agent Knowledge Management}
 @author{LLM-MD Development Team}
 @date{2025-01-31}

 Simple, practical enhancements to non-monotonic reasoning for agent systems.
 Uses existing context variables and agent state management to store beliefs
 and handle confidence-based reasoning and conflict resolution.
|#

(provide (contract-out
          (struct belief
                  ([proposition any/c] [confidence real?] [timestamp integer?] [source string?]))
          [add-agent-belief! (-> string? any/c real? string? void?)]
          [update-agent-belief! (-> string? any/c real? void?)]
          [query-agent-belief (-> string? any/c (or/c belief? #f))]
          [get-agent-confident-beliefs (->* (string?) (real?) (listof belief?))]
          [merge-agent-beliefs (-> (listof string?) string? void?)]
          [set-agent-confidence-threshold! (-> string? real? void?)]
          [agent-believes? (-> string? any/c boolean?)]
          [register-agent-knowledge-tools! (-> void?)]))

(require racket/contract
         racket/match
         racket/hash
         racket/logging
         "registry.rkt"
         "non-monotonic.rkt"
         "../interpreter/types.rkt"
         "../interpreter/agents.rkt"
         "../interpreter/environment.rkt")

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Simple Agent Knowledge System Using Existing Context
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @struct{belief}
;; @description{A belief with confidence and metadata}
;; @field[proposition]{any/c} The proposition being believed
;; @field[confidence]{real?} Confidence level (0.0 to 1.0)
;; @field[timestamp]{integer?} When the belief was created/updated
;; @field[source]{string?} Source of the belief
(struct belief (proposition confidence timestamp source) #:transparent #:mutable)

;; Constants for context variable keys
(define BELIEFS-KEY "agent-beliefs")
(define CONFIDENCE-THRESHOLD-KEY "confidence-threshold")

;; @function{get-agent-beliefs-hash}
;; @description{Get the beliefs hash from agent context, creating if needed}
;; @param[agent-id]{string?} The agent identifier
;; @returns{hash?} The agent's beliefs hash
(define (get-agent-beliefs-hash agent-id)
  (define state (get-agent-state agent-id))
  (define beliefs (hash-ref (agent-state-context state) BELIEFS-KEY #f))

  (unless beliefs
    (set! beliefs (make-hash))
    (hash-set! (agent-state-context state) BELIEFS-KEY beliefs))

  beliefs)

;; @function{get-agent-confidence-threshold}
;; @description{Get the confidence threshold for an agent}
;; @param[agent-id]{string?} The agent identifier
;; @returns{real?} The confidence threshold
(define (get-agent-confidence-threshold agent-id)
  (define state (get-agent-state agent-id))
  (hash-ref (agent-state-context state) CONFIDENCE-THRESHOLD-KEY 0.6))

;; @function{set-agent-confidence-threshold!}
;; @description{Set the confidence threshold for an agent}
;; @param[agent-id]{string?} The agent identifier
;; @param[threshold]{real?} The new threshold
;; @returns{void?}
(define (set-agent-confidence-threshold! agent-id threshold)
  (update-agent-context! agent-id CONFIDENCE-THRESHOLD-KEY threshold))

;; @function{add-agent-belief!}
;; @description{Add or update a belief for an agent}
;; @param[agent-id]{string?} The agent identifier
;; @param[prop]{any/c} The proposition
;; @param[confidence]{real?} Confidence level (0.0 to 1.0)
;; @param[source]{string?} Source of the belief
;; @returns{void?} Modifies the agent's context
(define (add-agent-belief! agent-id prop confidence source)
  (define beliefs-hash (get-agent-beliefs-hash agent-id))
  (define prop-key (proposition-key prop))
  (define existing (hash-ref beliefs-hash prop-key #f))

  (if existing
      ;; Update existing belief with weighted average
      (let ([new-conf (weighted-confidence existing
                                           (belief prop confidence (current-seconds) source))])
        (set-belief-confidence! existing new-conf)
        (set-belief-timestamp! existing (current-seconds)))
      ;; Add new belief
      (hash-set! beliefs-hash prop-key (belief prop confidence (current-seconds) source))))

;; @function{update-agent-belief!}
;; @description{Update confidence for a specific proposition}
;; @param[agent-id]{string?} The agent identifier
;; @param[prop]{any/c} The proposition to update
;; @param[new-confidence]{real?} New confidence level
;; @returns{void?} Modifies the agent's context
(define (update-agent-belief! agent-id prop new-confidence)
  (define beliefs-hash (get-agent-beliefs-hash agent-id))
  (define prop-key (proposition-key prop))
  (define existing (hash-ref beliefs-hash prop-key #f))

  (when existing
    (set-belief-confidence! existing new-confidence)
    (set-belief-timestamp! existing (current-seconds))))

;; @function{query-agent-belief}
;; @description{Query a specific belief from an agent}
;; @param[agent-id]{string?} The agent identifier
;; @param[prop]{any/c} The proposition to query
;; @returns{(or/c belief? #f)} The belief if found, #f otherwise
(define (query-agent-belief agent-id prop)
  (define beliefs-hash (get-agent-beliefs-hash agent-id))
  (define prop-key (proposition-key prop))
  (hash-ref beliefs-hash prop-key #f))

;; @function{get-agent-confident-beliefs}
;; @description{Get all beliefs above the confidence threshold for an agent}
;; @param[agent-id]{string?} The agent identifier
;; @param[threshold]{real?} Confidence threshold (uses agent's default if not provided)
;; @returns{(listof belief?)} High-confidence beliefs
(define (get-agent-confident-beliefs agent-id [threshold #f])
  (define beliefs-hash (get-agent-beliefs-hash agent-id))
  (define actual-threshold (or threshold (get-agent-confidence-threshold agent-id)))
  (filter (lambda (b) (>= (belief-confidence b) actual-threshold)) (hash-values beliefs-hash)))

;; @function{merge-agent-beliefs}
;; @description{Merge beliefs from multiple agents and store in target agent}
;; @param[source-agent-ids]{(listof string?)} Source agent IDs
;; @param[target-agent-id]{string?} Target agent ID to store merged beliefs
;; @returns{void?} Modifies target agent's context
(define (merge-agent-beliefs source-agent-ids target-agent-id)
  (define target-beliefs (get-agent-beliefs-hash target-agent-id))

  ;; Collect all unique propositions
  (define all-props (make-hash))

  (for ([agent-id source-agent-ids])
    (define beliefs-hash (get-agent-beliefs-hash agent-id))
    (for ([belief (hash-values beliefs-hash)])
      (define prop-key (proposition-key (belief-proposition belief)))
      (hash-update! all-props prop-key (lambda (existing) (cons belief existing)) '())))

  ;; For each proposition, compute consensus and add to target
  (for ([prop-key (hash-keys all-props)])
    (define beliefs-for-prop (hash-ref all-props prop-key))
    (define consensus-belief (compute-consensus beliefs-for-prop))
    (when consensus-belief
      (hash-set! target-beliefs prop-key consensus-belief))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Helper Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{proposition-key}
;; @description{Generate a key for a proposition for hashing}
(define (proposition-key prop)
  (cond
    [(proposition? prop) (format "~a:~a" (proposition-predicate prop) (proposition-args prop))]
    [else (format "~a" prop)]))

;; @function{weighted-confidence}
;; @description{Compute weighted confidence between existing and new belief}
(define (weighted-confidence existing new-belief)
  (define weight-existing 0.7) ; Prefer existing knowledge slightly
  (define weight-new 0.3)

  (+ (* weight-existing (belief-confidence existing)) (* weight-new (belief-confidence new-belief))))

;; @function{compute-consensus}
;; @description{Compute consensus belief from multiple agent beliefs}
(define (compute-consensus beliefs)
  (when (not (null? beliefs))
    (define avg-confidence (/ (apply + (map belief-confidence beliefs)) (length beliefs)))

    ;; Only create consensus if multiple agents agree and confidence is decent
    (if (and (> (length beliefs) 1) (>= avg-confidence 0.5))
        (belief (belief-proposition (first beliefs)) avg-confidence (current-seconds) "consensus")
        #f)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Convenience Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{agent-believes?}
;; @description{Check if an agent believes a proposition with sufficient confidence}
;; @param[agent-id]{string?} The agent identifier
;; @param[prop]{any/c} The proposition to check
;; @returns{boolean?} True if agent believes with sufficient confidence
(define (agent-believes? agent-id prop)
  (define belief-obj (query-agent-belief agent-id prop))
  (define threshold (get-agent-confidence-threshold agent-id))

  (and belief-obj (>= (belief-confidence belief-obj) threshold)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tool Registration
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{register-agent-knowledge-tools!}
;; @description{Register agent knowledge tools with the registry}
;; @returns{void?}
(define (register-agent-knowledge-tools!)
  (log-info "Registering agent knowledge tools...")

  (define operations
    (hash "add-belief"
          (lambda (params flags env)
            (define agent-id (hash-ref params 'agent-id))
            (define prop (hash-ref params 'proposition))
            (define confidence (hash-ref params 'confidence 0.8))
            (define source (hash-ref params 'source agent-id))

            (add-agent-belief! agent-id prop confidence source)
            (format "Added belief for ~a with confidence ~a" agent-id confidence))
          "update-belief"
          (lambda (params flags env)
            (define agent-id (hash-ref params 'agent-id))
            (define prop (hash-ref params 'proposition))
            (define confidence (hash-ref params 'confidence))

            (update-agent-belief! agent-id prop confidence)
            (format "Updated belief for ~a" agent-id))
          "query-belief"
          (lambda (params flags env)
            (define agent-id (hash-ref params 'agent-id))
            (define prop (hash-ref params 'proposition))

            (define belief-obj (query-agent-belief agent-id prop))

            (if belief-obj
                (hash 'exists
                      #t
                      'confidence
                      (belief-confidence belief-obj)
                      'timestamp
                      (belief-timestamp belief-obj)
                      'source
                      (belief-source belief-obj))
                (hash 'exists #f)))
          "agent-believes"
          (lambda (params flags env)
            (define agent-id (hash-ref params 'agent-id))
            (define prop (hash-ref params 'proposition))

            (agent-believes? agent-id prop))
          "get-confident-beliefs"
          (lambda (params flags env)
            (define agent-id (hash-ref params 'agent-id))
            (define threshold (hash-ref params 'threshold #f))

            (define confident-beliefs (get-agent-confident-beliefs agent-id threshold))

            (map (lambda (b)
                   (hash 'proposition
                         (belief-proposition b)
                         'confidence
                         (belief-confidence b)
                         'source
                         (belief-source b)))
                 confident-beliefs))
          "merge-beliefs"
          (lambda (params flags env)
            (define source-agents (hash-ref params 'source-agents))
            (define target-agent (hash-ref params 'target-agent "consensus"))

            (merge-agent-beliefs source-agents target-agent)
            (format "Merged beliefs from ~a into ~a" source-agents target-agent))
          "set-confidence-threshold"
          (lambda (params flags env)
            (define agent-id (hash-ref params 'agent-id))
            (define threshold (hash-ref params 'threshold))

            (set-agent-confidence-threshold! agent-id threshold)
            (format "Set confidence threshold for ~a to ~a" agent-id threshold))))

  (register-tool! "agent-knowledge" operations)
  (log-info "Agent knowledge tools registered successfully"))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit)

  (test-case "Adding and querying beliefs"
    (define agent-id "test-agent")
    (define prop (proposition 'weather '(sunny)))

    (add-agent-belief! agent-id prop 0.8 "sensor")
    (define queried (query-agent-belief agent-id prop))

    (check-true (belief? queried))
    (check-equal? (belief-confidence queried) 0.8)
    (check-equal? (belief-source queried) "sensor"))

  (test-case "Belief updating"
    (define agent-id "test-agent-2")
    (define prop (proposition 'weather '(rainy)))

    (add-agent-belief! agent-id prop 0.6 "initial")
    (update-agent-belief! agent-id prop 0.9)

    (define updated (query-agent-belief agent-id prop))
    (check-equal? (belief-confidence updated) 0.9))

  (test-case "Confident beliefs filtering"
    (define agent-id "test-agent-3")
    (set-agent-confidence-threshold! agent-id 0.7)

    (add-agent-belief! agent-id (proposition 'fact '(a)) 0.9 "high-conf")
    (add-agent-belief! agent-id (proposition 'fact '(b)) 0.5 "low-conf")

    (define confident (get-agent-confident-beliefs agent-id))
    (check-equal? (length confident) 1))

  (test-case "Agent believes predicate"
    (define agent-id "test-agent-4")
    (define prop (proposition 'reliable '(data)))

    (add-agent-belief! agent-id prop 0.8 "test")
    (check-true (agent-believes? agent-id prop))

    (add-agent-belief! agent-id (proposition 'unreliable '(data)) 0.3 "test")
    (check-false (agent-believes? agent-id (proposition 'unreliable '(data)))))

  (test-case "Belief merging"
    (define agent1 "agent1")
    (define agent2 "agent2")
    (define target "consensus")

    (define prop (proposition 'shared '(fact)))

    (add-agent-belief! agent1 prop 0.8 "agent1")
    (add-agent-belief! agent2 prop 0.6 "agent2")

    (merge-agent-beliefs (list agent1 agent2) target)
    (define merged-belief (query-agent-belief target prop))

    (check-true (belief? merged-belief))
    (check-true (> (belief-confidence merged-belief) 0.6))
    (check-true (< (belief-confidence merged-belief) 0.8))))
