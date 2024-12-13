#lang racket

;; @title LLM-MD Interpreter
;; @description An interpreter for the LLM-MD language that processes abstract syntax trees
;; and executes commands, manages variables, and handles agent interactions.

(require "types.rkt"
         "environment.rkt"
         "context.rkt"
         "agents.rkt"
         "commands.rkt"
         "utils.rkt"
         "../parser/ast.rkt"
         "../parser/parser.rkt"
         racket/contract
         racket/match)

(provide
 (all-defined-out)
 with-profiling
 (contract-out
  ;; Main interface functions
  [interpret-file (->* (path-string?)
                       (#:debug? boolean?
                        #:profile? boolean?)
                       any/c)]
  [interpret-string (->* (string?)
                         (#:debug? boolean?
                          #:profile? boolean?)
                         any/c)]))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Interpreter Main Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function interpret-llm-md
;; @description Main interpreter function for LLM-MD files
;; @param ast The AST of the LLM-MD file
;; @return The result of interpretation
(define (interpret-llm-md ast)
  (define global-env (make-environment))
  (for/list ([msg (llm-md-file-messages ast)])
    (interpret-message msg global-env)))

;; @function interpret-message
;; @description Interprets a single message in the LLM-MD file
;; @param msg The message to interpret
;; @param env The current environment
;; @return The result of message interpretation
(define (interpret-message msg [env (make-environment)])
  (match msg
    [(agent-message chain content)
     (let ([agent-result (interpret-agent-chain chain env)])
       (for/list ([item content])
         (interpret-content-item item env)))]
    [(context-message text)
     (interpret-content-item text env)]))

;; @function interpret-content-item
;; @description Interprets a content item in a message
;; @param item The content item to interpret
;; @param env The current environment
;; @return The interpreted content
(define (interpret-content-item item env)
  (match item
    [(text-content text) text]
    [(string-text text) text]
    [(link text url title)
     `(link (@ (text ,text) (url ,url) ,@(if title `((title ,title)) '())))]
    [(image alt url title)
     `(image (@ (alt ,alt) (url ,url) ,@(if title `((title ,title)) '())))]
    [(llm-md-command force? content)
     (interpret-command content force? env)]
    [(comment text) (void)]  ; Comments are ignored during interpretation
    [(escaped-text text) text]
    [(newline-content) "\n"]
    [(? pair?) (map (λ (x) (interpret-content-item x env)) item)]
    [_ (error 'interpret-content-item "Invalid content item")]))


;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Additional Helper Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Utility function to convert values to strings
(define (->string v)
  (cond
    [(string? v) v]
    [(number? v) (number->string v)]
    [(text-content? v) (text-content-text v)]
    [else (format "~a" v)]))

;; Execute a sequence of content items
(define (execute-sequence items env)
  (for/list ([item items])
    (interpret-content-item item env)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Main Interface Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (interpret-file path
                        #:debug? [debug? #f]
                        #:profile? [profile? #f])
  (parameterize ([enable-debug-output? debug?]
                 [enable-profiling? profile?])
    (with-profiling 'total-interpretation
      (let ([ast (with-input-from-file path
                   (λ () (parse-llm-md (current-input-port))))])
        (debug-print "Parsed AST:\n")
        (when debug?
          (pretty-print-ast ast))
        (define result (interpret-llm-md ast))
        (when profile?
          (print-profile-report))
        result))))

;; @function interpret-string 
;; @description Interprets an LLM-MD string
;; @param str The input string to interpret
;; @param debug? Optional flag to enable debug output 
;; @param profile? Optional flag to enable profiling
;; @return The result of interpretation
(define (interpret-string str #:debug? [debug? #f] #:profile? [profile? #f])
  (parameterize ([enable-debug-output? debug?]
                 [enable-profiling? profile?])
    (with-profiling 'total-interpretation
      (with-error-handling
       (λ ()
         (let-values ([(ast start-pos end-pos)
                       (with-input-from-string str
                         (λ () (parse-llm-md (current-input-port))))])
           (debug-print "Parsed AST:\n")
           (when debug?
             (pretty-print-ast ast))
           
           ;; Get just the interpretation result
           (define result (interpret-llm-md ast))
           
           (when profile?
             (print-profile-report))
           
           ;; Return only the result value
           result))))))
