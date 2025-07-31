#lang racket

#|
 @title{Agent Belief System for Non-Monotonic Reasoning}
 @author{LLM-MD Development Team}
 @date{2025-01-31}

 This module extends the non-monotonic logic tool with multi-agent capabilities,
 including belief revision, conflict resolution, agent-specific knowledge bases,
 and temporal reasoning for heterogeneous agent systems.
|#

(provide (contract-out
          (struct agent-belief-system
                  ([agent-id string?] [beliefs hash?]
                                      [default-rules (listof any/c)]
                                      [authority-level real?]
                                      [trust-network hash?]
                                      [last-updated integer?]))
          (struct belief-entry
                  ([proposition any/c] [confidence real?]
                                       [source-agent string?]
                                       [timestamp integer?]
                                       [evidence (listof any/c)]
                                       [revision-count integer?]))
          (struct conflict-resolution-strategy ([type symbol?] [params hash?]))
          [make-agent-belief-system (-> string? agent-belief-system?)]
          [add-belief! (-> agent-belief-system? belief-entry? void?)]
          [revise-belief! (-> agent-belief-system? belief-entry? void?)]
          [query-beliefs (-> agent-belief-system? symbol? (listof belief-entry?))]
          [resolve-conflicts
           (-> (listof belief-entry?) conflict-resolution-strategy? (listof belief-entry?))]
          [merge-agent-beliefs
           (-> (listof agent-belief-system?) conflict-resolution-strategy? agent-belief-system?)]
          [get-belief-confidence (-> belief-entry? real?)]
          [temporal-decay! (-> agent-belief-system? real? void?)]
          [register-agent-belief-tools! (-> void?)]))

