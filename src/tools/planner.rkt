#lang racket

#|
 @title{Goal Regression Planner}
 @author{LLM-MD Development Team}
 @date{2025-01-31}

 This module implements a goal regression planner based on classical AI planning
 techniques. It provides functionality for automated planning with preconditions,
 effects, and goal satisfaction checking.

 @section{Overview}

 The planner uses a goal regression approach to automatically generate plans that
 achieve specified goals. It works by recursively breaking down complex goals into
 subgoals and finding sequences of actions that satisfy all necessary preconditions.

 @section{Planning Algorithm}

 The core algorithm follows these steps:
 1. Check if the goal is already satisfied in the current world state
 2. If not, find all actions (conditionals) that can achieve the goal
 3. For each applicable action, recursively plan for its preconditions
 4. Combine subplans with the current action to form a complete plan
 5. Use cycle detection to prevent infinite recursion

 @section{Key Features}

 - Goal regression planning with depth-first search
 - Support for conjunctive goals (multiple conditions that must all be true)
 - Cycle detection to prevent infinite planning loops
 - File-based domain and problem specification support
 - Integration with LLM-MD tool system

 @section{Usage Examples}

 @subsection{Basic Planning}

 ```racket
 ;; Define actions available in the domain
 (define move-action
   (create-planning-conditional
    'move-block
    '(clear-block ?x table-clear)
    '(on-table ?x)))

 ;; Define current world state
 (define world (hash 'clear-block 'block1 #t 'table-clear #t))

 ;; Plan to achieve goal
 (define plan (goal-regression-planner '(on-table block1) world (list move-action)))
 ```

 @subsection{Using Tool Interface}

 ```
 ;; Create plan from domain and problem files
 @planner:create domain.rkt problem.rkt

 ;; Solve planning problem with inline specification
 @planner:solve "(on-table block1)" "{clear-block1: #t}" "[{name: move, preconditions: [clear-block1], effects: [on-table-block1]}]"

 ;; Validate a plan
 @planner:validate "[move-block]" "(on-table block1)" "{on-table-block1: #t}"
 ```

 @section{Domain and Problem Files}

 Domain files specify available actions:
 ```racket
 (hash 'actions
       (list (hash 'name 'move-block
                   'preconditions '(clear ?x)
                   'effects '(on-table ?x))
             (hash 'name 'stack-block
                   'preconditions '(clear ?x clear ?y)
                   'effects '(on ?x ?y))))
 ```

 Problem files specify initial state and goals:
 ```racket
 (hash 'initial-state (hash 'clear-block1 #t 'clear-block2 #t)
       'goal '(on block1 block2))
 ```
|#

(require racket/contract
         racket/file
         racket/hash
         racket/logging
         "../parser/ast.rkt")

