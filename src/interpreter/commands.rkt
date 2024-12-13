#lang racket

(require racket/contract
         racket/match
         "types.rkt"
         "environment.rkt"
         "context.rkt"
         "utils.rkt"
         "../parser/ast.rkt")

(provide
 (contract-out
  [interpret-command (-> any/c boolean? environment? any/c)]
  [interpret-expression (-> any/c environment? any/c)]
  [convert-to-number (-> any/c number?)]))

;; @function interpret-command
;; @description Interprets an LLM-MD command
;; @param cmd The command to interpret
;; @param force? Whether to force execution of shell commands
;; @param env The current environment
;; @return The result of command execution
(define (interpret-command cmd force? env)
  (match cmd
    [(? shell-command? sc)
     (when force?
       (if (shell-command-shell sc)
           (system* (shell-command-shell sc) 
                   (shell-command-command sc))
           (system (shell-command-command sc))))]
    
    [(? variable-operation? vo)
     (define name (variable-operation-name vo))
     (define value (variable-operation-value vo))
     (define evaluated-value (interpret-expression value env))
     (set-variable! name evaluated-value env)
     evaluated-value]
    
    [(? assignment? a)
     (define var (assignment-variable a))
     (define var-name (variable-name var))
     (define value (assignment-value a))
     (define evaluated-value (interpret-expression value env))
     (set-variable! var-name evaluated-value env)
     evaluated-value]
    
    [(? return-statement? rs)
     (interpret-expression (return-statement-expression rs) env)]
    
    [(? break-statement?) 'break]
    [(? continue-statement?) 'continue]
    [(? pending-response?) 'pending]
    
    [(? variable? v)
     (define name (variable-name v))
     (or (lookup-variable name env)
         (error 'interpret-command "Undefined variable: ~a" name))]
    
    [(? text-content? tc)
     (define text (text-content-text tc))
     (define trimmed (string-trim text))
     (or (string->number trimmed)
         trimmed)]
    
    [_ (error 'interpret-command "Invalid command: ~a" cmd)]))

;; @function interpret-expression
;; @description Interprets an expression in the LLM-MD language
;; @param expr The expression to interpret
;; @param env The current environment
;; @return The evaluated expression result
(define (interpret-expression expr env)
  (match expr
    [(? variable? v)
     (define name (variable-name v))
     (or (lookup-variable name env)
         (error 'interpret-expression "Undefined variable: ~a" name))]
    
    [(? text-content? tc)
     (define text (text-content-text tc))
     (define trimmed (string-trim text))
     (or (string->number trimmed)
         text)]
    
    [(? pending-response?) 'pending]
    
    [(? llm-md-command? cmd)
     (interpret-command (llm-md-command-content cmd)
                       (llm-md-command-force-modifier? cmd)
                       env)]
    
    [(? number?) expr]
    [(? string?) expr]
    [(? boolean?) expr]
    
    [_ (error 'interpret-expression "Invalid expression: ~a" expr)]))

;; @function variable-name
;; @description Extracts the name from a variable structure
;; @param var The variable structure
;; @return The variable name as a string
(define (variable-name var)
  (match var
    [(? variable? v) (variable-name v)]
    [_ (error 'variable-name "Invalid variable structure: ~a" var)]))

;; @function convert-to-number
;; @description Safely converts a value to a number
;; @param val The value to convert
;; @return The converted number
(define (convert-to-number val)
  (define (try-convert v)
    (cond
      [(number? v) v]
      [(string? v)
       (define n (string->number (string-trim v)))
       (unless n
         (raise-argument-error 'convert-to-number 
                             "string representing a number"
                             v))
       n]
      [(text-content? v)
       (try-convert (text-content-text v))]
      [else
       (raise-argument-error 'convert-to-number 
                           "value convertible to number"
                           v)]))
  
  (with-handlers
      ([exn:fail? (λ (e)
                    (error 'convert-to-number
                           "Cannot convert to number: ~a" val))])
    (try-convert val)))

(module+ test
  (require rackunit)

  (test-case "Command Interpretation"
    (define env (make-environment))
    
    (check-equal? 
     (interpret-command 
      (variable-operation "x" (text-content "42")) 
      #f 
      env)
     42)
    
    (check-equal?
     (interpret-command (break-statement) #f env)
     'break)
    
    (check-equal?
     (interpret-command (continue-statement) #f env)
     'continue)
    
    (check-equal?
     (interpret-command (pending-response) #f env)
     'pending)
    
    (check-exn
     exn:fail?
     (λ () (interpret-command (variable "undefined") #f env))))

  (test-case "Expression Interpretation"
    (define env (make-environment))
    (set-variable! "x" 42 env)
    
    (check-equal?
     (interpret-expression (variable "x") env)
     42)
    
    (check-equal?
     (interpret-expression (text-content "42") env)
     42)
    
    (check-equal?
     (interpret-expression (text-content "hello") env)
     "hello")
    
    (check-exn
     exn:fail?
     (λ () (interpret-expression (variable "undefined") env))))

  (test-case "Number Conversion"
    (check-equal? (convert-to-number 42) 42)
    (check-equal? (convert-to-number "42") 42)
    (check-equal? (convert-to-number (text-content "42")) 42)
    
    (check-exn
     exn:fail?
     (λ () (convert-to-number "not a number")))
    
    (check-exn
     exn:fail?
     (λ () (convert-to-number #f)))))