(require racket/contract
         racket/match
         racket/set
         racket/hash
         racket/logging
         racket/date
         "registry.rkt"
         "non-monotonic.rkt"
         "../interpreter/types.rkt")

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Enhanced Data Structures for Multi-Agent Systems
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @struct{belief-entry}
;; @description{A belief held by an agent with metadata}
;; @field[proposition]{proposition?} The logical proposition
;; @field[confidence]{real?} Confidence level (0.0 to 1.0)
;; @field[source-agent]{string?} Agent that originated this belief
;; @field[timestamp]{integer?} When the belief was created/updated
;; @field[evidence]{(listof any/c)} Supporting evidence
;; @field[revision-count]{integer?} How many times this belief was revised
(struct belief-entry (proposition confidence source-agent timestamp evidence revision-count)
  #:transparent
  #:mutable)

;; @struct{agent-belief-system}
;; @description{Complete belief system for a single agent}
;; @field[agent-id]{string?} Unique agent identifier
;; @field[beliefs]{(hash/c symbol? (listof belief-entry?))} Beliefs indexed by predicate
;; @field[default-rules]{(listof proposition?)} Default/circumscription rules
;; @field[authority-level]{real?} How authoritative this agent is (0.0 to 1.0)
;; @field[trust-network]{(hash/c string? real?)} Trust levels for other agents
;; @field[last-updated]{integer?} Last update timestamp
(struct agent-belief-system
        (agent-id beliefs default-rules authority-level trust-network last-updated)
  #:transparent
  #:mutable)

;; @struct{conflict-resolution-strategy}
;; @description{Strategy for resolving conflicts between agent beliefs}
;; @field[type]{symbol?} Type of resolution: 'authority, 'confidence, 'consensus, 'temporal
;; @field[params]{hash?} Strategy-specific parameters
(struct conflict-resolution-strategy (type params) #:transparent)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Core Agent Belief Management
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{make-agent-belief-system}
;; @description{Create a new belief system for an agent}
;; @param[agent-id]{string?} Unique identifier for the agent
;; @returns{agent-belief-system?} New belief system
(define (make-agent-belief-system agent-id)
  (agent-belief-system agent-id
                       (make-hash)
                       '()
                       0.5 ; Default authority level
                       (make-hash)
                       (current-seconds)))

;; @function{add-belief!}
;; @description{Add a new belief to an agent's belief system}
;; @param[abs]{agent-belief-system?} The agent's belief system
;; @param[belief]{belief-entry?} The belief to add
;; @returns{void?} Modifies the belief system
(define (add-belief! abs belief)
  (define predicate-sym (proposition-predicate (belief-entry-proposition belief)))
  (define existing-beliefs (hash-ref (agent-belief-system-beliefs abs) predicate-sym '()))

  ;; Check for conflicts with existing beliefs
  (define conflicting-beliefs
    (filter (lambda (existing) (beliefs-conflict? belief existing)) existing-beliefs))

  (when (not (null? conflicting-beliefs))
    (log-debug "Agent ~a: Adding belief conflicts with ~a existing beliefs"
               (agent-belief-system-agent-id abs)
               (length conflicting-beliefs)))

  ;; Add the new belief
  (hash-set! (agent-belief-system-beliefs abs) predicate-sym (cons belief existing-beliefs))

  ;; Update timestamp
  (set-agent-belief-system-last-updated! abs (current-seconds)))

;; @function{revise-belief!}
;; @description{Revise an existing belief with new information}
;; @param[abs]{agent-belief-system?} The agent's belief system
;; @param[new-belief]{belief-entry?} The updated belief
;; @returns{void?} Modifies the belief system
(define (revise-belief! abs new-belief)
  (define predicate-sym (proposition-predicate (belief-entry-proposition new-belief)))
  (define existing-beliefs (hash-ref (agent-belief-system-beliefs abs) predicate-sym '()))

  ;; Find matching belief to revise
  (define matching-belief
    (findf (lambda (existing) (beliefs-match? new-belief existing)) existing-beliefs))

  (if matching-belief
      ;; Update existing belief
      (begin
        (set-belief-entry-confidence! matching-belief
                                      (weighted-average-confidence matching-belief new-belief))
        (set-belief-entry-timestamp! matching-belief (current-seconds))
        (set-belief-entry-evidence! matching-belief
                                    (append (belief-entry-evidence matching-belief)
                                            (belief-entry-evidence new-belief)))
        (set-belief-entry-revision-count! matching-belief
                                          (+ (belief-entry-revision-count matching-belief) 1)))
      ;; Add as new belief if no match found
      (add-belief! abs new-belief))

  (set-agent-belief-system-last-updated! abs (current-seconds)))

;; @function{query-beliefs}
;; @description{Query beliefs by predicate}
;; @param[abs]{agent-belief-system?} The agent's belief system
;; @param[predicate]{symbol?} The predicate to query
;; @returns{(listof belief-entry?)} Matching beliefs
(define (query-beliefs abs predicate)
  (hash-ref (agent-belief-system-beliefs abs) predicate '()))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Conflict Resolution Mechanisms
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{resolve-conflicts}
;; @description{Resolve conflicts between multiple beliefs}
;; @param[conflicting-beliefs]{(listof belief-entry?)} Beliefs in conflict
;; @param[strategy]{conflict-resolution-strategy?} Resolution strategy
;; @returns{(listof belief-entry?)} Resolved beliefs
(define (resolve-conflicts conflicting-beliefs strategy)
  (match (conflict-resolution-strategy-type strategy)
    ['authority (resolve-by-authority conflicting-beliefs strategy)]
    ['confidence (resolve-by-confidence conflicting-beliefs strategy)]
    ['consensus (resolve-by-consensus conflicting-beliefs strategy)]
    ['temporal (resolve-by-temporal conflicting-beliefs strategy)]
    [_
     (error 'resolve-conflicts
            "Unknown resolution strategy: ~a"
            (conflict-resolution-strategy-type strategy))]))

;; @function{resolve-by-authority}
;; @description{Resolve conflicts based on agent authority levels}
(define (resolve-by-authority beliefs strategy)
  (define authority-map
    (hash-ref (conflict-resolution-strategy-params strategy) 'authority-map (make-hash)))
  (define sorted-beliefs
    (sort beliefs
          (lambda (a b)
            (define auth-a (hash-ref authority-map (belief-entry-source-agent a) 0.5))
            (define auth-b (hash-ref authority-map (belief-entry-source-agent b) 0.5))
            (> auth-a auth-b))))
  (list (first sorted-beliefs)))

;; @function{resolve-by-confidence}
;; @description{Resolve conflicts based on confidence levels}
(define (resolve-by-confidence beliefs strategy)
  (define threshold (hash-ref (conflict-resolution-strategy-params strategy) 'threshold 0.7))
  (filter (lambda (belief) (>= (belief-entry-confidence belief) threshold))
          (sort beliefs (lambda (a b) (> (belief-entry-confidence a) (belief-entry-confidence b))))))

;; @function{resolve-by-consensus}
;; @description{Resolve conflicts based on consensus among agents}
(define (resolve-by-consensus beliefs strategy)
  (define min-support (hash-ref (conflict-resolution-strategy-params strategy) 'min-support 2))
  (define grouped-beliefs (group-similar-beliefs beliefs))
  (filter (lambda (group) (>= (length group) min-support)) grouped-beliefs))

;; @function{resolve-by-temporal}
;; @description{Resolve conflicts based on recency}
(define (resolve-by-temporal beliefs strategy)
  (define max-age (hash-ref (conflict-resolution-strategy-params strategy) 'max-age-seconds 3600))
  (define current-time (current-seconds))
  (filter (lambda (belief) (<= (- current-time (belief-entry-timestamp belief)) max-age)) beliefs))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Multi-Agent Belief Merging
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{merge-agent-beliefs}
;; @description{Merge beliefs from multiple agents into a consensus view}
;; @param[agent-systems]{(listof agent-belief-system?)} Agent belief systems to merge
;; @param[strategy]{conflict-resolution-strategy?} Resolution strategy for conflicts
;; @returns{agent-belief-system?} Merged belief system
(define (merge-agent-beliefs agent-systems strategy)
  (define merged-system (make-agent-belief-system "consensus"))

  ;; Collect all predicates across all agents
  (define all-predicates (mutable-set))
  (for ([abs agent-systems])
    (for ([predicate (hash-keys (agent-belief-system-beliefs abs))])
      (set-add! all-predicates predicate)))

  ;; For each predicate, collect and resolve conflicts
  (for ([predicate (set->list all-predicates)])
    (define all-beliefs-for-predicate
      (apply append (map (lambda (abs) (query-beliefs abs predicate)) agent-systems)))

    (when (not (null? all-beliefs-for-predicate))
      ;; Group conflicting beliefs
      (define belief-groups (group-conflicting-beliefs all-beliefs-for-predicate))

      ;; Resolve each group of conflicts
      (for ([group belief-groups])
        (define resolved-beliefs (resolve-conflicts group strategy))
        (for ([belief resolved-beliefs])
          (add-belief! merged-system belief)))))

  merged-system)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Temporal Reasoning and Belief Decay
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{temporal-decay!}
;; @description{Apply temporal decay to belief confidence}
;; @param[abs]{agent-belief-system?} The agent's belief system
;; @param[decay-rate]{real?} Decay rate per time unit
;; @returns{void?} Modifies belief confidences
(define (temporal-decay! abs decay-rate)
  (define current-time (current-seconds))
  (define beliefs-hash (agent-belief-system-beliefs abs))

  (for ([predicate (hash-keys beliefs-hash)])
    (define belief-list (hash-ref beliefs-hash predicate))
    (for ([belief belief-list])
      (define age (- current-time (belief-entry-timestamp belief)))
      (define decay-factor (exp (* (- decay-rate) age)))
      (define new-confidence (* (belief-entry-confidence belief) decay-factor))
      (set-belief-entry-confidence! belief (max 0.0 (min 1.0 new-confidence))))))

;; @function{get-belief-confidence}
;; @description{Get the current confidence of a belief}
;; @param[belief]{belief-entry?} The belief entry
;; @returns{real?} Current confidence level
(define (get-belief-confidence belief)
  (belief-entry-confidence belief))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Utility Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{beliefs-conflict?}
;; @description{Check if two beliefs are in conflict}
(define (beliefs-conflict? belief1 belief2)
  (define prop1 (belief-entry-proposition belief1))
  (define prop2 (belief-entry-proposition belief2))

  ;; Simple conflict detection: same predicate but different truth values
  ;; This could be enhanced with more sophisticated conflict detection
  (and (eq? (proposition-predicate prop1) (proposition-predicate prop2))
       (equal? (proposition-args prop1) (proposition-args prop2))
       (not (equal? prop1 prop2))))

;; @function{beliefs-match?}
;; @description{Check if two beliefs refer to the same proposition}
(define (beliefs-match? belief1 belief2)
  (define prop1 (belief-entry-proposition belief1))
  (define prop2 (belief-entry-proposition belief2))
  (and (eq? (proposition-predicate prop1) (proposition-predicate prop2))
       (equal? (proposition-args prop1) (proposition-args prop2))))

;; @function{weighted-average-confidence}
;; @description{Calculate weighted average confidence between two beliefs}
(define (weighted-average-confidence belief1 belief2)
  (define weight1 (belief-entry-revision-count belief1))
  (define weight2 (belief-entry-revision-count belief2))
  (define total-weight (+ weight1 weight2))
  (if (= total-weight 0)
      (/ (+ (belief-entry-confidence belief1) (belief-entry-confidence belief2)) 2)
      (/ (+ (* weight1 (belief-entry-confidence belief1))
            (* weight2 (belief-entry-confidence belief2)))
         total-weight)))

;; @function{group-similar-beliefs}
;; @description{Group beliefs by similarity}
(define (group-similar-beliefs beliefs)
  ;; Simplified grouping by proposition equality
  (define groups (make-hash))
  (for ([belief beliefs])
    (define key (belief-entry-proposition belief))
    (hash-update! groups key (lambda (existing) (cons belief existing)) '()))
  (hash-values groups))

;; @function{group-conflicting-beliefs}
;; @description{Group beliefs by conflict sets}
(define (group-conflicting-beliefs beliefs)
  ;; For now, return individual beliefs as separate groups
  ;; This could be enhanced with sophisticated conflict detection
  (map list beliefs))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tool Registration for Agent Belief System
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{register-agent-belief-tools!}
;; @description{Register agent belief system tools with the registry}
;; @returns{void?}
(define (register-agent-belief-tools!)
  (log-info "Registering agent belief system tools...")

  (define operations
    (hash "create-agent-belief-system"
          (lambda (params flags env)
            (define agent-id (hash-ref params 'agent-id))
            (make-agent-belief-system agent-id))
          "add-agent-belief"
          (lambda (params flags env)
            (define abs (hash-ref params 'belief-system))
            (define prop (hash-ref params 'proposition))
            (define confidence (hash-ref params 'confidence 0.8))
            (define source-agent (hash-ref params 'source-agent "unknown"))
            (define evidence (hash-ref params 'evidence '()))

            (define belief (belief-entry prop confidence source-agent (current-seconds) evidence 0))
            (add-belief! abs belief)
            belief)
          "revise-agent-belief"
          (lambda (params flags env)
            (define abs (hash-ref params 'belief-system))
            (define prop (hash-ref params 'proposition))
            (define new-confidence (hash-ref params 'confidence))
            (define source-agent (hash-ref params 'source-agent "unknown"))
            (define evidence (hash-ref params 'evidence '()))

            (define new-belief
              (belief-entry prop new-confidence source-agent (current-seconds) evidence 1))
            (revise-belief! abs new-belief)
            new-belief)
          "query-agent-beliefs"
          (lambda (params flags env)
            (define abs (hash-ref params 'belief-system))
            (define predicate (string->symbol (hash-ref params 'predicate)))
            (query-beliefs abs predicate))
          "merge-agent-beliefs"
          (lambda (params flags env)
            (define agent-systems (hash-ref params 'agent-systems))
            (define strategy-type (string->symbol (hash-ref params 'strategy "confidence")))
            (define strategy-params (hash-ref params 'strategy-params (hash)))

            (define strategy (conflict-resolution-strategy strategy-type strategy-params))
            (merge-agent-beliefs agent-systems strategy))
          "apply-temporal-decay"
          (lambda (params flags env)
            (define abs (hash-ref params 'belief-system))
            (define decay-rate (hash-ref params 'decay-rate 0.001))
            (temporal-decay! abs decay-rate)
            abs)))

  (register-tool! "agent-beliefs" operations)
  (log-info "Agent belief system tools registered successfully"))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit)

  (test-case "Agent belief system creation"
    (define abs (make-agent-belief-system "test-agent"))
    (check-true (agent-belief-system? abs))
    (check-equal? (agent-belief-system-agent-id abs) "test-agent"))

  (test-case "Adding and querying beliefs"
    (define abs (make-agent-belief-system "test-agent"))
    (define prop (proposition 'test '(value)))
    (define belief (belief-entry prop 0.8 "test-agent" (current-seconds) '() 0))

    (add-belief! abs belief)
    (define queried (query-beliefs abs 'test))
    (check-equal? (length queried) 1)
    (check-equal? (first queried) belief))

  (test-case "Belief revision"
    (define abs (make-agent-belief-system "test-agent"))
    (define prop (proposition 'test '(value)))
    (define belief1 (belief-entry prop 0.6 "test-agent" (current-seconds) '() 0))
    (define belief2 (belief-entry prop 0.9 "test-agent" (current-seconds) '() 0))

    (add-belief! abs belief1)
    (revise-belief! abs belief2)

    (define queried (query-beliefs abs 'test))
    (check-equal? (length queried) 1)
    (check-true (> (belief-entry-confidence (first queried)) 0.6)))

  (test-case "Multi-agent belief merging"
    (define abs1 (make-agent-belief-system "agent1"))
    (define abs2 (make-agent-belief-system "agent2"))

    (define prop (proposition 'shared '(info)))
    (define belief1 (belief-entry prop 0.7 "agent1" (current-seconds) '() 0))
    (define belief2 (belief-entry prop 0.9 "agent2" (current-seconds) '() 0))

    (add-belief! abs1 belief1)
    (add-belief! abs2 belief2)

    (define strategy (conflict-resolution-strategy 'confidence (hash 'threshold 0.8)))
    (define merged (merge-agent-beliefs (list abs1 abs2) strategy))

    (check-true (agent-belief-system? merged))
    (define merged-beliefs (query-beliefs merged 'shared))
    (check-equal? (length merged-beliefs) 1)))