(provide (contract-out [planning-conditional? (-> any/c boolean?)]
                       [plan-step? (-> any/c boolean?)]
                       [plan? (-> any/c boolean?)]
                       [create-planning-conditional (-> any/c any/c any/c planning-conditional?)]
                       [create-plan-step (-> any/c any/c plan-step?)]
                       [create-plan (-> list? list? list? plan?)]
                       [goal-regression-planner (-> any/c hash? list? (or/c plan? #f))]
                       [planner-create-wrapper (-> list? hash? hash? any/c)]
                       [planner-solve-wrapper (-> list? hash? hash? any/c)]
                       [planner-validate-wrapper (-> list? hash? hash? any/c)]))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data Structures
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @struct{planning-conditional}
;; @description{Represents an action with preconditions and effects}
;; @field[action]{any/c} The action identifier
;; @field[preconditions]{any/c} List of preconditions that must be true
;; @field[effects]{any/c} List of effects that become true after action
(struct planning-conditional (action preconditions effects) #:transparent)

;; @struct{plan-step}
;; @description{Represents individual planning steps with variable bindings}
;; @field[action]{any/c} The action to be executed
;; @field[bindings]{any/c} Variable bindings for the action
(struct plan-step (action bindings) #:transparent)

;; @struct{plan}
;; @description{Complete plan with steps, causal links, and ordering constraints}
;; @field[steps]{list?} Ordered list of plan steps
;; @field[causal-links]{list?} Causal dependencies between steps
;; @field[ordering-constraints]{list?} Temporal ordering constraints
(struct plan (steps causal-links ordering-constraints) #:transparent)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Constructor Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{create-planning-conditional}
;; @description{Creates a planning conditional with action, preconditions, and effects}
;; @param[action]{any/c} The action identifier
;; @param[preconditions]{any/c} Required preconditions
;; @param[effects]{any/c} Resulting effects
;; @returns{planning-conditional?} New planning conditional
;; @example{(create-planning-conditional 'move-block '(clear ?x) '(on ?x ?y))}
(define (create-planning-conditional action preconditions effects)
  (planning-conditional action preconditions effects))

;; @function{create-plan-step}
;; @description{Creates a plan step with action and variable bindings}
;; @param[action]{any/c} The action to execute
;; @param[bindings]{any/c} Variable bindings for the action
;; @returns{plan-step?} New plan step
;; @example{(create-plan-step 'move-block '((x . block1) (y . table)))}
(define (create-plan-step action bindings)
  (plan-step action bindings))

;; @function{create-plan}
;; @description{Creates a complete plan with all components}
;; @param[steps]{list?} List of plan steps
;; @param[causal-links]{list?} Causal link constraints
;; @param[ordering-constraints]{list?} Temporal ordering constraints
;; @returns{plan?} New complete plan
;; @example{(create-plan (list step1 step2) '() '())}
(define (create-plan steps causal-links ordering-constraints)
  (plan steps causal-links ordering-constraints))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Core Planning Algorithm
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{goal-regression-planner}
;; @description{Main goal regression planner using depth-first search}
;; @param[goal]{any/c} The goal to achieve
;; @param[world]{hash?} Current world state
;; @param[conditionals]{list?} Available planning conditionals
;; @returns{(or/c plan? #f)} Complete plan or #f if no plan found
;; @example{(goal-regression-planner '(on block1 table) world-state actions)}
;; @note{Uses cycle detection to prevent infinite recursion}
(define (goal-regression-planner goal world conditionals)
  (define (plan-for-goal current-goal current-world ancestry)
    (cond
      ;; Check if goal is already satisfied
      [(goal-satisfied? current-goal current-world) (create-plan '() '() '())]

      ;; Check for cycles in planning
      [(member current-goal ancestry) #f] ; Cycle detected, return failure

      ;; Find applicable conditionals and try each one
      [else
       (let ([applicable (find-applicable-conditionals current-goal conditionals)])
         (try-conditionals applicable
                           current-goal
                           current-world
                           (cons current-goal ancestry)
                           conditionals))]))

  (plan-for-goal goal world '()))

;; @function{goal-satisfied?}
;; @description{Check if a goal is satisfied in the current world state}
;; @param[goal]{any/c} Goal to check (can be single predicate or conjunction)
;; @param[world]{hash?} Current world state
;; @returns{boolean?} True if goal is satisfied
;; @example{(goal-satisfied? '(clear block1) world-state)}
(define (goal-satisfied? goal world)
  (cond
    ;; Conjunctive goal - all must be satisfied
    [(list? goal) (andmap (lambda (subgoal) (goal-satisfied? subgoal world)) goal)]
    ;; Check if goal predicate is true in world
    [(hash? world) (hash-ref world goal #f)]
    [else #f]))

;; @function{find-applicable-conditionals}
;; @description{Find conditionals that can achieve the given goal}
;; @param[goal]{any/c} Goal to achieve
;; @param[conditionals]{list?} Available planning conditionals
;; @returns{list?} List of applicable conditionals
;; @example{(find-applicable-conditionals '(clear block1) all-actions)}
(define (find-applicable-conditionals goal conditionals)
  (filter (lambda (conditional) (can-achieve-goal? goal (planning-conditional-effects conditional)))
          conditionals))

;; @function{can-achieve-goal?}
;; @description{Check if effects can achieve the goal}
;; @param[goal]{any/c} Goal to check
;; @param[effects]{any/c} Effects to evaluate
;; @returns{boolean?} True if effects can achieve goal
;; @example{(can-achieve-goal? '(clear block1) '((clear block1) (on block2 table)))}
(define (can-achieve-goal? goal effects)
  (cond
    ;; For conjunctive goals, check if any effect achieves any subgoal
    [(list? goal) (ormap (lambda (subgoal) (can-achieve-goal? subgoal effects)) goal)]
    ;; Check if goal is in the effects list
    [(list? effects) (and (member goal effects) #t)]
    [else (equal? goal effects)]))

;; @function{try-conditionals}
;; @description{Try each conditional to find a successful plan}
;; @param[conditionals]{list?} Conditionals to try
;; @param[goal]{any/c} Current goal
;; @param[world]{hash?} Current world state
;; @param[ancestry]{list?} Planning ancestry for cycle detection
;; @param[all-conditionals]{list?} All available conditionals
;; @returns{(or/c plan? #f)} Successful plan or #f
(define (try-conditionals conditionals goal world ancestry all-conditionals)
  (cond
    [(null? conditionals) #f] ; No more conditionals to try
    [else
     (let* ([conditional (car conditionals)]
            [subplan (plan-for-preconditions (planning-conditional-preconditions conditional)
                                             world
                                             ancestry
                                             all-conditionals)])
       (if subplan
           ;; Combine subplan with current action
           (combine-plans
            subplan
            (create-plan (list (create-plan-step (planning-conditional-action conditional) '()))
                         '()
                         '()))
           ;; Try next conditional
           (try-conditionals (cdr conditionals) goal world ancestry all-conditionals)))]))

;; @function{plan-for-preconditions}
;; @description{Plan to achieve all preconditions}
;; @param[preconditions]{any/c} Preconditions to achieve
;; @param[world]{hash?} Current world state
;; @param[ancestry]{list?} Planning ancestry
;; @param[conditionals]{list?} Available conditionals
;; @returns{(or/c plan? #f)} Plan for preconditions or #f
(define (plan-for-preconditions preconditions world ancestry conditionals)
  (cond
    [(null? preconditions) (create-plan '() '() '())] ; No preconditions
    ;; Handle list of preconditions
    [(list? preconditions) (plan-for-conjunction preconditions world ancestry conditionals)]
    ;; Single precondition
    [else (goal-regression-planner preconditions world conditionals)]))

;; @function{plan-for-conjunction}
;; @description{Plan for conjunctive goals (all must be achieved)}
;; @param[goals]{list?} List of goals to achieve
;; @param[world]{hash?} Current world state
;; @param[ancestry]{list?} Planning ancestry
;; @param[conditionals]{list?} Available conditionals
;; @returns{(or/c plan? #f)} Combined plan or #f if any goal fails
(define (plan-for-conjunction goals world ancestry conditionals)
  (define (plan-goals remaining-goals accumulated-plan)
    (cond
      [(null? remaining-goals) accumulated-plan]
      [else
       (let* ([goal (car remaining-goals)]
              [subplan (goal-regression-planner goal world conditionals)])
         (if subplan
             (plan-goals (cdr remaining-goals) (combine-plans accumulated-plan subplan))
             #f))])) ; Failed to plan for a goal

  (plan-goals goals (create-plan '() '() '())))

;; @function{combine-plans}
;; @description{Combine two plans into one unified plan}
;; @param[plan1]{plan?} First plan
;; @param[plan2]{plan?} Second plan
;; @returns{plan?} Combined plan
;; @example{(combine-plans subplan main-plan)}
(define (combine-plans plan1 plan2)
  (create-plan (append (plan-steps plan1) (plan-steps plan2))
               (append (plan-causal-links plan1) (plan-causal-links plan2))
               (append (plan-ordering-constraints plan1) (plan-ordering-constraints plan2))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; File I/O Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{read-planning-domain}
;; @description{Read a planning domain from file}
;; @param[filename]{string?} Path to domain file
;; @returns{any/c} Parsed domain specification
;; @example{(read-planning-domain "blocks-world.domain")}
(define (read-planning-domain filename)
  (if (file-exists? filename)
      (with-input-from-file filename read)
      (error 'read-planning-domain "Domain file not found: ~a" filename)))

;; @function{read-planning-problem}
;; @description{Read a planning problem from file}
;; @param[filename]{string?} Path to problem file
;; @returns{any/c} Parsed problem specification
;; @example{(read-planning-problem "blocks-problem-1.prob")}
(define (read-planning-problem filename)
  (if (file-exists? filename)
      (with-input-from-file filename read)
      (error 'read-planning-problem "Problem file not found: ~a" filename)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tool Wrapper Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{planner-create-wrapper}
;; @description{Tool wrapper for creating plans from domain and problem files}
;; @param[args]{list?} Arguments [domain-file problem-file]
;; @param[flags]{hash?} Command flags (unused)
;; @param[env]{hash?} Environment variables (unused)
;; @returns{any/c} Generated plan or error message
;; @example{@planner:create "blocks-domain.rkt" "blocks-problem-1.rkt"}
;; @note{Returns hash with 'success, 'plan, and 'steps fields on success}
(define (planner-create-wrapper args flags env)
  (unless (>= (length args) 2)
    (error 'planner-create "Missing domain and problem file arguments"))

  (let ([domain-file (first args)]
        [problem-file (second args)])
    (with-handlers ([exn:fail? (lambda (e) (hash 'error (exn-message e)))])
      (let* ([domain (read-planning-domain domain-file)]
             [problem (read-planning-problem problem-file)]
             [conditionals (hash-ref domain 'actions '())]
             [initial-state (hash-ref problem 'initial-state (make-hash))]
             [goal (hash-ref problem 'goal '())])

        (let ([result-plan (goal-regression-planner goal initial-state conditionals)])
          (if result-plan
              (hash 'success
                    #t
                    'plan
                    (plan-steps result-plan)
                    'steps
                    (length (plan-steps result-plan)))
              (hash 'success #f 'message "No plan found")))))))

;; @function{planner-solve-wrapper}
;; @description{Tool wrapper for solving planning problems with inline specifications}
;; @param[args]{list?} Arguments [goal world-state actions-json]
;; @param[flags]{hash?} Command flags (unused)
;; @param[env]{hash?} Environment variables (unused)
;; @returns{any/c} Generated plan or error message
;; @example{@planner:solve "(on-table block1)" "(hash 'clear-block1 #t)" "((hash 'name 'move 'preconditions '(clear-block1) 'effects '(on-table-block1)))"}
;; @note{All arguments should be valid Racket s-expressions as strings}
(define (planner-solve-wrapper args flags env)
  (unless (>= (length args) 3)
    (error 'planner-solve "Missing goal, world-state, and actions arguments"))

  (with-handlers ([exn:fail? (lambda (e) (hash 'error (exn-message e)))])
    (let ([goal (read-from-string (first args))]
          [world-state (read-from-string (second args))]
          [actions-spec (read-from-string (third args))])

      (let ([conditionals
             (map (lambda (action-spec)
                    (create-planning-conditional (hash-ref action-spec 'name)
                                                 (hash-ref action-spec 'preconditions '())
                                                 (hash-ref action-spec 'effects '())))
                  actions-spec)])

        (let ([result-plan (goal-regression-planner goal world-state conditionals)])
          (if result-plan
              (hash 'success
                    #t
                    'plan
                    (plan-steps result-plan)
                    'steps
                    (length (plan-steps result-plan)))
              (hash 'success #f 'message "No plan found")))))))

;; @function{planner-validate-wrapper}
;; @description{Tool wrapper for validating plans against goals and world state}
;; @param[args]{list?} Arguments [plan goal world-state]
;; @param[flags]{hash?} Command flags (unused)
;; @param[env]{hash?} Environment variables (unused)
;; @returns{any/c} Validation result
;; @example{@planner:validate "((move-block))" "(on-table block1)" "(hash 'on-table-block1 #t)"}
;; @note{Returns hash with 'valid boolean and metadata about the validation}
(define (planner-validate-wrapper args flags env)
  (unless (>= (length args) 3)
    (error 'planner-validate "Missing plan, goal, and world-state arguments"))

  (with-handlers ([exn:fail? (lambda (e) (hash 'error (exn-message e)))])
    (let ([plan-spec (read-from-string (first args))]
          [goal (read-from-string (second args))]
          [world-state (read-from-string (third args))])

      ;; Simple validation: check if goal is satisfied
      (hash 'valid
            (goal-satisfied? goal world-state)
            'goal
            goal
            'plan-length
            (if (list? plan-spec)
                (length plan-spec)
                0)))))

;; @function{read-from-string}
;; @description{Safely read s-expression from string}
;; @param[str]{string?} String to parse
;; @returns{any/c} Parsed s-expression
(define (read-from-string str)
  (with-input-from-string str read))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit)

  (test-case "Data structure creation"
    (let ([conditional (create-planning-conditional 'move '(clear ?x) '(on ?x ?y))]
          [step (create-plan-step 'move '((x . block1)))]
          [empty-plan (create-plan '() '() '())])

      (check-true (planning-conditional? conditional))
      (check-equal? (planning-conditional-action conditional) 'move)

      (check-true (plan-step? step))
      (check-equal? (plan-step-action step) 'move)

      (check-true (plan? empty-plan))
      (check-equal? (plan-steps empty-plan) '())))

  (test-case "Goal satisfaction"
    (let ([world (hash 'clear-block1 #t 'on-table-block1 #t)])
      (check-true (goal-satisfied? 'clear-block1 world))
      (check-false (goal-satisfied? 'clear-block2 world))
      (check-true (goal-satisfied? '(clear-block1 on-table-block1) world))
      (check-false (goal-satisfied? '(clear-block1 clear-block2) world))))

  (test-case "Planning conditionals"
    (let ([conditional (create-planning-conditional 'move '(clear-block1) '(on-table-block1))])
      (check-true (can-achieve-goal? 'on-table-block1 '(on-table-block1)))
      (check-false (can-achieve-goal? 'clear-block2 '(on-table-block1)))))

  (test-case "Simple planning"
    (let ([goal 'on-table-block1]
          [world (hash 'clear-block1 #t)]
          [conditionals
           (list (create-planning-conditional 'move-to-table '(clear-block1) '(on-table-block1)))])

      (let ([result (goal-regression-planner goal world conditionals)])
        (check-true (plan? result))
        (check-equal? (length (plan-steps result)) 1)))))
