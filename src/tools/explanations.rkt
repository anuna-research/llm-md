#lang racket

#|
 @title{Explanations Tool}
 @author{LLM-MD Development Team}
 @date{2025-01-31}

 Simple tool for generating and storing explanations of agent decisions,
 planning choices, and belief updates. Integrates with existing agent
 state and context system for practical debugging and transparency.
|#

(provide (contract-out (struct explanation
                               ([id string?] [type symbol?]
                                             [agent-id string?]
                                             [timestamp integer?]
                                             [decision any/c]
                                             [reasoning (listof string?)]
                                             [evidence (listof any/c)]
                                             [alternatives (listof any/c)]
                                             [confidence real?]))
                       [add-explanation!
                        (-> string? symbol? any/c (listof string?) (listof any/c) real? string?)]
                       [add-simple-explanation! (-> string? symbol? any/c string? string?)]
                       [get-explanations (-> string? (listof explanation?))]
                       [get-explanations-by-type (-> string? symbol? (listof explanation?))]
                       [get-latest-explanation (-> string? symbol? (or/c explanation? #f))]
                       [explain-belief-change (-> string? any/c real? real? string? string?)]
                       [explain-planning-decision (-> string? any/c (listof any/c) string? string?)]
                       [explain-tool-choice (-> string? string? (listof string?) string? string?)]
                       [format-explanation (-> explanation? string?)]
                       [format-explanation-summary (-> explanation? string?)]
                       [register-explanations-tools! (-> void?)]))

(require racket/contract
         racket/match
         racket/logging
         racket/string
         "registry.rkt"
         "../interpreter/agents.rkt"
         "../interpreter/types.rkt")

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Core Explanation System
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @struct{explanation}
;; @description{A structured explanation for an agent decision or belief update}
;; @field[id]{string?} Unique identifier for the explanation
;; @field[type]{symbol?} Type of explanation (belief-update, planning, tool-choice, etc.)
;; @field[agent-id]{string?} Agent that made the decision
;; @field[timestamp]{integer?} When the decision was made
;; @field[decision]{any/c} The decision that was made
;; @field[reasoning]{(listof string?)} Step-by-step reasoning
;; @field[evidence]{(listof any/c)} Evidence that supported the decision
;; @field[alternatives]{(listof any/c)} Alternative options considered
;; @field[confidence]{real?} Confidence in the explanation
(struct explanation (id type agent-id timestamp decision reasoning evidence alternatives confidence)
  #:transparent)

;; Constants for context storage
(define EXPLANATIONS-KEY "agent-explanations")

;; @function{get-agent-explanations}
;; @description{Get explanations list from agent context}
;; @param[agent-id]{string?} The agent identifier
;; @returns{(listof explanation?)} List of explanations
(define (get-agent-explanations agent-id)
  (define state (get-agent-state agent-id))
  (hash-ref (agent-state-context state) EXPLANATIONS-KEY '()))

;; @function{add-explanation-to-context!}
;; @description{Add explanation to agent context}
;; @param[agent-id]{string?} The agent identifier
;; @param[explanation]{explanation?} The explanation to add
;; @returns{void?}
(define (add-explanation-to-context! agent-id explanation)
  (define state (get-agent-state agent-id))
  (define current-explanations (get-agent-explanations agent-id))
  (define updated-explanations (cons explanation current-explanations))
  (hash-set! (agent-state-context state) EXPLANATIONS-KEY updated-explanations))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Core Explanation Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{add-explanation!}
;; @description{Add a detailed explanation for an agent decision}
;; @param[agent-id]{string?} The agent identifier
;; @param[type]{symbol?} Type of explanation
;; @param[decision]{any/c} The decision made
;; @param[reasoning]{(listof string?)} Reasoning steps
;; @param[evidence]{(listof any/c)} Supporting evidence
;; @param[confidence]{real?} Confidence level
;; @returns{string?} Explanation ID
(define (add-explanation! agent-id type decision reasoning evidence confidence)
  (define explanation-id (format "~a-~a-~a" agent-id type (current-seconds)))
  (define explanation-obj
    (explanation explanation-id
                 type
                 agent-id
                 (current-seconds)
                 decision
                 reasoning
                 evidence
                 '()
                 confidence))

  (add-explanation-to-context! agent-id explanation-obj)
  (log-debug "Added explanation ~a for agent ~a" explanation-id agent-id)
  explanation-id)

;; @function{add-simple-explanation!}
;; @description{Add a simple text explanation}
;; @param[agent-id]{string?} The agent identifier
;; @param[type]{symbol?} Type of explanation
;; @param[decision]{any/c} The decision made
;; @param[reason]{string?} Simple reason text
;; @returns{string?} Explanation ID
(define (add-simple-explanation! agent-id type decision reason)
  (add-explanation! agent-id type decision (list reason) '() 0.8))

;; @function{get-explanations}
;; @description{Get all explanations for an agent}
;; @param[agent-id]{string?} The agent identifier
;; @returns{(listof explanation?)} All explanations
(define (get-explanations agent-id)
  (get-agent-explanations agent-id))

;; @function{get-explanations-by-type}
;; @description{Get explanations of a specific type}
;; @param[agent-id]{string?} The agent identifier
;; @param[type]{symbol?} The explanation type
;; @returns{(listof explanation?)} Matching explanations
(define (get-explanations-by-type agent-id type)
  (filter (lambda (exp) (eq? (explanation-type exp) type)) (get-agent-explanations agent-id)))

;; @function{get-latest-explanation}
;; @description{Get the most recent explanation of a type}
;; @param[agent-id]{string?} The agent identifier
;; @param[type]{symbol?} The explanation type
;; @returns{(or/c explanation? #f)} Latest explanation or #f
(define (get-latest-explanation agent-id type)
  (define explanations (get-explanations-by-type agent-id type))
  (if (null? explanations)
      #f
      (first explanations))) ; Explanations are stored newest first

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Domain-Specific Explanation Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{explain-belief-change}
;; @description{Generate explanation for belief confidence change}
;; @param[agent-id]{string?} The agent identifier
;; @param[proposition]{any/c} The proposition that changed
;; @param[old-confidence]{real?} Previous confidence level
;; @param[new-confidence]{real?} New confidence level
;; @param[reason]{string?} Reason for the change
;; @returns{string?} Explanation ID
(define (explain-belief-change agent-id proposition old-confidence new-confidence reason)
  (define decision (format "Updated belief confidence: ~a -> ~a" old-confidence new-confidence))
  (define reasoning
    (list (format "Previous confidence in ~a was ~a" proposition old-confidence)
          (format "New evidence suggests confidence should be ~a" new-confidence)
          (format "Reason for change: ~a" reason)
          (if (> new-confidence old-confidence)
              "Confidence increased due to supporting evidence"
              "Confidence decreased due to contradictory evidence")))

  (define evidence (list proposition old-confidence new-confidence reason))
  (define confidence (if (> (abs (- new-confidence old-confidence)) 0.3) 0.9 0.7))

  (add-explanation! agent-id 'belief-change decision reasoning evidence confidence))

;; @function{explain-planning-decision}
;; @description{Generate explanation for planning decision}
;; @param[agent-id]{string?} The agent identifier
;; @param[chosen-plan]{any/c} The plan that was chosen
;; @param[alternatives]{(listof any/c)} Alternative plans considered
;; @param[criteria]{string?} Decision criteria used
;; @returns{string?} Explanation ID
(define (explain-planning-decision agent-id chosen-plan alternatives criteria)
  (define decision (format "Selected plan: ~a" chosen-plan))
  (define reasoning
    (list (format "Considered ~a alternative plans" (length alternatives))
          (format "Applied decision criteria: ~a" criteria)
          (format "Chosen plan best satisfied the criteria")
          "Decision based on cost-benefit analysis and feasibility"))

  (define evidence (list chosen-plan alternatives criteria))
  (define confidence 0.8)

  (add-explanation! agent-id 'planning-decision decision reasoning evidence confidence))

;; @function{explain-tool-choice}
;; @description{Generate explanation for tool selection}
;; @param[agent-id]{string?} The agent identifier
;; @param[chosen-tool]{string?} The tool that was chosen
;; @param[available-tools]{(listof string?)} Tools that were available
;; @param[task-description]{string?} Description of the task
;; @returns{string?} Explanation ID
(define (explain-tool-choice agent-id chosen-tool available-tools task-description)
  (define decision (format "Selected tool: ~a" chosen-tool))
  (define reasoning
    (list (format "Task: ~a" task-description)
          (format "Available tools: ~a" (string-join available-tools ", "))
          (format "~a was chosen because it best matches the task requirements" chosen-tool)
          "Tool selection based on capability matching and efficiency"))

  (define evidence (list chosen-tool available-tools task-description))
  (define confidence 0.9)

  (add-explanation! agent-id 'tool-choice decision reasoning evidence confidence))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Explanation Templates and Formatting
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{format-explanation}
;; @description{Format an explanation for display}
;; @param[exp]{explanation?} The explanation to format
;; @returns{string?} Formatted explanation
(define (format-explanation exp)
  (define header (format "=== ~a Explanation (~a) ===" (explanation-type exp) (explanation-id exp)))
  (define agent-info
    (format "Agent: ~a | Time: ~a | Confidence: ~a"
            (explanation-agent-id exp)
            (explanation-timestamp exp)
            (explanation-confidence exp)))
  (define decision-info (format "Decision: ~a" (explanation-decision exp)))
  (define reasoning-section
    (string-join (cons "Reasoning:"
                       (for/list ([reason (explanation-reasoning exp)]
                                  [i (in-naturals 1)])
                         (format "  ~a. ~a" i reason)))
                 "\n"))

  (string-join (list header agent-info decision-info reasoning-section) "\n"))

;; @function{format-explanation-summary}
;; @description{Format a brief summary of an explanation}
;; @param[exp]{explanation?} The explanation to summarize
;; @returns{string?} Brief summary
(define (format-explanation-summary exp)
  (format "[~a] ~a: ~a (confidence: ~a)"
          (explanation-type exp)
          (explanation-agent-id exp)
          (explanation-decision exp)
          (explanation-confidence exp)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tool Registration
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{register-explanations-tools!}
;; @description{Register explanation tools with the registry}
;; @returns{void?}
(define (register-explanations-tools!)
  (log-info "Registering explanations tools...")

  (define operations
    (hash "add-explanation"
          (lambda (params flags env)
            (define agent-id (hash-ref params 'agent-id))
            (define type (string->symbol (hash-ref params 'type)))
            (define decision (hash-ref params 'decision))
            (define reasoning (hash-ref params 'reasoning '()))
            (define evidence (hash-ref params 'evidence '()))
            (define confidence (hash-ref params 'confidence 0.8))

            (add-explanation! agent-id type decision reasoning evidence confidence))
          "add-simple-explanation"
          (lambda (params flags env)
            (define agent-id (hash-ref params 'agent-id))
            (define type (string->symbol (hash-ref params 'type)))
            (define decision (hash-ref params 'decision))
            (define reason (hash-ref params 'reason))

            (add-simple-explanation! agent-id type decision reason))
          "get-explanations"
          (lambda (params flags env)
            (define agent-id (hash-ref params 'agent-id))
            (define type-filter (hash-ref params 'type #f))

            (define explanations
              (if type-filter
                  (get-explanations-by-type agent-id (string->symbol type-filter))
                  (get-explanations agent-id)))

            (map (lambda (exp)
                   (hash 'id
                         (explanation-id exp)
                         'type
                         (explanation-type exp)
                         'decision
                         (explanation-decision exp)
                         'reasoning
                         (explanation-reasoning exp)
                         'confidence
                         (explanation-confidence exp)))
                 explanations))
          "format-explanation"
          (lambda (params flags env)
            (define agent-id (hash-ref params 'agent-id))
            (define explanation-id (hash-ref params 'explanation-id #f))
            (define type-filter (hash-ref params 'type #f))

            (define explanation
              (if explanation-id
                  (findf (lambda (exp) (string=? (explanation-id exp) explanation-id))
                         (get-explanations agent-id))
                  (if type-filter
                      (get-latest-explanation agent-id (string->symbol type-filter))
                      (first (get-explanations agent-id)))))

            (if explanation
                (format-explanation explanation)
                "No explanation found"))
          "explain-belief-change"
          (lambda (params flags env)
            (define agent-id (hash-ref params 'agent-id))
            (define proposition (hash-ref params 'proposition))
            (define old-confidence (hash-ref params 'old-confidence))
            (define new-confidence (hash-ref params 'new-confidence))
            (define reason (hash-ref params 'reason "Evidence update"))

            (explain-belief-change agent-id proposition old-confidence new-confidence reason))
          "explain-planning-decision"
          (lambda (params flags env)
            (define agent-id (hash-ref params 'agent-id))
            (define chosen-plan (hash-ref params 'chosen-plan))
            (define alternatives (hash-ref params 'alternatives '()))
            (define criteria (hash-ref params 'criteria "Best option analysis"))

            (explain-planning-decision agent-id chosen-plan alternatives criteria))
          "explain-tool-choice"
          (lambda (params flags env)
            (define agent-id (hash-ref params 'agent-id))
            (define chosen-tool (hash-ref params 'chosen-tool))
            (define available-tools (hash-ref params 'available-tools '()))
            (define task (hash-ref params 'task "Task execution"))

            (explain-tool-choice agent-id chosen-tool available-tools task))))

  (register-tool! "explanations" operations)
  (log-info "Explanations tools registered successfully"))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit)

  (test-case "Basic explanation creation"
    (define agent-id "test-agent")
    (define exp-id
      (add-simple-explanation! agent-id 'test-decision "chose option A" "it was the best choice"))

    (check-true (string? exp-id))
    (define explanations (get-explanations agent-id))
    (check-equal? (length explanations) 1)
    (check-equal? (explanation-type (first explanations)) 'test-decision))

  (test-case "Explanation retrieval by type"
    (define agent-id "test-agent-2")
    (add-simple-explanation! agent-id 'belief-change "updated belief" "new evidence")
    (add-simple-explanation! agent-id 'planning "chose plan B" "most efficient")

    (define belief-explanations (get-explanations-by-type agent-id 'belief-change))
    (define planning-explanations (get-explanations-by-type agent-id 'planning))

    (check-equal? (length belief-explanations) 1)
    (check-equal? (length planning-explanations) 1))

  (test-case "Belief change explanation"
    (define agent-id "test-agent-3")
    (define exp-id (explain-belief-change agent-id "test-belief" 0.6 0.9 "additional evidence"))

    (define explanation (get-latest-explanation agent-id 'belief-change))
    (check-true (explanation? explanation))
    (check-true (> (explanation-confidence explanation) 0.5)))

  (test-case "Planning decision explanation"
    (define agent-id "test-agent-4")
    (define exp-id
      (explain-planning-decision agent-id "plan-A" '("plan-B" "plan-C") "cost-effectiveness"))

    (define explanation (get-latest-explanation agent-id 'planning-decision))
    (check-true (explanation? explanation))
    (check-true (ormap (lambda (reason) (string-contains? reason "cost-effectiveness"))
                       (explanation-reasoning explanation))))

  (test-case "Explanation formatting"
    (define agent-id "test-agent-5")
    (add-simple-explanation! agent-id 'test "decision" "reason")

    (define explanation (first (get-explanations agent-id)))
    (define formatted (format-explanation explanation))
    (define summary (format-explanation-summary explanation))

    (check-true (string-contains? formatted "Explanation"))
    (check-true (string-contains? summary "test-agent-5"))))
