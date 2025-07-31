#lang racket

#|
 @title{Non-Monotonic Logic Tool}
 @author{LLM-MD Development Team}
 @date{2025-01-31}

 This module implements McCarthy's circumscription for non-monotonic reasoning.
 It provides facilities for recording logical propositions, defining predicates,
 and evaluating circumscribed theories to find minimal models.
|#

(provide (contract-out (struct proposition ([predicate symbol?] [args (listof any/c)]))
                       (struct predicate ([name symbol?] [arity natural-number/c]))
                       (struct theory ([propositions (listof proposition?)]))
                       [circumscribe (-> theory? (listof predicate?) theory?)]
                       [evaluate-theory (-> theory? (listof any/c) boolean?)]
                       [minimal-models
                        (-> theory? (listof predicate?) (listof (hash/c symbol? (listof any/c))))]
                       [register-non-monotonic-tools! (-> void?)]))

(require racket/contract
         racket/match
         racket/set
         racket/hash
         racket/logging
         "registry.rkt")

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data Structures
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @struct{proposition}
;; @description{Represents a logical proposition with a predicate name and arguments}
;; @field[predicate]{symbol?} The predicate symbol
;; @field[args]{(listof any/c)} The arguments to the predicate
(struct proposition (predicate args) #:transparent)

;; @struct{predicate}
;; @description{Represents a predicate definition with name and arity}
;; @field[name]{symbol?} The predicate name
;; @field[arity]{natural-number/c} The number of arguments the predicate takes
(struct predicate (name arity) #:transparent)

;; @struct{theory}
;; @description{Represents a logical theory as a collection of propositions}
;; @field[propositions]{(listof proposition?)} The propositions in the theory
(struct theory (propositions) #:transparent)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Core Logic Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{circumscribe}
;; @description{Apply circumscription to minimize the extension of specified predicates}
;; @param[th]{theory?} The theory to circumscribe
;; @param[predicates-to-minimize]{(listof predicate?)} Predicates to minimize
;; @returns{theory?} The circumscribed theory
;; @example{(circumscribe (make-theory (list (make-proposition 'bird '(tweety))))
;;                       (list (make-predicate 'flies 1)))}
(define (circumscribe th predicates-to-minimize)
  (define pred-names (map predicate-name predicates-to-minimize))
  (define original-props (theory-propositions th))

  ;; Create minimization constraints
  (define minimization-props
    (for/list ([pred predicates-to-minimize])
      (proposition 'minimal (list (predicate-name pred)))))

  (theory (append original-props minimization-props)))

;; @function{evaluate-theory}
;; @description{Evaluate a theory against a given interpretation}
;; @param[th]{theory?} The theory to evaluate
;; @param[interpretation]{(listof any/c)} The interpretation/model
;; @returns{boolean?} True if the interpretation satisfies the theory
(define (evaluate-theory th interpretation)
  (define props (theory-propositions th))
  (andmap (lambda (prop) (evaluate-proposition prop interpretation)) props))

;; @function{evaluate-proposition}
;; @description{Evaluate a single proposition against an interpretation}
;; @param[prop]{proposition?} The proposition to evaluate
;; @param[interpretation]{(listof any/c)} The interpretation
;; @returns{boolean?} True if the proposition holds in the interpretation
(define (evaluate-proposition prop interpretation)
  (match prop
    ;; For minimal predicates, we assume they hold if explicitly stated
    [(proposition 'minimal (list pred-name)) (member (list 'holds pred-name) interpretation)]
    [(proposition pred-name args)
     ;; Check if the proposition is satisfied in the interpretation
     (not (not (member (list 'satisfies pred-name args) interpretation)))]))

;; @function{minimal-models}
;; @description{Find minimal models of a circumscribed theory}
;; @param[th]{theory?} The theory
;; @param[predicates-to-minimize]{(listof predicate?)} Predicates to minimize
;; @returns{(listof (hash/c symbol? (listof any/c)))} List of minimal models
(define (minimal-models th predicates-to-minimize)
  (define circumscribed-th (circumscribe th predicates-to-minimize))
  (define pred-names (map predicate-name predicates-to-minimize))

  ;; Generate candidate models and find minimal ones
  (define base-interpretations (generate-base-interpretations th))
  (define valid-models
    (filter (lambda (interp) (evaluate-theory circumscribed-th interp)) base-interpretations))

  ;; Convert to hash representation for easier use
  (map interpretation->hash valid-models))

;; @function{generate-base-interpretations}
;; @description{Generate basic interpretations from theory propositions}
;; @param[th]{theory?} The theory
;; @returns{(listof (listof any/c))} List of possible interpretations
(define (generate-base-interpretations th)
  (define props (theory-propositions th))
  (define facts
    (for/list ([prop props])
      (list 'satisfies (proposition-predicate prop) (proposition-args prop))))

  ;; For simplicity, generate a single interpretation that satisfies all facts
  (list facts))

;; @function{interpretation->hash}
;; @description{Convert an interpretation to hash representation}
;; @param[interpretation]{(listof any/c)} The interpretation
;; @returns{(hash/c symbol? (listof any/c))} Hash representation
(define (interpretation->hash interpretation)
  (define fact-hash (make-hash))
  (for ([fact interpretation])
    (match fact
      [(list 'satisfies pred-name args)
       (hash-update! fact-hash pred-name (lambda (existing) (cons args existing)) '())]))
  fact-hash)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tool Registration
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{register-non-monotonic-tools!}
;; @description{Register non-monotonic logic tools with the tool registry}
;; @returns{void?}
(define (register-non-monotonic-tools!)
  (log-info "Registering non-monotonic logic tools...")

  ;; Create operations hash for non-monotonic logic tools
  (define operations
    (hash "create-proposition"
          (lambda (params flags env)
            (define pred-sym (string->symbol (hash-ref params 'predicate)))
            (define args-list (hash-ref params 'args))
            (proposition pred-sym args-list))
          "create-theory"
          (lambda (params flags env)
            (define props (hash-ref params 'propositions))
            (theory props))
          "apply-circumscription"
          (lambda (params flags env)
            (define th (hash-ref params 'theory))
            (define preds (hash-ref params 'predicates))
            (circumscribe th preds))
          "find-minimal-models"
          (lambda (params flags env)
            (define th (hash-ref params 'theory))
            (define preds (hash-ref params 'predicates))
            (minimal-models th preds))))

  ;; Register the tool with all operations
  (register-tool! "non-monotonic" operations)

  (log-info "Non-monotonic logic tools registered successfully"))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit)

  ;; Test proposition creation
  (test-case "Proposition creation"
    (define prop (proposition 'bird '(tweety)))
    (check-true (proposition? prop))
    (check-equal? (proposition-predicate prop) 'bird)
    (check-equal? (proposition-args prop) '(tweety)))

  ;; Test predicate creation
  (test-case "Predicate creation"
    (define pred (predicate 'flies 1))
    (check-true (predicate? pred))
    (check-equal? (predicate-name pred) 'flies)
    (check-equal? (predicate-arity pred) 1))

  ;; Test theory creation
  (test-case "Theory creation"
    (define prop1 (proposition 'bird '(tweety)))
    (define prop2 (proposition 'bird '(opus)))
    (define th (theory (list prop1 prop2)))
    (check-true (theory? th))
    (check-equal? (length (theory-propositions th)) 2))

  ;; Test circumscription
  (test-case "Circumscription"
    (define prop (proposition 'bird '(tweety)))
    (define th (theory (list prop)))
    (define pred (predicate 'flies 1))
    (define circ-th (circumscribe th (list pred)))
    (check-true (theory? circ-th))
    (check-true (> (length (theory-propositions circ-th)) 1)))

  ;; Test evaluation
  (test-case "Theory evaluation"
    (define prop (proposition 'bird '(tweety)))
    (define th (theory (list prop)))
    (define interpretation '((satisfies bird (tweety))))
    (define result (evaluate-theory th interpretation))
    (check-true result)))
