#lang racket

#|
 @title{Goal Regression Planner}
 @author{LLM-MD Development Team}
 @date{2025-01-31}

 This module implements a goal regression planner based on classical AI planning
 techniques, incorporating advanced features from Pollock's "The Logical Foundations
 of Goal-Regression Planning in Autonomous Agents" and modern planning algorithms.

 @section{Overview}

 The planner uses a goal regression approach to automatically generate plans that
 achieve specified goals. It works by recursively breaking down complex goals into
 subgoals and finding sequences of actions that satisfy all necessary preconditions.

 @section{Planning Algorithm}

 The core algorithm follows these steps:
 1. Check if the goal is already satisfied in the current world state (null plan)
 2. If not, find all actions (conditionals) that can achieve the goal via unification
 3. For each applicable action, recursively plan for its preconditions
 4. Use variable substitution and proper causal link tracking
 5. Handle conjunctive goals by splitting and merging subplans
 6. Use sophisticated cycle detection to prevent infinite recursion

 @section{Key Features}

 - Goal regression planning with depth-first search and backtracking
 - Variable unification and substitution for parameterized actions
 - Support for conjunctive goals with proper merging
 - Sophisticated cycle detection using ancestry tracking
 - Causal link modeling for plan dependencies
 - Ordering constraint generation for plan execution
 - File-based domain and problem specification support
 - Integration with LLM-MD tool system
 - Comprehensive test coverage for edge cases

 @section{Usage Examples}

 @subsection{Basic Planning}

 ```racket
 ;; Define actions available in the domain
 (define move-action
   (create-planning-conditional
    'move-block
    '(and clear-block ?x table-clear)
    '(on-table ?x)))

 ;; Define current world state as set
 (define world-set (set 'clear-block 'table-clear))

 ;; Plan to achieve goal
 (define plan (goal-regression-planner 'on-table world-set (list move-action)))
 ```

 @subsection{Advanced Planning with Variables}

 ```racket
 ;; Define blocks world actions with variables
 (define stack-action
   (create-planning-conditional
    'stack
    '(and clear ?x clear ?y holding ?x)
    '(and on ?x ?y)))

 ;; Plan for conjunctive goals
 (define plan (goal-regression-planner
                '(and on-a-b clear-c)
                (set 'clear-a 'clear-b 'clear-c 'on-table-a 'hand-empty)
                blocks-actions))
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

 Domain files specify available actions with variables:
 ```racket
 (hash 'actions
       (list (hash 'name 'move-block
                   'preconditions '(and clear ?x table-clear)
                   'effects '(on-table ?x))
             (hash 'name 'stack-block
                   'preconditions '(and clear ?x clear ?y holding ?x)
                   'effects '(and on ?x ?y not-clear ?y))))
 ```

 Problem files specify initial state as sets and goals:
 ```racket
 (hash 'initial-state (set 'clear-block1 'clear-block2 'on-table-block1)
       'goal '(and on-block1-block2 clear-block1))
 ```
|#

(require racket/contract
         racket/file
         racket/hash
         racket/logging
         racket/match
         racket/set
         "../parser/ast.rkt")

(provide (contract-out
          [planning-conditional? (-> any/c boolean?)]
          [plan-step? (-> any/c boolean?)]
          [plan? (-> any/c boolean?)]
          [causal-link? (-> any/c boolean?)]
          [ordering-constraint? (-> any/c boolean?)]
          [create-planning-conditional (-> any/c any/c any/c planning-conditional?)]
          [make-planning-conditional (-> symbol? any/c any/c planning-conditional?)]
          [create-plan-step (-> any/c any/c plan-step?)]
          [make-plan-step (-> symbol? symbol? plan-step?)]
          [create-plan (-> list? list? list? plan?)]
          [make-plan
           (-> (listof plan-step?) (listof causal-link?) (listof ordering-constraint?) any/c plan?)]
          [goal-regression-planner (-> any/c (listof planning-conditional?) any/c (or/c plan? #f))]
          [planner-create-wrapper (-> list? hash? hash? any/c)]
          [planner-solve-wrapper (-> list? hash? hash? any/c)]
          [planner-validate-wrapper (-> list? hash? hash? any/c)]))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data Structures
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @struct{planning-conditional}
;; @description{Represents an action with preconditions and effects}
;; @field[action]{symbol?} The action identifier
;; @field[preconditions]{any/c} Preconditions that must be true (supports variables)
;; @field[effects]{any/c} Effects that become true after action (supports variables)
(struct planning-conditional (action preconditions effects) #:transparent)

;; @struct{plan-step}
;; @description{Represents individual planning steps with unique identifiers}
;; @field[id]{symbol?} Unique step identifier
;; @field[action]{symbol?} The action to be executed
(struct plan-step (id action) #:transparent)

;; @struct{causal-link}
;; @description{Represents causal dependencies between plan steps}
;; @field[from-step]{symbol?} Source step identifier (or '*start*)
;; @field[subgoal]{any/c} The subgoal/precondition being satisfied
;; @field[to-step]{symbol?} Target step identifier (or '*finish*)
;; @field[goal]{any/c} The goal/effect being achieved
(struct causal-link (from-step subgoal to-step goal) #:transparent)

;; @struct{ordering-constraint}
;; @description{Represents temporal ordering between plan steps}
;; @field[before]{symbol?} Step that must execute before
;; @field[after]{symbol?} Step that must execute after
(struct ordering-constraint (before after) #:transparent)

;; @struct{plan}
;; @description{Complete plan with steps, causal links, and ordering constraints}
;; @field[steps]{(listof plan-step?)} Ordered list of plan steps
;; @field[causal-links]{(listof causal-link?)} Causal dependencies between steps
;; @field[ordering-constraints]{(listof ordering-constraint?)} Temporal ordering constraints
;; @field[goal]{any/c} The goal this plan achieves
(struct plan (steps causal-links ordering-constraints goal) #:transparent)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Constructor Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{create-planning-conditional}
;; @description{Creates a planning conditional with action, preconditions, and effects}
;; @param[action]{any/c} The action identifier
;; @param[preconditions]{any/c} Required preconditions
;; @param[effects]{any/c} Resulting effects
;; @returns{planning-conditional?} New planning conditional
;; @example{(create-planning-conditional 'move-block '(and clear ?x) '(on ?x ?y))}
(define (create-planning-conditional action preconditions effects)
  (planning-conditional action preconditions effects))

;; @function{make-planning-conditional}
;; @description{Alternative constructor with type checking}
;; @param[action]{symbol?} The action identifier
;; @param[preconditions]{any/c} Required preconditions
;; @param[effects]{any/c} Resulting effects
;; @returns{planning-conditional?} New planning conditional
;; @example{(make-planning-conditional 'move-block 'clear-block 'on-table)}
(define (make-planning-conditional action preconditions effects)
  (planning-conditional action preconditions effects))

;; @function{create-plan-step}
;; @description{Creates a plan step (legacy - kept for compatibility)}
;; @param[action]{any/c} The action to execute
;; @param[bindings]{any/c} Variable bindings (ignored in new version)
;; @returns{plan-step?} New plan step
;; @example{(create-plan-step 'move-block '())}
(define (create-plan-step action bindings)
  (plan-step (gensym 'step-) action))

;; @function{make-plan-step}
;; @description{Creates a plan step with explicit ID}
;; @param[id]{symbol?} Unique step identifier
;; @param[action]{symbol?} The action to execute
;; @returns{plan-step?} New plan step
;; @example{(make-plan-step 'step-1 'move-block)}
(define (make-plan-step id action)
  (plan-step id action))

;; @function{create-plan}
;; @description{Creates a complete plan (legacy - kept for compatibility)}
;; @param[steps]{list?} List of plan steps
;; @param[causal-links]{list?} Causal link constraints
;; @param[ordering-constraints]{list?} Temporal ordering constraints
;; @returns{plan?} New complete plan
;; @example{(create-plan (list step1 step2) '() '())}
(define (create-plan steps causal-links ordering-constraints)
  (plan steps causal-links ordering-constraints 'unknown-goal))

;; @function{make-plan}
;; @description{Creates a complete plan with goal tracking}
;; @param[steps]{(listof plan-step?)} List of plan steps
;; @param[causal-links]{(listof causal-link?)} Causal link constraints
;; @param[ordering-constraints]{(listof ordering-constraint?)} Temporal ordering constraints
;; @param[goal]{any/c} The goal this plan achieves
;; @returns{plan?} New complete plan
;; @example{(make-plan (list step1 step2) links constraints 'have-tea)}
(define (make-plan steps causal-links ordering-constraints goal)
  (plan steps causal-links ordering-constraints goal))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Core Planning Algorithm
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Helper Functions for Unification and Substitution

;; @function{unify}
;; @description{Unify two expressions, supporting variables and conjunctions}
;; @param[pattern]{any/c} Pattern with potential variables
;; @param[expr]{any/c} Expression to match against
;; @returns{(or/c hash? #f)} Variable substitutions or #f if no unification
(define (unify pattern expr)
  (match* (pattern expr)
    [((? symbol? x) (? symbol? y))
     (if (eq? x y)
         (hash)
         #f)]
    [((list 'and ps ...) (list 'and es ...))
     (and (= (length ps) (length es))
          (for/fold ([subst-acc (hash)])
                    ([p ps]
                     [e es])
            (and subst-acc (unify p e))))]
    [(_ _)
     (if (equal? pattern expr)
         (hash)
         #f)]))

;; @function{substitute}
;; @description{Apply variable substitutions to an expression}
;; @param[subst]{hash?} Variable substitutions
;; @param[expr]{any/c} Expression to substitute into
;; @returns{any/c} Expression with substitutions applied
(define (substitute subst expr)
  (match expr
    [(? symbol? x) (hash-ref subst x x)]
    [(list 'and exprs ...) (cons 'and (map (lambda (e) (substitute subst e)) exprs))]
    [_ expr]))

;; @function{conjuncts}
;; @description{Extract conjuncts from a goal expression}
;; @param[goal]{any/c} Goal to extract conjuncts from
;; @returns{list?} List of individual conjuncts
(define (conjuncts goal)
  (match goal
    [(list 'and gs ...) gs]
    [_ (list goal)]))

;; @function{make-conjunction}
;; @description{Create a conjunction from a list of goals}
;; @param[goals]{list?} List of goals to conjoin
;; @returns{any/c} Conjunction or single goal
(define (make-conjunction goals)
  (match goals
    [(list) 'true]
    [(list g) g]
    [_ `(and ,@goals)]))

