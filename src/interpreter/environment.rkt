#lang racket

(require racket/contract
         "types.rkt")

(provide
 (contract-out
  [make-environment (->* () ((or/c environment? #f)) environment?)]
  [lookup-variable (-> string? environment? any/c)]
  [set-variable! (-> string? any/c environment? void?)]
  [extend-environment (-> (listof string?) (listof any/c) environment? environment?)]
  [define-variable! (-> string? any/c environment? void?)]
  [find-defining-environment (-> string? environment? (or/c environment? #f))]))

;; @function make-environment
;; @description Creates a new environment with optional parent
;; @param parent Optional parent environment
;; @return A new environment instance
(define (make-environment [parent #f])
  (environment (make-hash) parent))

;; @function lookup-variable
;; @description Looks up a variable in the environment chain
;; @param name The variable name to look up
;; @param env The environment to start searching from
;; @return The variable's value or #f if not found
(define (lookup-variable name env)
  (printf "lookup-variable called with name: ~a\n" name)
  (printf "Current environment bindings: ~a\n" (hash->list (environment-bindings env)))
  (define result
    (cond
      [(hash-ref (environment-bindings env) name #f) => values]
      [(environment-parent env) 
       (lookup-variable name (environment-parent env))]
      [else #f]))
  (printf "lookup-variable result for ~a: ~a\n" name result)
  result)

;; @function find-defining-environment
;; @description Finds the environment where a variable is defined
;; @param name The variable name to look up
;; @param env The environment to start searching from
;; @return The environment where the variable is defined or #f if not found
(define (find-defining-environment name env)
  (cond
    [(hash-ref (environment-bindings env) name #f) env]
    [(environment-parent env) (find-defining-environment name (environment-parent env))]
    [else #f]))

;; @function set-variable!
;; @description Sets a variable's value in the current environment
;; @param name The variable name
;; @param value The value to set
;; @param env The target environment
(define (set-variable! name value env)
  (hash-set! (environment-bindings env) name value))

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
      (set-variable! var val new-env))
    new-env))

;; @function define-variable!
;; @description Defines a new variable in the current environment
;; @param var The variable name
;; @param val The initial value
;; @param env The target environment
(define (define-variable! var val env)
  (unless (string? var)
    (error 'define-variable! "Variable name must be a string: ~v" var))
  (set-variable! var val env))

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
    (define extended-env 
      (extend-environment 
       '("x" "y") 
       '(1 2) 
       base-env))
    
    (check-equal? (lookup-variable "x" extended-env) 1)
    (check-equal? (lookup-variable "y" extended-env) 2)
    
    (check-exn 
     exn:fail? 
     (λ () (extend-environment '("a" "b") '(1) base-env))))

  (test-case "Variable Definition and Lookup"
    (define env (make-environment))
    (define-variable! "x" 42 env)
    (check-equal? (lookup-variable "x" env) 42)
    
    (check-exn
     exn:fail?
     (λ () (define-variable! 'not-a-string 42 env)))
    
    (define parent-env (make-environment))
    (define child-env (make-environment parent-env))
    (define-variable! "y" 100 parent-env)
    (check-equal? (lookup-variable "y" child-env) 100)
    (check-equal? (find-defining-environment "y" child-env) parent-env))

  (test-case "Environment Predicates and Accessors"
    (define env (make-environment))
    (check-true (environment? env))
    (check-false (environment? 42))
    (check-true (hash? (environment-bindings env)))
    (check-false (environment-parent env))
    
    (define child-env (make-environment env))
    (check-eq? (environment-parent child-env) env)))
