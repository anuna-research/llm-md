#lang racket

#|
  @title{Environment Management}
  @author{Anuna Research}
  @date{2025-07-07}

  This module provides functions for managing environments in LLM-MD.
 |#

(require racket/contract
         "../logging.rkt"
         "types.rkt")

(provide ENV-NAME-KEY
         ENV-ID-KEY
         ENV-TIMESTAMP-KEY
         (contract-out [make-environment (->* () ((or/c environment? #f)) environment?)]
                       [get-env-metadata
                        (-> environment?
                            any/c ; key
                            (->* () (#:default any/c) any/c)
                            any/c)]
                       [make-global-environment (-> environment?)]
                       [lookup-variable (-> string? environment? any/c)]
                       [lookup-variable/default (-> string? environment? any/c any/c)]
                       [set-variable! (-> string? any/c environment? void?)]
                       [extend-environment
                        (-> (listof string?) (listof any/c) environment? environment?)]
                       [define-variable! (-> string? any/c environment? void?)]
                       [find-defining-environment (-> string? environment? (or/c environment? #f))]
                       [delete-variable! (-> string? environment? boolean?)]
                       [variable-exists? (-> string? environment? boolean?)]
                       [get-environment-chain (-> environment? (listof environment?))]
                       [get-all-bindings (-> environment? (hash/c string? any/c))]
                       [check-variable-access (-> string? string? environment? boolean?)]
                       [merge-environments! (-> environment? environment? boolean? void?)]
                       [with-extended-environment
                       (-> environment? (listof string?) (listof any/c) (-> environment? any) any)]
                        [initialize-scoped-variables! (-> environment? void?)]
                        [lookup-scoped-variable (-> string? symbol? environment? any/c)]
                        [set-scoped-variable! (-> string? any/c symbol? environment? void?)]
                        [delete-scoped-variable! (-> string? symbol? environment? boolean?)]
                        [clear-scope! (-> symbol? environment? void?)]))

;; Special keys for environment metadata (using strings that are unlikely to conflict)
(define ENV-NAME-KEY "__env:name__")
(define ENV-ID-KEY "__env:id__")
(define ENV-TIMESTAMP-KEY "__env:timestamp__")

;; Scoped variable storage keys
(define GLOBAL-VARS-KEY "__global_vars")
(define SESSION-VARS-KEY "__session_vars")
(define AGENT-VARS-KEY "__agent_vars")
(define LOCAL-VARS-KEY "__local_vars")

;; Global environment singleton
(define global-environment-instance #f)

;; @function make-global-environment
;; @description Creates or returns the global environment singleton
;; @return The global environment instance
(define (make-global-environment)
  (if global-environment-instance
      global-environment-instance
      (begin
        (set! global-environment-instance (environment (make-hash) #f))
        (set-env-metadata! global-environment-instance ENV-NAME-KEY "global")
        global-environment-instance)))

;; @function{check-variable-access}
;; @description{Checks if an agent has access to a variable based on contracts}
;; @param[agent-name]{any/c} The name of the agent (symbol or string)
;; @param[var-name]{any/c} The name of the variable (symbol or string)
;; @param[env]{environment?} The environment to check in
;; @returns{boolean?} #t if access is allowed, #f otherwise
(define (check-variable-access agent-name var-name env)
  (define agent-contracts (lookup-variable "agent-contracts" env))
  (define agent-contract (hash-ref agent-contracts agent-name #f))

  ;; If no contract exists, allow access (backward compatibility)
  (if (not agent-contract)
      #t
      ;; Otherwise check if the variable is in the agent's requires list
      (let ([requires (if (procedure? agent-contract)
                          (error "Invalid agent contract type")
                          (hash-ref agent-contract 'requires '()))])
        ;; Convert member results to proper boolean values
        (or (and (member var-name requires) #t)
            ;; Special variables are always accessible
            (and (member var-name '(iteration_count total_tokens __eval_queue)) #t)))))

;; @function make-environment
;; @description Creates a new environment with optional parent
;; @param parent Optional parent environment
;; @return A new environment instance
(define (make-environment [parent #f])
  (log-debug "make-environment: ENTERED. Parent is an environment? ~s. Parent is #f? ~s."
             (environment? parent)
             (not parent))
  ;; ... (rest of your existing make-environment, including the fixed detailed logging for actual parent envs)
  (define env (environment (make-hash) parent))

  (define new-env-id (gensym 'env))
  ;; (log-debug "make-environment: Struct created. Generated ID for new env: ~s" new-env-id) ; Already logged below with name

  (set-env-metadata! env ENV-TIMESTAMP-KEY (current-inexact-milliseconds))
  (set-env-metadata! env ENV-ID-KEY new-env-id)

  (if (environment? parent) ; Use environment? to be sure it's a valid parent struct
      (let* ([parent-id (get-env-metadata parent ENV-ID-KEY "unknown-parent-id")]
             [parent-name (get-env-metadata parent ENV-NAME-KEY "unnamed-parent")]
             [child-name (format "child-of-~a-[~a]" parent-name new-env-id)])
        (log-debug "make-environment: Creating ROOT env. Name will be 'unnamed' (default). ID: ~s"
                   new-env-id)
        (set-env-metadata! env ENV-NAME-KEY (format "root-env-~a" (object-name new-env-id))))
      (begin
        (log-debug "make-environment: Creating ROOT env. Name will be 'unnamed' (default). ID: ~s"
                   new-env-id)))
  (log-debug "make-environment: FINISHED creating env ID: ~s (Name: ~s)"
             (get-env-metadata env ENV-ID-KEY "error-getting-id")
             (get-env-metadata env ENV-NAME-KEY "unnamed"))
  env)

;; @function set-env-metadata!
;; @description Sets a metadata value in the environment
;; @param env The environment to update
;; @param key The metadata key
;; @param value The metadata value
(define (set-env-metadata! env key value)
  (hash-set! (environment-bindings env) key value))

;; @function get-env-metadata
;; @description Gets a metadata value from the environment
;; @param env The environment to query
;; @param key The metadata key
;; @param default The default value if key isn't found
;; @return The metadata value or default
(define (get-env-metadata env key [default #f])
  (hash-ref (environment-bindings env) key default))

;; @function access-nested-value
;; @description Access a nested value in a data structure using dot notation
;; @param base-value The base value/structure
;; @param path The dot-separated path to access
;; @return The nested value or #f if not found
(define (access-nested-value base-value path)
  (cond
    ;; If path is empty, return the base value
    [(string=? path "") base-value]

    ;; If base value is a hash table, look up the next part
    [(hash? base-value)
     (define dot-match (regexp-match-positions "\\." path))
     (define dot-position (and dot-match (caar dot-match)))
     (define next-key
       (if dot-position
           (substring path 0 dot-position)
           path))
     (define rest-path
       (if dot-position
           (substring path (add1 dot-position))
           ""))
     (cond
       ;; Try string key
       [(hash-ref base-value next-key #f)
        =>
        (lambda (val) (access-nested-value val rest-path))]

       ;; Try symbol key
       [(hash-ref base-value (string->symbol next-key) #f)
        =>
        (lambda (val) (access-nested-value val rest-path))]

       ;; Not found
       [else #f])]

    ;; If base value is a list or vector, try to access by index
    [(or (list? base-value) (vector? base-value))
     (define dot-match (regexp-match-positions "\\." path))
     (define dot-position (and dot-match (caar dot-match)))
     (define index-str
       (if dot-position
           (substring path 0 dot-position)
           path))
     (define rest-path
       (if dot-position
           (substring path (add1 dot-position))
           ""))
     ;; Try to convert index string to number
     (define index (string->number index-str))
     (if (and index (exact-nonnegative-integer? index))
         (let ([element (if (list? base-value)
                            (and (< index (length base-value)) (list-ref base-value index))
                            (and (< index (vector-length base-value))
                                 (vector-ref base-value index)))])
           (if element
               (access-nested-value element rest-path)
               #f))
         #f)]

    ;; Base value is not a hash or list/vector, can't access nested value
    [else #f]))

;; @function lookup-variable
;; @description Looks up a variable in the environment chain
;; @param name The variable name to look up
;; @param env The environment to start searching from
;; @return The variable's value or #f if not found
;; Update the lookup-variable function to handle dot notation
(define (lookup-variable name env)
  (lookup-variable-internal name env #t))

;; Internal lookup function with optional access control
(define (lookup-variable-internal name env check-access?)
  (log-debug "lookup-variable called with name: ~a\n" name)

  ;; Skip metadata keys
  (when (or (equal? name ENV-NAME-KEY) (equal? name ENV-ID-KEY) (equal? name ENV-TIMESTAMP-KEY))
    (if (environment-parent env)
        (lookup-variable-internal name (environment-parent env) check-access?)
        #f))

  ;; Check if this is an agent requesting a variable and enforce access control
  ;; Only do access control if check-access? is true and this isn't a system variable
  (define system-variables
    '("__current_agent" "__eval_queue" "context_toml" "var-contracts" "agent-contracts" "protocols"))
  (define current-agent
    (and check-access?
         (not (member name system-variables))
         (lookup-variable-internal "__current_agent" env #f)))
  (when (and check-access?
             current-agent
             (not (equal? name "__current_agent")) ; Allow agent to see its own name
             (not (or (equal? name ENV-NAME-KEY)
                      (equal? name ENV-ID-KEY)
                      (equal? name ENV-TIMESTAMP-KEY)))
             (not (member name system-variables)))
    (define agent-contracts (or (lookup-variable-internal "agent-contracts" env #f) (hash)))
    (define agent-name
      (if (symbol? current-agent)
          current-agent
          (string->symbol current-agent)))
    (define agent-contract (hash-ref agent-contracts agent-name #f))

    ;; If contract exists, enforce 'requires' list
    (when agent-contract
      (define requires (hash-ref agent-contract 'requires '()))
      (define var-name
        (if (string? name)
            (string->symbol name)
            name))
      ;; Skip check for built-in/special variables
      (unless (or (member var-name '(iteration_count total_tokens __eval_queue))
                  (member var-name requires))
        (log-warning "Access denied: Agent ~a attempted to access ~a without permission"
                     current-agent
                     name)
        (error 'lookup-variable
               "Access denied: Agent ~a cannot access variable ~a (contract violation)"
               current-agent
               name))))

  (log-debug "Current environment: ~a\n" (get-env-metadata env ENV-NAME-KEY "unnamed"))
  (log-debug "Current environment bindings: ~a\n"
             (filter (lambda (pair)
                       (not (or (equal? (car pair) ENV-NAME-KEY)
                                (equal? (car pair) ENV-ID-KEY)
                                (equal? (car pair) ENV-TIMESTAMP-KEY))))
                     (hash->list (environment-bindings env))))

  ;; Check if we have a dot notation access
  (define dot-match (regexp-match-positions "\\." name))
  (define dot-position (and dot-match (caar dot-match)))

  (define result
    (if dot-position
        ;; Handle dot notation
        (let* ([base-name (substring name 0 dot-position)]
               [rest-path (substring name (add1 dot-position))]
               [base-value (lookup-variable-internal base-name env check-access?)])
          (if base-value
              (access-nested-value base-value rest-path)
              #f))
        ;; Regular variable lookup
        (cond
          [(hash-ref (environment-bindings env) name #f)
           =>
           values]
          [(environment-parent env)
           (lookup-variable-internal name (environment-parent env) check-access?)]
          [else #f])))

  (log-debug "lookup-variable result for ~a: ~a\n" name result)
  result)

;; @function lookup-variable/default
;; @description Looks up a variable with a default value if not found
;; @param name The variable name to look up
;; @param env The environment to start searching from
;; @param default Value to return if variable is not found
;; @return The variable's value or default if not found
(define (lookup-variable/default name env default)
  (or (lookup-variable-internal name env #t) default))

;; @function find-defining-environment
;; @description Finds the environment where a variable is defined
;; @param name The variable name to look up
;; @param env The environment to start searching from
;; @return The environment where the variable is defined or #f if not found
(define (find-defining-environment name env)
  (log-debug "find-defining-environment: name=~s, current-env-name=~s, actual-parent-env?=~s"
             name
             (get-env-metadata env ENV-NAME-KEY "unnamed")
             (environment? (environment-parent env)))

  ;; Check if name is one of the internal metadata keys and if so, don't treat it as a user variable for defining purposes.
  ;; This prevents trying to "find a definition" for internal keys.
  (when (or (equal? name ENV-NAME-KEY) (equal? name ENV-ID-KEY) (equal? name ENV-TIMESTAMP-KEY))
    (log-debug "find-defining-environment: Skipping internal metadata key ~s" name)
    #f) ;; Or, if it should look in parent: (if (environment-parent env) (find-defining-environment name (environment-parent env)) #f)
  ;; For now, let's assume internal keys are never "redefined" this way.

  (cond
    [(hash-ref (environment-bindings env) name #f)
     (log-debug "find-defining-environment: Found ~s in env ~s"
                name
                (get-env-metadata env ENV-NAME-KEY "unnamed"))
     env]
    [(environment-parent env)
     (log-debug "find-defining-environment: ~s not in ~s, trying parent."
                name
                (get-env-metadata env ENV-NAME-KEY "unnamed"))
     (find-defining-environment name (environment-parent env))]
    [else
     (log-debug "find-defining-environment: ~s not found in chain starting from ~s"
                name
                (get-env-metadata env ENV-NAME-KEY "unnamed"))
     #f]))

;; @function set-variable!
;; @description Sets a variable's value in the environment chain
;; @param name The variable name
;; @param value The value to set
;; @param env The target environment
;; @note This will set the value in the defining environment if it exists in the chain
(define (set-variable! name value env)
  (log-debug "set-variable!: name=~s, value=~s (first 50 chars), target-env-name=~s"
             name
             (if (string? value)
                 (substring value 0 (min 50 (string-length value)))
                 value)
             (get-env-metadata env ENV-NAME-KEY "unnamed"))
  (define defining-env (find-defining-environment name env))
  (if defining-env
      (begin
        (log-debug "set-variable!: Updating ~s in defining-env ~s"
                   name
                   (get-env-metadata defining-env ENV-NAME-KEY "unnamed"))
        (hash-set! (environment-bindings defining-env) name value))
      (begin
        (log-debug "set-variable!: Defining new ~s in current-env ~s"
                   name
                   (get-env-metadata env ENV-NAME-KEY "unnamed"))
        (hash-set! (environment-bindings env) name value))))

;; @function extend-environment
;; @description Creates a new environment with given bindings and parent
;; @param vars List of variable names
;; @param vals List of corresponding values
;; @param base-env The parent environment
;; @return A new environment with the specified bindings
(define (extend-environment vars vals base-env)
  (unless (= (length vars) (length vals))
    (error 'extend-environment
           "Number of variables (~a) does not match number of values (~a)"
           (length vars)
           (length vals)))
  (let ([new-env (make-environment base-env)])
    (for ([var (in-list vars)]
          [val (in-list vals)])
      (unless (string? var)
        (error 'extend-environment "Variable name must be a string: ~v" var))
      (hash-set! (environment-bindings new-env) var val))
    new-env))

;; @function with-extended-environment
;; @description Executes a thunk in an extended environment
;; @param base-env The base environment to extend
;; @param vars List of variable names
;; @param vals List of corresponding values
;; @param thunk Function to execute with the extended environment
;; @return Result of executing the thunk
(define (with-extended-environment base-env vars vals thunk)
  (define extended-env (extend-environment vars vals base-env))
  (thunk extended-env))

;; @function define-variable!
;; @description Defines a new variable in the current environment
;; @param var The variable name
;; @param val The initial value
;; @param env The target environment
(define (define-variable! var val env)
  (unless (string? var)
    (error 'define-variable! "Variable name must be a string: ~v" var))
  (hash-set! (environment-bindings env) var val))

;; @function variable-exists?
;; @description Check if a variable exists in the environment chain
;; @param name The variable name to check
;; @param env The environment to start checking from
;; @return Boolean indicating whether the variable exists
(define (variable-exists? name env)
  (and (find-defining-environment name env) #t))

;; @function delete-variable!
;; @description Removes a variable from its defining environment
;; @param name The variable name to delete
;; @param env The environment to start from
;; @return Boolean indicating success of deletion
(define (delete-variable! name env)
  (define defining-env (find-defining-environment name env))
  (if defining-env
      (begin
        (hash-remove! (environment-bindings defining-env) name)
        #t)
      #f))

;; @function get-environment-chain
;; @description Gets a list of environments in the chain from current to root
;; @param env The starting environment
;; @return List of environments in the chain
(define (get-environment-chain env)
  (if (environment-parent env)
      (cons env (get-environment-chain (environment-parent env)))
      (list env)))

;; @function get-all-bindings
;; @description Gets all bindings visible from the current environment
;; @param env The environment to start from
;; @return Hash table of all visible bindings
(define (get-all-bindings env)
  (define result (make-hash))
  (define chain (get-environment-chain env))

  ;; Process environments from root to current to ensure proper shadowing
  (for ([e (reverse chain)])
    (for ([(k v) (in-hash (environment-bindings e))])
      ;; Skip metadata keys
      (unless (or (equal? k ENV-NAME-KEY) (equal? k ENV-ID-KEY) (equal? k ENV-TIMESTAMP-KEY))
        (hash-set! result k v))))

  result)

;; @function merge-environments!
;; @description Merges all bindings from source into target environment
;; @param target Target environment to merge into
;; @param source Source environment to merge from
;; @param shadow? Whether to override existing bindings in target
;; @return void
(define (merge-environments! target source shadow?)
  (for ([(name val) (in-hash (environment-bindings source))])
    ;; Skip metadata keys
    (unless (or (equal? name ENV-NAME-KEY) (equal? name ENV-ID-KEY) (equal? name ENV-TIMESTAMP-KEY))
      (when (or shadow? (not (hash-has-key? (environment-bindings target) name)))
        (hash-set! (environment-bindings target) name val)))))

;; @function initialize-scoped-variables!
;; @description Initialize scoped variable storage in the environment
;; @param env The environment to initialize
(define (initialize-scoped-variables! env)
  (define bindings (environment-bindings env))
  
  (unless (hash-has-key? bindings GLOBAL-VARS-KEY)
    (hash-set! bindings GLOBAL-VARS-KEY (make-hash)))
  (unless (hash-has-key? bindings SESSION-VARS-KEY)
    (hash-set! bindings SESSION-VARS-KEY (make-hash)))
  (unless (hash-has-key? bindings AGENT-VARS-KEY)
    (hash-set! bindings AGENT-VARS-KEY (make-hash)))
  (unless (hash-has-key? bindings LOCAL-VARS-KEY)
    (hash-set! bindings LOCAL-VARS-KEY (make-hash))))

;; @function scope-variable-name
;; @description Get the storage key for a given scope
;; @param scope The scope symbol
;; @return The storage key string
(define (scope-variable-name scope)
  (case scope
    ['global GLOBAL-VARS-KEY]
    ['session SESSION-VARS-KEY]
    ['agent AGENT-VARS-KEY]
    ['local LOCAL-VARS-KEY]
    [else LOCAL-VARS-KEY]))

;; @function get-search-scopes
;; @description Get the list of scopes to search for a variable, in order of precedence
;; @param scope The starting scope
;; @return List of scopes to search
(define (get-search-scopes scope)
  (case scope
    ['global '(global)]
    ['session '(session global)]
    ['agent '(agent session global)]
    ['local '(local agent session global)]
    [else '(local agent session global)]))

;; @function lookup-scoped-variable
;; @description Look up a variable with scope hierarchy
;; @param name The variable name
;; @param scope The starting scope
;; @param env The environment
;; @return The variable value or #f if not found
(define (lookup-scoped-variable name scope env)
  (initialize-scoped-variables! env)
  (define search-scopes (get-search-scopes scope))
  
  (for/or ([search-scope search-scopes])
    (lookup-variable-in-specific-scope name search-scope env)))

;; @function lookup-variable-in-specific-scope
;; @description Look up a variable in a specific scope only
;; @param name The variable name
;; @param scope The scope to search
;; @param env The environment
;; @return The variable value or #f if not found
(define (lookup-variable-in-specific-scope name scope env)
  (define bindings (environment-bindings env))
  (define scope-key (scope-variable-name scope))
  (define scope-vars (hash-ref bindings scope-key (make-hash)))
  (hash-ref scope-vars name #f))

;; @function set-scoped-variable!
;; @description Set a variable in a specific scope
;; @param name The variable name
;; @param value The variable value
;; @param scope The scope to set in
;; @param env The environment
(define (set-scoped-variable! name value scope env)
  (initialize-scoped-variables! env)
  (define bindings (environment-bindings env))
  (define scope-key (scope-variable-name scope))
  (define scope-vars (hash-ref bindings scope-key (make-hash)))
  (hash-set! scope-vars name value)
  (hash-set! bindings scope-key scope-vars)
  (log-debug "Set ~a variable ~a = ~a" scope name value))

;; @function delete-scoped-variable!
;; @description Delete a variable from a specific scope
;; @param name The variable name
;; @param scope The scope to delete from
;; @param env The environment
;; @return Boolean indicating success
(define (delete-scoped-variable! name scope env)
  (initialize-scoped-variables! env)
  (define bindings (environment-bindings env))
  (define scope-key (scope-variable-name scope))
  (define scope-vars (hash-ref bindings scope-key (make-hash)))
  (if (hash-has-key? scope-vars name)
      (begin
        (hash-remove! scope-vars name)
        (hash-set! bindings scope-key scope-vars)
        #t)
      #f))

;; @function clear-scope!
;; @description Clear all variables in a specific scope
;; @param scope The scope to clear
;; @param env The environment
(define (clear-scope! scope env)
  (initialize-scoped-variables! env)
  (define bindings (environment-bindings env))
  (define scope-key (scope-variable-name scope))
  (hash-set! bindings scope-key (make-hash))
  (log-debug "Cleared ~a scope" scope))

(module+ test
  (require rackunit)

  (test-case "Environment Creation and Basic Operations"
    (define env (make-environment))
    (check-false (lookup-variable "x" env))

    (set-variable! "x" 42 env)
    (check-equal? (lookup-variable "x" env) 42)

    (define child-env (make-environment env))
    (check-equal? (lookup-variable "x" child-env) 42)

    (set-variable! "y" 100 child-env)
    (check-equal? (lookup-variable "y" child-env) 100)
    (check-false (lookup-variable "y" env)))

  (test-case "Environment Extension"
    (define base-env (make-environment))
    (define extended-env (extend-environment '("x" "y") '(1 2) base-env))

    (check-equal? (lookup-variable "x" extended-env) 1)
    (check-equal? (lookup-variable "y" extended-env) 2)

    (check-exn exn:fail? (λ () (extend-environment '("a" "b") '(1) base-env))))

  (test-case "Variable Definition and Lookup"
    (define env (make-environment))
    (define-variable! "x" 42 env)
    (check-equal? (lookup-variable "x" env) 42)

    (check-exn exn:fail? (λ () (define-variable! 'not-a-string 42 env)))

    (define parent-env (make-environment))
    (define child-env (make-environment parent-env))
    (define-variable! "y" 100 parent-env)
    (check-equal? (lookup-variable "y" child-env) 100)
    (check-equal? (find-defining-environment "y" child-env) parent-env))

  (test-case "Enhanced Environment Operations"
    ;; Test shadowing
    (define parent (make-environment))
    (define child (make-environment parent))
    (define-variable! "x" "parent-value" parent)
    (define-variable! "x" "child-value" child)

    ;; Test if lookup works correctly with shadowing
    (check-equal? (lookup-variable "x" child) "child-value")
    (check-equal? (lookup-variable "x" parent) "parent-value")

    ;; Test set-variable! updates in current env by default
    (set-variable! "z" "new-value" child)
    (check-equal? (lookup-variable "z" child) "new-value")
    (check-false (lookup-variable "z" parent))

    ;; Test variable deletion
    (check-true (delete-variable! "x" child))
    (check-equal? (lookup-variable "x" child) "parent-value")

    ;; Test variable existence
    (check-true (variable-exists? "x" parent))
    (check-false (variable-exists? "nonexistent" parent)))

  (test-case "Environment Chain and Merging"
    (define global (make-global-environment))
    (define module-env (make-environment global))
    (define function-env (make-environment module-env))

    ;; Set variables at different levels
    (define-variable! "global-var" "global" global)
    (define-variable! "module-var" "module" module-env)
    (define-variable! "local-var" "local" function-env)

    ;; Test environment chain
    (define chain (get-environment-chain function-env))
    (check-equal? (length chain) 3)
    (check-eq? (first chain) function-env)
    (check-eq? (second chain) module-env)
    (check-eq? (third chain) global)

    ;; Test all-bindings collection
    (define all-bindings (get-all-bindings function-env))
    (check-equal? (hash-ref all-bindings "global-var") "global")
    (check-equal? (hash-ref all-bindings "module-var") "module")
    (check-equal? (hash-ref all-bindings "local-var") "local")

    ;; Test environment merging
    (define target (make-environment))
    (define source (make-environment))
    (define-variable! "a" 1 source)
    (define-variable! "b" 2 source)
    (define-variable! "c" 3 target)

    ;; Merge without shadowing
    (merge-environments! target source #f)
    (check-equal? (lookup-variable "a" target) 1)
    (check-equal? (lookup-variable "b" target) 2)
    (check-equal? (lookup-variable "c" target) 3)

    ;; Check merging with shadowing
    (define-variable! "c" 4 source)
    (merge-environments! target source #t)
    (check-equal? (lookup-variable "c" target) 4))

  (test-case "With Extended Environment"
    (define base-env (make-environment))
    (define-variable! "base-var" 42 base-env)

    (define result
      (with-extended-environment base-env
                                 '("x" "y")
                                 '(1 2)
                                 (lambda (ext-env)
                                   (check-equal? (lookup-variable "x" ext-env) 1)
                                   (check-equal? (lookup-variable "y" ext-env) 2)
                                   (check-equal? (lookup-variable "base-var" ext-env) 42)
                                   (+ (lookup-variable "x" ext-env) (lookup-variable "y" ext-env)))))

    (check-equal? result 3))

  (test-case "Environment Predicates and Accessors"
    (define env (make-environment))
    (check-true (environment? env))
    (check-false (environment? 42))
    (check-true (hash? (environment-bindings env)))
    (check-false (environment-parent env))

    (define child-env (make-environment env))
    (check-eq? (environment-parent child-env) env))

  (test-case "Variable access control"
    (define env (make-environment #f))
    (define agent-contracts (hash 'test-agent (hash 'requires '(allowed-var))))
    (define-variable! "agent-contracts" agent-contracts env)

    (check-true (check-variable-access 'test-agent 'allowed-var env))
    (check-false (check-variable-access 'test-agent 'restricted-var env))
    (check-true (check-variable-access 'test-agent 'iteration_count env)) ; Special variable
    (check-true (check-variable-access 'unknown-agent 'any-var env))) ; No contract = allowed

  (test-case "Scoped variable operations"
    (define env (make-environment))
    (initialize-scoped-variables! env)
    
    ;; Set variables in different scopes
    (set-scoped-variable! "local_var" "local_value" 'local env)
    (set-scoped-variable! "agent_var" "agent_value" 'agent env)
    (set-scoped-variable! "session_var" "session_value" 'session env)
    (set-scoped-variable! "global_var" "global_value" 'global env)
    
    ;; Test scope resolution
    (check-equal? (lookup-scoped-variable "local_var" 'local env) "local_value")
    (check-equal? (lookup-scoped-variable "agent_var" 'local env) "agent_value")
    (check-equal? (lookup-scoped-variable "session_var" 'local env) "session_value")
    (check-equal? (lookup-scoped-variable "global_var" 'local env) "global_value")
    
    ;; Test scope isolation  
    (check-equal? (lookup-scoped-variable "local_var" 'session env) #f)
    (check-equal? (lookup-scoped-variable "agent_var" 'session env) #f)
    (check-equal? (lookup-scoped-variable "session_var" 'global env) #f)
    
    ;; Test variable deletion
    (check-true (delete-scoped-variable! "local_var" 'local env))
    (check-equal? (lookup-scoped-variable "local_var" 'local env) #f)
    
    ;; Test scope clearing
    (clear-scope! 'agent env)
    (check-equal? (lookup-scoped-variable "agent_var" 'local env) #f)))
