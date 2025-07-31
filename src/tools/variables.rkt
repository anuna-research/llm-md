#lang racket

#|
 @title{Variable Scoping System}
 @author{LLM-MD Development Team}
 @date{2025-01-31}

 This module provides a hierarchical variable scoping system for tool commands,
 supporting local, agent, session, and global scopes with proper variable
 substitution and lifecycle management.
|#

(require racket/contract
         racket/string
         racket/logging
         "../parser/ast.rkt")

(provide (contract-out [initialize-variable-scopes! (-> hash? void?)]
                       [lookup-variable-scoped (-> string? symbol? hash? any/c)]
                       [set-variable-scoped! (-> string? any/c symbol? hash? void?)]
                       [substitute-string-variables (-> string? hash? string?)]
                       [substitute-variables-in-args (-> (listof string?) hash? (listof string?))]
                       [mark-variable-substitutions (-> (listof string?) (listof string?))]
                       [mark-string-variables (-> string? string?)]
                       [mark-flag-substitutions (-> hash? hash?)]
                       [scope-variable-name (-> symbol? string?)]
                       [clear-scope! (-> symbol? hash? void?)]
                       [list-variables-in-scope (-> symbol? hash? (listof string?))]
                       [variable-exists? (-> string? symbol? hash? boolean?)]))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Scope Management
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Scope hierarchy: local -> agent -> session -> global
(define SCOPE-HIERARCHY '(local agent session global))

;; @function{scope-variable-name}
;; @description{Get the internal variable name for a given scope}
;; @param[scope]{symbol?} The scope level (global, session, agent, local)
;; @returns{string?} The internal variable name for the scope
;; @example{(scope-variable-name 'global) ; => "__global_vars"}
(define (scope-variable-name scope)
  (case scope
    ['global "__global_vars"]
    ['session "__session_vars"]
    ['agent "__agent_vars"]
    ['local "__local_vars"]
    [else "__local_vars"]))

(define (initialize-variable-scopes! env)
  "Initialize all variable scopes in the environment."
  (for ([scope SCOPE-HIERARCHY])
    (define scope-var-name (scope-variable-name scope))
    (unless (hash-has-key? env scope-var-name)
      (hash-set! env scope-var-name (make-hash)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Variable Resolution and Assignment
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (lookup-variable-scoped name scope env)
  "Look up a variable with scope resolution."
  (define search-scopes (get-search-scopes scope))

  (for/or ([search-scope search-scopes])
    (lookup-variable-in-scope name search-scope env)))

(define (lookup-variable-in-scope name scope env)
  "Look up a variable in a specific scope."
  (define scope-var-name (scope-variable-name scope))
  (define scope-vars (hash-ref env scope-var-name (make-hash)))
  (hash-ref scope-vars name #f))

(define (get-search-scopes scope)
  "Get the list of scopes to search for a variable, in order of precedence."
  (case scope
    ['global '(global)]
    ['session '(session global)]
    ['agent '(agent session global)]
    ['local '(local agent session global)]
    [else '(local agent session global)]))

(define (set-variable-scoped! name value scope env)
  "Set a variable in the specified scope."
  (define scope-var-name (scope-variable-name scope))
  (define scope-vars (hash-ref env scope-var-name (make-hash)))
  (hash-set! scope-vars name value)
  (hash-set! env scope-var-name scope-vars)
  (log-debug "Set ~a variable ~a = ~a" scope name value))

(define (variable-exists? name scope env)
  "Check if a variable exists in the given scope or its search hierarchy."
  (not (eq? (lookup-variable-scoped name scope env) #f)))

(define (clear-scope! scope env)
  "Clear all variables in a specific scope."
  (define scope-var-name (scope-variable-name scope))
  (hash-set! env scope-var-name (make-hash))
  (log-debug "Cleared ~a scope" scope))

(define (list-variables-in-scope scope env)
  "List all variable names in a specific scope."
  (define scope-var-name (scope-variable-name scope))
  (define scope-vars (hash-ref env scope-var-name (make-hash)))
  (hash-keys scope-vars))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Variable Substitution
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (substitute-variables-in-args args env)
  "Substitute variables in a list of tool arguments."
  (map (lambda (arg) (substitute-string-variables arg env)) args))

(define (substitute-string-variables str env)
  "Substitute variables in a string argument."
  ;; Handle both @{variable} syntax and marked substitutions
  (define result
    (regexp-replace* #rx"@\\{([a-zA-Z][a-zA-Z0-9_.-]+)\\}"
                     str
                     (lambda (match var-name)
                       (define value (lookup-variable-scoped var-name 'local env))
                       (if value
                           (if (string? value)
                               value
                               (format "~a" value))
                           (begin
                             (log-warning "Undefined variable: ~a" var-name)
                             match))))) ; Keep original if undefined

  ;; Handle pre-marked substitutions (VAR_SUBST:variable)
  (regexp-replace* #rx"VAR_SUBST:([a-zA-Z][a-zA-Z0-9_.-]+)"
                   result
                   (lambda (match var-name)
                     (define value (lookup-variable-scoped var-name 'local env))
                     (if value
                         (if (string? value)
                             value
                             (format "~a" value))
                         (begin
                           (log-warning "Undefined variable: ~a" var-name)
                           (format "@{~a}" var-name)))))) ; Convert back to readable form

(define (mark-variable-substitutions args)
  "Mark @{variable} patterns for later substitution."
  (map mark-string-variables args))

(define (mark-string-variables str)
  "Mark @{variable} for later substitution, leave literal @ alone."
  (regexp-replace* #rx"@\\{([a-zA-Z][a-zA-Z0-9_.-]+)\\}"
                   str
                   (lambda (match var-name) (format "VAR_SUBST:~a" var-name))))

(define (mark-flag-substitutions flags)
  "Mark variable substitutions in flag values."
  (for/hash ([(k v) (in-hash flags)])
    (values k
            (if (string? v)
                (mark-string-variables v)
                v))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Scope Lifecycle Management
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (enter-local-scope! env)
  "Enter a new local scope, preserving the old one."
  ;; For simplicity, we just clear local scope
  ;; In a full implementation, we'd push/pop scope stacks
  (clear-scope! 'local env))

(define (exit-local-scope! env)
  "Exit the current local scope."
  (clear-scope! 'local env))

(define (with-local-scope env thunk)
  "Execute a thunk with a fresh local scope."
  (define old-local-vars (hash-ref env "__local_vars" (make-hash)))
  (dynamic-wind (lambda () (clear-scope! 'local env))
                thunk
                (lambda () (hash-set! env "__local_vars" old-local-vars))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Variable Type Conversion
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (coerce-variable-value value expected-type)
  "Coerce a variable value to the expected type."
  (case expected-type
    ['string
     (if (string? value)
         value
         (format "~a" value))]
    ['number
     (cond
       [(number? value) value]
       [(string? value) (string->number value)]
       [else 0])]
    ['boolean
     (cond
       [(boolean? value) value]
       [(string? value) (not (member value '("" "false" "0" "nil")))]
       [(number? value) (not (= value 0))]
       [else #f])]
    ['list
     (cond
       [(list? value) value]
       [(string? value) (list value)]
       [else (list value)])]
    [else value])) ; No coercion needed

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Debug and Introspection
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (dump-variable-scopes env)
  "Dump all variable scopes for debugging."
  (for ([scope SCOPE-HIERARCHY])
    (define scope-vars (hash-ref env (scope-variable-name scope) (make-hash)))
    (printf "~a scope: ~a\n"
            scope
            (if (hash-empty? scope-vars)
                "(empty)"
                (hash->list scope-vars)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit)

  (test-case "Variable scoping"
    (define env (make-hash))
    (initialize-variable-scopes! env)

    ;; Set variables in different scopes
    (set-variable-scoped! "local_var" "local_value" 'local env)
    (set-variable-scoped! "session_var" "session_value" 'session env)
    (set-variable-scoped! "global_var" "global_value" 'global env)

    ;; Test scope resolution
    (check-equal? (lookup-variable-scoped "local_var" 'local env) "local_value")
    (check-equal? (lookup-variable-scoped "session_var" 'local env) "session_value")
    (check-equal? (lookup-variable-scoped "global_var" 'local env) "global_value")

    ;; Test scope isolation
    (check-equal? (lookup-variable-scoped "local_var" 'session env) #f)
    (check-equal? (lookup-variable-scoped "session_var" 'global env) #f))

  (test-case "Variable substitution"
    (define env (make-hash))
    (initialize-variable-scopes! env)
    (set-variable-scoped! "name" "world" 'local env)
    (set-variable-scoped! "count" 42 'local env)

    (check-equal? (substitute-string-variables "Hello @{name}!" env) "Hello world!")
    (check-equal? (substitute-string-variables "Count: @{count}" env) "Count: 42")
    (check-equal? (substitute-string-variables "No vars here" env) "No vars here"))

  (test-case "Variable marking and substitution"
    (define marked (mark-string-variables "Hello @{name}!"))
    (check-equal? marked "Hello VAR_SUBST:name!")

    (define env (make-hash))
    (initialize-variable-scopes! env)
    (set-variable-scoped! "name" "world" 'local env)

    (check-equal? (substitute-string-variables marked env) "Hello world!"))

  (test-case "Scope management"
    (define env (make-hash))
    (initialize-variable-scopes! env)
    (set-variable-scoped! "test" "value" 'local env)

    (check-true (variable-exists? "test" 'local env))
    (clear-scope! 'local env)
    (check-false (variable-exists? "test" 'local env)))

  (test-case "Type coercion"
    (check-equal? (coerce-variable-value 42 'string) "42")
    (check-equal? (coerce-variable-value "123" 'number) 123)
    (check-equal? (coerce-variable-value "true" 'boolean) #t)
    (check-equal? (coerce-variable-value "" 'boolean) #f)))
