#lang racket
(require racket/contract
         racket/match
         "types.rkt"
         "environment.rkt"
         "context.rkt"
         "utils.rkt") ; Assuming error handling and logging are in utils.rkt

(provide (all-defined-out)
         (contract-out
          [interpret-command (-> any/c boolean? environment? any/c)]
          [interpret-expression (-> any/c environment? any/c)]
          [variable-name (-> any/c string?)]
          [convert-to-number (-> any/c number?)]))

;; @function interpret-command
;; @description Interprets an LLM-MD command with improved type handling
(define (interpret-command cmd force? env)
  (match cmd
    [(shell-command shell command)
     (when force?
       (system (if shell
                   `(shell (@ (type ,shell) (command ,command)))
                   `(shell (@ (command ,command))))))]
    [(variable-operation name value)
     (let ([evaluated-value (interpret-expression value env)])
       ;; Try to convert string numbers to actual numbers when setting variables
       (set-variable! name evaluated-value env)
       evaluated-value)]
    [(assignment var op value)
     (let ([evaluated-value (interpret-expression value env)])
       (set-variable! (variable-name var) evaluated-value env)
       evaluated-value)]
    [(return-statement expr)
     (interpret-expression expr env)]
    [(break-statement) 'break]
    [(continue-statement) 'continue]
    [(pending-response) 'pending]
    [(variable name) (lookup-variable name env)]
    [(text-content text)
     ;; Try to convert string numbers to actual numbers in text content
     (let ([num (string->number (string-trim text))])
       (if num
           num
           (string-trim text)))]))

;; @function interpret-expression
;; @description Interprets an expression in the LLM-MD language with improved type handling
(define (interpret-expression expr env)
  (match expr
    [(variable name)
     (lookup-variable name env)]
    [(text-content text)
     ;; Only trim for number conversion attempt
     (let ([num (string->number (string-trim text))])
       (if num
           num
           text))]  ; Return original text without trimming
    [(pending-response) 'pending]
    [(llm-md-command force? content)
     (interpret-command content force? env)]
    [_ expr]))

;; @function variable-name
;; @description Extracts the name from a variable structure
(define (variable-name var)
  (match var
    [(variable name) name]
    [_ (error 'variable-name "Invalid variable")]))

;; @function convert-to-number
;; @description Safely converts a value to a number with proper type checking
(define (convert-to-number val)
  (cond
    [(number? val) val]
    [(string? val) 
     (define trimmed (string-trim val))
     (define num (string->number trimmed))
     (if num 
         num
         (raise-argument-error 'convert-to-number 
                "string representing a number"
                val))]
    [(text-content? val)
     (convert-to-number (text-content-text val))]
    [else (raise-argument-error 'convert-to-number 
                "value convertible to number"
                val)]))
