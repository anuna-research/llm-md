#lang racket

(require racket/contract
         racket/match
         "types.rkt"
         "environment.rkt"
         "../parser/ast.rkt")

;; Provide utilities with proper contracts
(provide
 with-profiling
 (contract-out
  ;; Error handling
  [with-error-handling (-> (-> any) any)]
  
  ;; Logging functions
  [debug-print (-> string? any/c ... void?)]
  [log-debug (-> string? any/c ... void?)]
  [log-info (-> string? any/c ... void?)]
  [log-error (-> string? any/c ... void?)]
  
  [pretty-print-ast (-> llm-md-file? void?)]
  [print-profile-report (-> void?)]
  ;; Debug and profile parameters
  [enable-debug-output? (parameter/c boolean?)]
  [enable-profiling? (parameter/c boolean?)]
  
  ;; Cache operations
  [clear-caches! (-> void?)]
  [with-clean-caches (-> (-> any) any)]
  
  ;; Memory management
  [cleanup-agent-states! (-> void?)]
  [touch-agent-state! (-> agent-state? void?)]
  
  ;; Environment utilities
  [make-scope (-> environment? environment?)]))

;; Logger setup
(define interpreter-logger
  (make-logger 'llm-md-interpreter (current-logger)))

;; Parameters for controlling behavior
(define enable-debug-output? (make-parameter #f))
(define enable-profiling? (make-parameter #f))

;; Logging functions
(define (log-debug fmt . args)
  (log-message interpreter-logger 'debug (apply format fmt args) #f))

(define (log-info fmt . args)
  (log-message interpreter-logger 'info (apply format fmt args) #f))

(define (log-error fmt . args)
  (log-message interpreter-logger 'error (apply format fmt args) #f))

;; Debug print function
(define (debug-print fmt . args)
  (when (enable-debug-output?)
    (apply printf fmt args)
    (flush-output)))

;; Error handling wrapper
(define (with-error-handling thunk)
  (with-handlers
      ([exn:fail? (λ (e)
                    (log-error "Interpretation error: ~a" (exn-message e))
                    (raise e))]
       [exn:break? (λ (e)
                     (log-info "Interpretation interrupted")
                     (raise e))])
    (thunk)))

;; Profiling support
(define execution-times (make-hash))

(define-syntax-rule (with-profiling name body ...)
  (if (enable-profiling?)
      (let ([start (current-inexact-milliseconds)])
        (begin0
          (begin body ...)
          (let ([end (current-inexact-milliseconds)])
            (hash-update! execution-times
                         'name
                         (λ (old) (cons (- end start) old))
                         '()))))
      (begin body ...)))

(define (print-profile-report)
  (when (enable-profiling?)
    (printf "\nProfile Report:\n")
    (for ([(name times) (in-hash execution-times)])
      (define times-list (if (empty? times) '(0) times))
      (define avg (/ (apply + times-list) (length times-list)))
      (define maxval (if (empty? times-list) 0 (apply max times-list)))
      (define minval (if (empty? times-list) 0 (apply min times-list)))
      (printf "~a:\n" name)
      (printf "  Calls: ~a\n" (length times-list))
      (printf "  Average: ~ams\n" (real->decimal-string avg 2))
      (printf "  Maximum: ~ams\n" (real->decimal-string maxval 2))
      (printf "  Minimum: ~ams\n" (real->decimal-string minval 2)))))

;; @function pretty-print-ast
;; @description Pretty prints an LLM-MD AST for debugging
;; @param ast The AST to print
(define (pretty-print-ast ast)
  (match ast
    [(? llm-md-file? f)
     (printf "LLM-MD File:\n")
     (for ([msg (llm-md-file-messages f)])
       (pretty-print-message msg 2))]
    [_ (printf "Invalid AST\n")]))

;; @function pretty-print-message
;; @description Pretty prints a message node
;; @param msg The message to print
;; @param indent The current indentation level
(define (pretty-print-message msg indent)
  (define indent-str (make-string indent #\space))
  (match msg
    [(? agent-message? m)
     (printf "~aAgent Message:\n" indent-str)
     (printf "~a  Chain:\n" indent-str)
     (pretty-print-chain (agent-message-agent-chain m) (+ indent 4))
     (printf "~a  Content:\n" indent-str)
     (for ([item (agent-message-content m)])
       (pretty-print-content item (+ indent 4)))]
    [(? context-message? m)
     (printf "~aContext Message:\n" indent-str)
     (pretty-print-hash (context-message-toml-data m) (+ indent 2))]))

;; @function pretty-print-chain
;; @description Pretty prints an agent chain
;; @param chain The chain to print
;; @param indent The current indentation level
(define (pretty-print-chain chain indent)
  (define indent-str (make-string indent #\space))
  (for ([element (agent-chain-elements chain)])
    (match element
      [(? agent-element? e)
       (let ([agent (agent-element-agent e)]
             [op (agent-element-operation e)]
             [label (agent-element-label e)])
         (printf "~aAgent: ~a\n" indent-str
                 (match agent
                   [(? agent? a)
                    (agent-id-name (agent-identifier a))]
                   [(? node-reference? r)
                    (format "@~a" (agent-id-name (node-reference-identifier r)))]
                   [_ "Unknown agent type"]))
         (when op
           (printf "~a  Operation: ~a\n" indent-str
                   (operation-type op)))
         (when label
           (printf "~a  Label: ~a\n" indent-str
                   (agent-label-name label))))])))

;; @function pretty-print-content
;; @description Pretty prints a content item
;; @param item The content item to print
;; @param indent The current indentation level
(define (pretty-print-content item indent)
  (define indent-str (make-string indent #\space))
  (match item
    [(? text-content? t)
     (printf "~aText: ~a\n" indent-str (text-content-text t))]
    [(? string-text? t)
     (printf "~aString: \"~a\"\n" indent-str (string-text-text t))]
    [(? link? l)
     (printf "~aLink: [~a](~a)~a\n"
             indent-str 
             (link-text l)
             (link-url l)
             (if (link-title l) 
                 (format " \"~a\"" (link-title l)) 
                 ""))]
    [(? image? i)
     (printf "~aImage: ![~a](~a)~a\n"
             indent-str 
             (image-alt-text i)
             (image-url i)
             (if (image-title i) 
                 (format " \"~a\"" (image-title i)) 
                 ""))]
    [(? llm-md-command? c)
     (printf "~aCommand~a:\n" 
             indent-str 
             (if (llm-md-command-force-modifier? c) " (forced)" ""))
     (pretty-print-command (llm-md-command-content c) (+ indent 2))]
    [(? comment? c)
     (printf "~aComment: ;; ~a\n" indent-str (comment-text c))]
    [(? escaped-text? e)
     (printf "~aEscaped: ```~a```\n" indent-str (escaped-text-text e))]
    [(? newline-content?)
     (printf "~a<newline>\n" indent-str)]
    [_ (printf "~aUnknown content type: ~a\n" indent-str item)]))

;; @function pretty-print-command
;; @description Pretty prints a command
;; @param cmd The command to print
;; @param indent The current indentation level
(define (pretty-print-command cmd indent)
  (define indent-str (make-string indent #\space))
  (match cmd
    [(? shell-command? s)
     (printf "~aShell~a: ~a\n"
             indent-str
             (if (shell-command-shell s) 
                 (format " (~a)" (shell-command-shell s)) 
                 "")
             (shell-command-command s))]
    [(? variable-operation? v)
     (printf "~aVariable Operation: ~a = ~a\n"
             indent-str 
             (variable-operation-name v)
             (variable-operation-value v))]
    [(? assignment? a)
     (printf "~aAssignment: ~a ~a ~a\n"
             indent-str
             (variable-name (assignment-variable a))
             (assignment-operator a)
             (assignment-value a))]
    [(? return-statement? r)
     (printf "~aReturn: ~a\n" 
             indent-str 
             (return-statement-expression r))]
    [(? break-statement?)
     (printf "~aBreak\n" indent-str)]
    [(? continue-statement?)
     (printf "~aContinue\n" indent-str)]
    [(? pending-response?)
     (printf "~aPending Response\n" indent-str)]
    [(? variable? v)
     (printf "~aVariable Reference: ~a\n" 
             indent-str 
             (variable-name v))]
    [(? text-content? t)
     (printf "~aText: ~a\n" 
             indent-str 
             (text-content-text t))]
    [_ (printf "~aUnknown command type: ~a\n" indent-str cmd)]))

;; @function pretty-print-hash
;; @description Pretty prints a hash table
;; @param hash The hash table to print
;; @param indent The current indentation level
(define (pretty-print-hash hash indent)
  (define indent-str (make-string indent #\space))
  (for ([(key value) (in-hash hash)])
    (printf "~a~a: " indent-str key)
    (match value
      [(? hash?) 
       (printf "\n")
       (pretty-print-hash value (+ indent 2))]
      [(? list?) 
       (printf "\n")
       (for ([item value])
         (printf "~a  - ~a\n" indent-str item))]
      [_ (printf "~a\n" value)])))

;; Cache management
(define variable-cache (make-hash))
(define expression-cache (make-hash))

(define (clear-caches!)
  (hash-clear! variable-cache)
  (hash-clear! expression-cache))

(define (with-clean-caches thunk)
  (dynamic-wind
    clear-caches!
    thunk
    clear-caches!))

;; Memory management
(define agent-states (make-hash))

(define (cleanup-agent-states!)
  (let ([current-time (current-seconds)])
    (for ([(id state) (in-hash agent-states)])
      (when (> (- current-time (agent-state-last-access state)) 3600)
        (hash-remove! agent-states id)))))

(define (touch-agent-state! state)
  (set-agent-state-last-access! state (current-seconds)))

;; Environment utilities
(define (make-scope parent-env)
  (make-environment parent-env))

;; Unit tests
(module+ test
  (require rackunit)
  
  (test-case "Logging Functions"
    (check-not-exn
     (λ () (log-debug "Test debug message")))
    (check-not-exn
     (λ () (log-info "Test info message")))
    (check-not-exn
     (λ () (log-error "Test error message"))))
  
  (test-case "Error Handling"
    (check-exn
     exn:fail?
     (λ () (with-error-handling
             (λ () (error "Test error")))))
    
    (check-not-exn
     (λ () (with-error-handling
             (λ () 42)))))
  
  (test-case "Profiling"
    (parameterize ([enable-profiling? #t])
      (with-profiling test
        (sleep 0.1))
      (check-not-exn
       (λ () (print-profile-report)))))
  
  (test-case "Cache Management"
    (clear-caches!)
    (check-equal? (hash-count variable-cache) 0)
    (check-equal? (hash-count expression-cache) 0)
    
    (check-not-exn
     (λ () (with-clean-caches
             (λ () (void))))))
  
  (test-case "Memory Management"
    (define test-state (agent-state "test" (make-hash) '() 0))
    (check-not-exn
     (λ () (touch-agent-state! test-state)))
    (check-not-exn
     (λ () (cleanup-agent-states!)))))