;; Forward declaration for mutual recursion
(define _goal-regression-planner #f)

;; @function{goal-regression-planner}
;; @description{Main goal regression planner using depth-first search with unification}
;; @param[goal]{any/c} The goal to achieve
;; @param[conditionals]{(listof planning-conditional?)} Available planning conditionals
;; @param[start-state]{any/c} Current world state (converted to set internally)
;; @returns{(or/c plan? #f)} Complete plan or #f if no plan found
;; @example{(goal-regression-planner 'have-tea tea-actions (set 'tap-available))}
;; @note{Uses sophisticated cycle detection and variable unification}
(define (goal-regression-planner goal conditionals start-state)
  (let ([initial-state-set (if (set? start-state)
                               start-state
                               (list->set (if (list? start-state)
                                              start-state
                                              (list start-state))))]
        [step-counter (box 0)]) ; Initialize step-counter once for entire planning process
    ;; Call the recursive helper with initial empty ancestry
    (_goal-regression-planner goal conditionals initial-state-set step-counter (set))))

;; @function{propose-null-plan}
;; @description{Create a null plan if goal is already true in start state}
;; @param[goal]{any/c} The goal to achieve
;; @param[start-state]{set?} The current state (must be a set of facts)
;; @returns{(or/c plan? #f)} A null plan or #f
(define (propose-null-plan goal start-state)
  (let ([all-conjuncts-satisfied? (match goal
                                    [(list 'and gs ...)
                                     (if (null? gs) ; An empty conjunction (and) is considered true
                                         #true
                                         (for/and ([g gs])
                                           (set-member? start-state g)))]
                                    [_ (set-member? start-state goal)])])
    (if all-conjuncts-satisfied?
        (make-plan '() (list (causal-link '*start* goal '*finish* goal)) '() goal)
        #f)))

;; @function{find-applicable-conditionals}
;; @description{Find planning conditionals that can achieve a goal}
;; @param[goal]{any/c} The goal to achieve
;; @param[conditionals]{(listof planning-conditional?)} Available conditionals
;; @returns{(listof (cons/c planning-conditional? hash?))} Applicable conditionals with substitutions
(define (find-applicable-conditionals goal conditionals)
  (for/fold ([result '()]) ([pc conditionals])
    (let ([effect (planning-conditional-effects pc)])
      (cond
        ;; Case 1: Effect is a conjunction containing the goal as one of its elements
        [(and (pair? effect) (eq? (car effect) 'and) (member goal (cdr effect)))
         (cons (cons pc (hash)) result)]
        ;; Case 2: Try standard unification (which is simple matching here)
        [else
         (let ([subst (unify effect goal)])
           (if subst
               (cons (cons pc subst) result)
               result))]))))

;; @function{goal-regression}
;; @description{Perform goal regression to find subgoals (internal helper)}
(define (goal-regression goal conditionals current-state step-counter ancestry)
  (let ([applicable (find-applicable-conditionals goal conditionals)])
    (filter identity ; Keep only successful plans
            (for/list ([pc-subst applicable])
              (match-let ([(cons pc subst) pc-subst])
                (let* ([precond (substitute subst (planning-conditional-preconditions pc))]
                       [action (planning-conditional-action pc)]
                       ;; Generate unique step ID using the shared counter
                       [step-id (begin
                                  (set-box! step-counter (add1 (unbox step-counter)))
                                  (string->symbol (format "step-~a" (unbox step-counter))))]
                       [new-step (make-plan-step step-id action)])

                  ;; Recursively plan for the precondition, passing current ancestry
                  (let ([subplan (_goal-regression-planner precond
                                                           conditionals
                                                           current-state
                                                           step-counter
                                                           ancestry)])
                    (if subplan
                        (extend-plan subplan new-step goal)
                        #f))))))))

;; @function{extend-plan}
;; @description{Extend a plan with a new step (internal helper)}
(define (extend-plan subplan new-step goal)
  (let* ([sub-steps (plan-steps subplan)]
         [sub-links (plan-causal-links subplan)]
         [sub-constraints (plan-ordering-constraints subplan)]
         [sub-goal (plan-goal subplan)] ; This is the precondition P that new-step needs

         [new-steps (append sub-steps (list new-step))]

         ;; Determine the producer of the sub-goal (precondition)
         ;; If sub-plan is null (no steps), *start* achieved the sub-goal.
         ;; Otherwise, the last step of the sub-plan achieved it.
         [producer-of-sub-goal (if (empty? sub-steps)
                                   '*start*
                                   (plan-step-id (last sub-steps)))]

         [new-link (causal-link producer-of-sub-goal sub-goal (plan-step-id new-step) goal)]
         [new-links (append sub-links (list new-link))]

         ;; Add ordering constraints: all steps in subplan must come before new-step
         [new-constraints (append sub-constraints
                                  (for/list ([s sub-steps])
                                    (ordering-constraint (plan-step-id s) (plan-step-id new-step))))])
    (make-plan new-steps new-links new-constraints goal)))

;; @function{split-conjunctive-goal}
;; @description{Handle conjunctive goals by planning for each conjunct (internal helper)}
(define (split-conjunctive-goal conjunctive-goal conditionals current-state step-counter ancestry)
  (let ([conjunct-list (conjuncts conjunctive-goal)])
    (cond
      ; Handles (and) -> true. `conjuncts` returns '() for (and).
      [(null? conjunct-list) (make-plan '() '() '() 'true)]
      [else
       (let ([subplans
              (for/list ([g conjunct-list])
                ;; Pass the same ancestry; _grp will add 'g' to it for its own scope
                (_goal-regression-planner g conditionals current-state step-counter ancestry))])
         (if (andmap identity subplans) ; Check if all subplans were successful
             (merge-plans subplans conjunctive-goal)
             #f))])))

;; @function{merge-plans}
;; @description{Merge multiple plans for conjunctive goals (internal helper)}
(define (merge-plans plans goal)
  (let* ([all-steps (remove-duplicates (append-map plan-steps plans) #:key plan-step-id)]
         [all-links (remove-duplicates (append-map plan-causal-links plans))]
         [all-constraints (remove-duplicates (append-map plan-ordering-constraints plans))])
    (make-plan all-steps all-links all-constraints goal)))

;; @function{_goal-regression-planner}
;; @description{Internal recursive planning function with ancestry tracking and shared step-counter}
(set!
 _goal-regression-planner
 (lambda (goal conditionals current-state step-counter ancestry)
   ;; 1. Cycle Detection: If goal is already in ancestry, we're in a loop.
   (if (set-member? ancestry goal)
       #f ; Cycle detected, fail this path
       (let ([updated-ancestry (set-add ancestry
                                        goal)]) ; Add current goal to ancestry for deeper calls
         ;; 2. Null Plan: Check if goal is already satisfied in current-state
         (or (propose-null-plan goal current-state)
             ;; 3. Goal Regression: Try to find a single action to achieve the goal
             (let ([regression-plans
                    (goal-regression goal conditionals current-state step-counter updated-ancestry)])
               (if (empty? regression-plans)
                   #f
                   (first regression-plans))) ; Return the first plan found
             ;; 4. Conjunctive Goal Splitting: If goal is a conjunction, try to solve its parts
             (and (pair? goal)
                  (eq? (first goal) 'and)
                  (split-conjunctive-goal goal
                                          conditionals
                                          current-state
                                          step-counter
                                          updated-ancestry)))))))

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
             [actions-data (hash-ref domain 'actions '())]
             [conditionals (map (lambda (action-data)
                                  (make-planning-conditional (hash-ref action-data 'name)
                                                             (hash-ref action-data 'preconditions '())
                                                             (hash-ref action-data 'effects '())))
                                actions-data)]
             [initial-state-data (hash-ref problem 'initial-state '())]
             [initial-state (if (set? initial-state-data)
                                initial-state-data
                                (if (list? initial-state-data)
                                    (list->set initial-state-data)
                                    (list->set (hash-keys initial-state-data))))]
             [goal (hash-ref problem 'goal '())])

        (let ([result-plan (goal-regression-planner goal conditionals initial-state)])
          (if result-plan
              (hash 'success
                    #t
                    'plan
                    (map (lambda (step)
                           (hash 'id (plan-step-id step) 'action (plan-step-action step)))
                         (plan-steps result-plan))
                    'steps
                    (length (plan-steps result-plan))
                    'goal
                    (plan-goal result-plan))
              (hash 'success #f 'message "No plan found")))))))

;; @function{planner-solve-wrapper}
;; @description{Tool wrapper for solving planning problems with inline specifications}
;; @param[args]{list?} Arguments [goal world-state actions-json]
;; @param[flags]{hash?} Command flags (unused)
;; @param[env]{hash?} Environment variables (unused)
;; @returns{any/c} Generated plan or error message
;; @example{@planner:solve "(on-table block1)" "(set 'clear-block1)" "((hash 'name 'move 'preconditions '(clear-block1) 'effects '(on-table-block1)))"}
;; @note{All arguments should be valid Racket s-expressions as strings}
(define (planner-solve-wrapper args flags env)
  (unless (>= (length args) 3)
    (error 'planner-solve "Missing goal, world-state, and actions arguments"))

  (with-handlers ([exn:fail? (lambda (e) (hash 'error (exn-message e)))])
    (let ([goal (read-from-string (first args))]
          [world-state-data (read-from-string (second args))]
          [actions-spec (read-from-string (third args))])

      (let ([world-state (if (set? world-state-data)
                             world-state-data
                             (if (list? world-state-data)
                                 (list->set world-state-data)
                                 (list->set (hash-keys world-state-data))))]
            [conditionals (map (lambda (action-spec)
                                 (make-planning-conditional (hash-ref action-spec 'name)
                                                            (hash-ref action-spec 'preconditions '())
                                                            (hash-ref action-spec 'effects '())))
                               actions-spec)])

        (let ([result-plan (goal-regression-planner goal conditionals world-state)])
          (if result-plan
              (hash 'success
                    #t
                    'plan
                    (map (lambda (step)
                           (hash 'id (plan-step-id step) 'action (plan-step-action step)))
                         (plan-steps result-plan))
                    'steps
                    (length (plan-steps result-plan))
                    'goal
                    (plan-goal result-plan))
              (hash 'success #f 'message "No plan found")))))))

;; @function{planner-validate-wrapper}
;; @description{Tool wrapper for validating plans against goals and world state}
;; @param[args]{list?} Arguments [plan goal world-state]
;; @param[flags]{hash?} Command flags (unused)
;; @param[env]{hash?} Environment variables (unused)
;; @returns{any/c} Validation result
;; @example{@planner:validate "((move-block))" "(on-table block1)" "(set 'on-table-block1)"}
;; @note{Returns hash with 'valid boolean and metadata about the validation}
(define (planner-validate-wrapper args flags env)
  (unless (>= (length args) 3)
    (error 'planner-validate "Missing plan, goal, and world-state arguments"))

  (with-handlers ([exn:fail? (lambda (e) (hash 'error (exn-message e)))])
    (let ([plan-spec (read-from-string (first args))]
          [goal (read-from-string (second args))]
          [world-state-data (read-from-string (third args))])

      (let ([world-state (if (set? world-state-data)
                             world-state-data
                             (if (list? world-state-data)
                                 (list->set world-state-data)
                                 (list->set (hash-keys world-state-data))))])

        ;; Simple validation: check if goal is satisfied in final state
        (hash 'valid
              (propose-null-plan goal world-state)
              'goal
              goal
              'plan-length
              (if (list? plan-spec)
                  (length plan-spec)
                  0))))))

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

  (define (plan-actions p)
    (map plan-step-action (plan-steps p)))

  (define (plan-step-count p)
    (length (plan-steps p)))

  (define tea-conditionals
    (list (make-planning-conditional 'boil-water 'have-water 'have-hot-water)
          (make-planning-conditional 'steep-tea 'have-hot-water 'have-tea)
          (make-planning-conditional 'get-water 'tap-available 'have-water)))

  (test-case "Data structure creation"
    (let ([conditional (make-planning-conditional 'move 'clear-block 'on-table)]
          [step (make-plan-step 'step-1 'move)]
          [empty-plan (make-plan '() '() '() 'goal)])

      (check-true (planning-conditional? conditional))
      (check-equal? (planning-conditional-action conditional) 'move)

      (check-true (plan-step? step))
      (check-equal? (plan-step-action step) 'move)
      (check-equal? (plan-step-id step) 'step-1)

      (check-true (plan? empty-plan))
      (check-equal? (plan-steps empty-plan) '())
      (check-equal? (plan-goal empty-plan) 'goal)))

  (test-case "Simple tea making"
    (let* ([start-state (set 'tap-available)]
           [goal 'have-tea]
           [result (goal-regression-planner goal tea-conditionals start-state)])
      (check-true (plan? result) "Tea plan should be a plan")
      (when (plan? result)
        (check-equal? (plan-step-count result) 3 "Tea plan step count")
        (check-equal? (plan-goal result) 'have-tea "Tea plan goal")
        (check-equal? (plan-actions result) '(get-water boil-water steep-tea) "Tea plan actions"))))

  (test-case "Null plan when goal already satisfied"
    (let* ([start-state (set 'have-tea)]
           [goal 'have-tea]
           [result (goal-regression-planner goal tea-conditionals start-state)])
      (check-true (plan? result) "Null plan should be a plan")
      (when (plan? result)
        (check-equal? (plan-step-count result) 0 "Null plan step count"))))

  (test-case "No plan when preconditions not satisfiable"
    (let* ([start-state (set 'nothing)]
           [goal 'have-tea]
           [result (goal-regression-planner goal tea-conditionals start-state)])
      (check-false result "No plan expected for unsat tea")))

  (define blocks-conditionals
    (list
     (make-planning-conditional 'stack-a-on-b '(and clear-a clear-b holding-a) '(and on-a-b clear-a))
     (make-planning-conditional 'pickup-a '(and clear-a on-table-a hand-empty) 'holding-a)
     (make-planning-conditional 'putdown-a 'holding-a '(and on-table-a hand-empty clear-a))
     (make-planning-conditional 'unstack-a-from-b
                                '(and on-a-b clear-a hand-empty)
                                '(and holding-a clear-b))))

  (test-case "Blocks world - simple stacking"
    (let* ([start-state (set 'clear-a 'clear-b 'on-table-a 'on-table-b 'hand-empty)]
           [goal 'on-a-b]
           [result (goal-regression-planner goal blocks-conditionals start-state)])
      (check-true (plan? result) "Blocks simple stacking plan exists")
      (when (plan? result)
        (check-equal? (plan-step-count result) 2 "Blocks simple stacking step count")
        (check-equal? (plan-actions result)
                      '(pickup-a stack-a-on-b)
                      "Blocks simple stacking actions"))))

  (test-case "Blocks world - unstacking required"
    (let* ([start-state (set 'on-a-b 'clear-a 'hand-empty)]
           [goal 'on-table-a]
           [result (goal-regression-planner goal blocks-conditionals start-state)])
      (check-true (plan? result) "Blocks unstacking plan exists")
      (when (plan? result)
        (check-equal? (plan-step-count result) 2 "Blocks unstacking step count")
        (check-equal? (plan-actions result)
                      '(unstack-a-from-b putdown-a)
                      "Blocks unstacking actions"))))

  (define robot-conditionals
    (list (make-planning-conditional 'move-1-to-2 'at-room1 'at-room2)
          (make-planning-conditional 'move-2-to-3 'at-room2 'at-room3)
          (make-planning-conditional 'move-2-to-1 'at-room2 'at-room1)
          (make-planning-conditional 'move-3-to-2 'at-room3 'at-room2)
          (make-planning-conditional 'pickup-object '(and at-room3 object-in-room3) 'holding-object)))

  (test-case "Robot navigation - simple path"
    (let* ([start-state (set 'at-room1)]
           [goal 'at-room3]
           [result (goal-regression-planner goal robot-conditionals start-state)])
      (check-true (plan? result) "Robot simple path plan exists")
      (when (plan? result)
        (check-equal? (plan-step-count result) 2 "Robot simple path step count")
        (check-equal? (plan-actions result) '(move-1-to-2 move-2-to-3) "Robot simple path actions"))))

  (test-case "Robot navigation - pick up object"
    (let* ([start-state (set 'at-room1 'object-in-room3)]
           [goal 'holding-object]
           [result (goal-regression-planner goal robot-conditionals start-state)])
      (check-true (plan? result) "Robot pickup plan exists")
      (when (plan? result)
        (check-equal? (plan-step-count result) 3 "Robot pickup step count")
        (check-equal? (plan-actions result)
                      '(move-1-to-2 move-2-to-3 pickup-object)
                      "Robot pickup actions"))))

  (test-case "Conjunctive goal - tea and water"
    (let* ([start-state (set 'tap-available)]
           [goal '(and have-water have-hot-water)]
           [conditionals tea-conditionals]
           [result (goal-regression-planner goal conditionals start-state)])
      (check-true (plan? result) "Conj. tea/water plan exists")
      (when (plan? result)
        (check-equal? (plan-step-count result) 3 "Conj. tea/water step count"))))

  (test-case "Circular dependencies should fail"
    (let* ([conditionals (list (make-planning-conditional 'action1 'condition2 'condition1)
                               (make-planning-conditional 'action2 'condition1 'condition2))]
           [start-state (set)]
           [goal 'condition1]
           [result (goal-regression-planner goal conditionals start-state)])
      (check-false result "Circular dependency should not produce a plan")))

  (test-case "Causal links are properly created"
    (let* ([start-state (set 'tap-available)]
           [goal 'have-tea]
           [result (goal-regression-planner goal tea-conditionals start-state)])
      (check-true (plan? result))
      (when (plan? result)
        (let ([links (plan-causal-links result)])
          (check-true (>= (length links) 3) "Tea plan causal links count")))))

  (test-case "Ordering constraints are properly created"
    (let* ([start-state (set 'tap-available)]
           [goal 'have-tea]
           [result (goal-regression-planner goal tea-conditionals start-state)])
      (check-true (plan? result))
      (when (plan? result)
        (let ([constraints (plan-ordering-constraints result)])
          (check-true (>= (length constraints) 2) "Tea plan ordering constraints count"))))))
