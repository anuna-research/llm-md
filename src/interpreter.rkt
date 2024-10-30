#lang racket

(require "ast.rkt"
         racket/contract
         racket/match)

(provide
 (contract-out
  [interpret-llm-md (-> llm-md-file? any/c)]
  [interpret-message (-> message? any/c)]
  [interpret-agent-chain (-> agent-chain? any/c)]))

;; Environment to store variables and their values
(struct environment
  ([bindings (hash/c string? any/c)]
   [parent (or/c environment? #f)])
  #:mutable
  #:transparent)

;; Create a new empty environment
(define (make-environment [parent #f])
  (environment (make-hash) parent))

;; Look up a variable in the environment
(define (lookup-variable name env)
  (cond
    [(hash-ref (environment-bindings env) name #f) => values]
    [(environment-parent env) (lookup-variable name (environment-parent env))]
    [else #f]))

;; Set a variable in the environment
(define (set-variable! name value env)
  (hash-set! (environment-bindings env) name value))

;; Main interpreter function
(define (interpret-llm-md ast)
  (define global-env (make-environment))
  (for ([msg (llm-md-file-messages ast)])
    (interpret-message msg global-env)))

;; Interpret a single message
(define (interpret-message msg [env (make-environment)])
  (match msg
    [(agent-message chain content)
     (let ([agent-result (interpret-agent-chain chain env)])
       (for ([item content])
         (interpret-content-item item env))
       agent-result)]
    [(context-message text)
     (interpret-content-item text env)]))

;; Interpret an agent chain
(define (interpret-agent-chain chain [env (make-environment)])
  (for/list ([element (agent-chain-elements chain)])
    (interpret-agent-element element env)))

;; Interpret an agent element
(define (interpret-agent-element element env)
  (match element
    [(agent-element agent operation label)
     (let ([agent-result (interpret-agent agent env)])
       (when operation
         (interpret-operation operation env))
       (when label
         (interpret-label label env))
       agent-result)]))

;; Interpret an agent
(define (interpret-agent agent env)
  (match agent
    [(agent id) (agent-id-name id)]
    [(node-reference id) (lookup-variable (agent-id-name id) env)]
    [_ (error 'interpret-agent "Invalid agent type")]))

;; Interpret an operation
(define (interpret-operation op env)
  (match op
    [(operation 'fan-out) 'fan-out]
    [(operation 'sequential) 'sequential]
    [(operation 'fan-in) 'fan-in]))

;; Interpret content items
(define (interpret-content-item item env)
  (match item
    [(text-content text) text]
    [(string-text text) text]
    [(link text url title) (list 'link text url title)]
    [(image alt url title) (list 'image alt url title)]
    [(llm-md-command force? content)
     (interpret-command content force? env)]
    [(comment text) (void)]  ; Comments are ignored during interpretation
    [(escaped-text text) text]
    [(newline-content) "\n"]
    [(? pair?) (map (λ (x) (interpret-content-item x env)) item)]
    [_ (error 'interpret-content-item "Invalid content item")]))

;; Interpret commands
(define (interpret-command cmd force? env)
  (match cmd
    [(shell-command shell command)
     (when force?
       (system (if shell
                   (format "~a ~a" shell command)
                   command)))]
    [(variable-operation name value)
     (set-variable! name (interpret-expression value env) env)]
    [(assignment var op value)
     (set-variable! (variable-name var)
                    (interpret-expression value env)
                    env)]
    [(return-statement expr)
     (interpret-expression expr env)]
    [(break-statement) 'break]
    [(continue-statement) 'continue]
    [(pending-response) 'pending]
    [(variable name) (lookup-variable name env)]
    [(text-content text) text]))

;; Interpret expressions
(define (interpret-expression expr env)
  (match expr
    [(arithmetic-expression left op right)
     (define left-val (interpret-expression left env))
     (define right-val (interpret-expression right env))
     (apply-operator op left-val right-val)]
    [(variable name)
     (lookup-variable name env)]
    [(text-content text)
     (string->number text)]
    [(pending-response) 'pending]
    [(llm-md-command force? content)
     (interpret-command content force? env)]
    [_ expr]))

;; Apply arithmetic operators
(define (apply-operator op left right)
  (define op-func
    (match op
      ["+" +]
      ["-" -]
      ["*" *]
      ["/" /]
      [_ (error 'apply-operator "Unknown operator")]))
  (op-func left right))

;; Helper functions for variable handling
(define (variable-name var)
  (match var
    [(variable name) name]
    [_ (error 'variable-name "Invalid variable")]))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit)

  (test-case "Basic Message Interpretation"
             (define basic-msg
               (agent-message
                (agent-chain
                 (list (agent-element (agent (agent-id "User")) #f #f)))
                (list (text-content "Hello"))))

             (check-not-exn
              (λ () (interpret-message basic-msg))))

  (test-case "Variable Operations"
             (define env (make-environment))
             (define var-op
               (variable-operation "x" (text-content "42")))

             (check-not-exn
              (λ () (interpret-command var-op #f env)))
             (check-equal? (lookup-variable "x" env) 42))

  (test-case "Arithmetic Expressions"
             (define env (make-environment))
             (define expr
               (arithmetic-expression
                (text-content "10")
                "+"
                (text-content "5")))

             (check-equal? (interpret-expression expr env) 15)

             (define complex-expr
               (arithmetic-expression
                (arithmetic-expression
                 (text-content "10")
                 "*"
                 (text-content "2"))
                "+"
                (text-content "5")))

             (check-equal? (interpret-expression complex-expr env) 25))

  (test-case "Command Interpretation"
             (define env (make-environment))

             (define cmd
               (llm-md-command
                #f
                (variable-operation "result"
                                    (arithmetic-expression
                                     (text-content "10")
                                     "+"
                                     (text-content "5")))))

             (check-not-exn
              (λ () (interpret-content-item cmd env)))
             (check-equal? (lookup-variable "result" env) 15))

  (test-case "Agent Chain Interpretation"
             (define chain
               (agent-chain
                (list
                 (agent-element (agent (agent-id "User")) (operation 'sequential) #f)
                 (agent-element (agent (agent-id "Assistant")) #f #f))))

             (check-equal?
              (interpret-agent-chain chain)
              (list "User" "Assistant")))

  (test-case "Environment Nesting"
             (define parent-env (make-environment))
             (define child-env (make-environment parent-env))

             (set-variable! "x" 42 parent-env)
             (check-equal? (lookup-variable "x" child-env) 42)

             (set-variable! "y" 100 child-env)
             (check-equal? (lookup-variable "y" child-env) 100)
             (check-false (lookup-variable "y" parent-env))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Additional Helper Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Create a new scope with the given parent environment
(define (make-scope parent-env)
  (make-environment parent-env))

;; Execute a sequence of content items in order
(define (execute-sequence items env)
  (for/list ([item items])
    (interpret-content-item item env)))

;; Handle parallel execution for fan-out operations
(define (execute-parallel items env)
  ;; In a real implementation, this might use threads or async operations
  (map (λ (item) (interpret-content-item item env)) items))

;; Format output for different content types
(define (format-output content)
  (match content
    [(text-content text) text]
    [(link text url title)
     (format "~a [~a](~a)"
             text
             (or title text)
             url)]
    [(image alt url title)
     (format "![~a](~a)~a"
             alt
             url
             (if title (format " \"~a\"" title) ""))]
    [_ (format "~a" content)]))

;; Error handling wrapper (continued)
(define (with-error-handling thunk)
  (with-handlers
      ([exn:fail? (λ (e)
                    (log-error "Interpretation error: ~a" (exn-message e))
                    (raise e))]
       [exn:break? (λ (e)
                     (log-info "Interpretation interrupted")
                     (raise e))])
    (thunk)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Logging and Debugging Support
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define interpreter-logger
  (make-logger 'llm-md-interpreter (current-logger)))

(define (log-debug msg . args)
  (log-message interpreter-logger 'debug msg #f args))

(define (log-info msg . args)
  (log-message interpreter-logger 'info msg #f args))

(define (log-error msg . args)
  (log-message interpreter-logger 'error msg #f args))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Extended Interpreter Features
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Handle agent state management
(struct agent-state
  ([id string?]
   [context hash?]
   [history list?])
  #:mutable
  #:transparent)

(define (make-agent-state id)
  (agent-state id (make-hash) '()))

(define agent-states (make-hash))

;; Get or create agent state
(define (get-agent-state agent-id)
  (hash-ref! agent-states agent-id
             (λ () (make-agent-state agent-id))))

;; Update agent context
(define (update-agent-context! agent-id key value)
  (define state (get-agent-state agent-id))
  (hash-set! (agent-state-context state) key value))

;; Add to agent history
(define (add-to-agent-history! agent-id entry)
  (define state (get-agent-state agent-id))
  (set-agent-state-history!
   state
   (cons entry (agent-state-history state))))

;; Enhanced agent interpretation with state management
(define (interpret-agent-with-state agent env)
  (match agent
    [(agent id)
     (define agent-id (agent-id-name id))
     (define state (get-agent-state agent-id))
     (log-debug "Interpreting agent: ~a" agent-id)
     (add-to-agent-history! agent-id 'activated)
     agent-id]
    [(node-reference id)
     (lookup-variable (agent-id-name id) env)]
    [_ (error 'interpret-agent "Invalid agent type")]))

;; Command execution with hooks
(define-syntax-rule (with-command-hooks body ...)
  (dynamic-wind
   (λ () (log-debug "Starting command execution"))
   (λ () body ...)
   (λ () (log-debug "Finished command execution"))))

;; Enhanced command interpreter with hooks (continued)
(define (interpret-command-with-hooks cmd force? env)
  (with-command-hooks
      (with-error-handling
          (λ ()
            (match cmd
              [(shell-command shell command)
               (log-info "Executing shell command: ~a" command)
               (when force?
                 (define result
                   (with-output-to-string
                     (λ ()
                       (system (if shell
                                   (format "~a ~a" shell command)
                                   command)))))
                 (log-debug "Shell command result: ~a" result)
                 result)]

              [(variable-operation name value)
               (log-debug "Variable operation: ~a = ~a" name value)
               (define evaluated-value (interpret-expression value env))
               (set-variable! name evaluated-value env)
               evaluated-value]

              [(assignment var op value)
               (log-debug "Assignment: ~a ~a ~a"
                          (variable-name var) op value)
               (define evaluated-value (interpret-expression value env))
               (set-variable! (variable-name var) evaluated-value env)
               evaluated-value]

              [(return-statement expr)
               (log-debug "Return statement with expression: ~a" expr)
               (interpret-expression expr env)]

              [(break-statement)
               (log-debug "Break statement")
               'break]

              [(continue-statement)
               (log-debug "Continue statement")
               'continue]

              [(pending-response)
               (log-debug "Pending response")
               'pending]

              [(variable name)
               (log-debug "Variable reference: ~a" name)
               (lookup-variable name env)]

              [(text-content text)
               (log-debug "Text content: ~a" text)
               text])))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Flow Control and Execution Context
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Execution context to track the current state
(struct execution-context
  ([current-agent string?]
   [flow-type symbol?]
   [parent-context (or/c execution-context? #f)]
   [variables environment?])
  #:mutable
  #:transparent)

(define (make-execution-context agent-id [parent #f])
  (execution-context
   agent-id
   'sequential
   parent
   (make-environment
    (and parent (execution-context-variables parent)))))

;; Flow control handlers
(define (handle-fan-out chain context)
  (log-debug "Handling fan-out operation")
  (define results
    (for/list ([element (agent-chain-elements chain)])
      (define new-context
        (make-execution-context
         (agent-element-agent element)
         context))
      (set-execution-context-flow-type! new-context 'fan-out)
      (interpret-agent-element element
                               (execution-context-variables new-context))))
  (log-debug "Fan-out results: ~a" results)
  results)

(define (handle-fan-in chain context)
  (log-debug "Handling fan-in operation")
  (define results
    (for/list ([element (agent-chain-elements chain)])
      (define new-context
        (make-execution-context
         (agent-element-agent element)
         context))
      (set-execution-context-flow-type! new-context 'fan-in)
      (interpret-agent-element element
                               (execution-context-variables new-context))))
  (log-debug "Fan-in results: ~a" results)
  (combine-fan-in-results results))

(define (handle-sequential chain context)
  (log-debug "Handling sequential operation")
  (for/fold ([result '()]
             #:result (begin
                        (log-debug "Sequential execution complete")
                        result))
            ([element (agent-chain-elements chain)])
    (define new-context
      (make-execution-context
       (agent-element-agent element)
       context))
    (set-execution-context-flow-type! new-context 'sequential)
    (interpret-agent-element element
                             (execution-context-variables new-context))))

;; Helper function to combine fan-in results
(define (combine-fan-in-results results)
  (cond
    [(empty? results) '()]
    [(= (length results) 1) (first results)]
    [else
     (define combined
       (string-join
        (filter string? (flatten results))
        "\n"))
     (log-debug "Combined fan-in results: ~a" combined)
     combined]))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Enhanced Interpreter with Context
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (interpret-llm-md-with-context ast)
  (define global-context (make-execution-context "global"))
  (log-info "Starting interpretation of LLM-MD file")
  (with-error-handling
      (λ ()
        (for/list ([msg (llm-md-file-messages ast)])
          (interpret-message-with-context msg global-context)))))

(define (interpret-message-with-context msg context)
  (match msg
    [(agent-message chain content)
     (log-debug "Interpreting agent message")
     (define chain-result
       (interpret-agent-chain-with-context chain context))
     (define content-result
       (for/list ([item content])
         (interpret-content-item-with-context item context)))
     (list chain-result content-result)]
    [(context-message text)
     (log-debug "Interpreting context message")
     (interpret-content-item-with-context text context)]))

(define (interpret-agent-chain-with-context chain context)
  (match (agent-chain-elements chain)
    [(list element)
     (interpret-agent-element-with-context element context)]
    [(list elements ...)
     (case (execution-context-flow-type context)
       [(fan-out) (handle-fan-out chain context)]
       [(fan-in) (handle-fan-in chain context)]
       [else (handle-sequential chain context)])]))

(define (interpret-content-item-with-context item context)
  (parameterize ([current-execution-context context])
    (interpret-content-item item (execution-context-variables context))))


;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Parameter for Current Execution Context
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define current-execution-context
  (make-parameter #f))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Additional Test Cases
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (test-case "Execution Context"
             (define context (make-execution-context "test-agent"))
             (check-equal? (execution-context-current-agent context) "test-agent")
             (check-equal? (execution-context-flow-type context) 'sequential))

  (test-case "Fan-out Operation"
             (define chain
               (agent-chain
                (list
                 (agent-element (agent (agent-id "Agent1")) (operation 'fan-out) #f)
                 (agent-element (agent (agent-id "Agent2")) #f #f)
                 (agent-element (agent (agent-id "Agent3")) #f #f))))

             (define context (make-execution-context "test"))
             (set-execution-context-flow-type! context 'fan-out)

             (define results (handle-fan-out chain context))
             (check-equal? (length results) 3))

  (test-case "Fan-in Operation"
             (define chain
               (agent-chain
                (list
                 (agent-element (agent (agent-id "Agent1")) (operation 'fan-in) #f)
                 (agent-element (agent (agent-id "Agent2")) #f #f))))

             (define context (make-execution-context "test"))
             (set-execution-context-flow-type! context 'fan-in)

             (check-not-exn
              (λ () (handle-fan-in chain context))))

  (test-case "Sequential Operation"
             (define chain
               (agent-chain
                (list
                 (agent-element (agent (agent-id "Agent1")) (operation 'sequential) #f)
                 (agent-element (agent (agent-id "Agent2")) #f #f))))

             (define context (make-execution-context "test"))
             (check-not-exn
              (λ () (handle-sequential chain context))))

  (test-case "Command Hooks"
             (define env (make-environment))
             (define cmd
               (shell-command #f "echo test"))

             (check-not-exn
              (λ () (interpret-command-with-hooks cmd #t env))))

  (test-case "Error Handling"
             (check-exn
              exn:fail?
              (λ ()
                (interpret-expression
                 (arithmetic-expression
                  (text-content "not-a-number")
                  "+"
                  (text-content "5"))
                 (make-environment)))))

  (test-case "Variable Scoping"
             (define parent-context (make-execution-context "parent"))
             (define child-context (make-execution-context "child" parent-context))

             (set-variable! "x" 42 (execution-context-variables parent-context))
             (check-equal?
              (lookup-variable "x" (execution-context-variables child-context))
              42)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Utility Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Pretty printing for debug output
(define (pretty-print-ast ast)
  (match ast
    [(llm-md-file messages)
     (printf "LLM-MD File:\n")
     (for ([msg messages])
       (pretty-print-message msg 2))]
    [_ (printf "Invalid AST\n")]))

(define (pretty-print-message msg indent)
  (define indent-str (make-string indent #\space))
  (match msg
    [(agent-message chain content)
     (printf "~aAgent Message:\n" indent-str)
     (printf "~a  Chain:\n" indent-str)
     (pretty-print-chain chain (+ indent 4))
     (printf "~a  Content:\n" indent-str)
     (for ([item content])
       (pretty-print-content item (+ indent 4)))]
    [(context-message text)
     (printf "~aContext Message: ~a\n" indent-str text)]))

(define (pretty-print-chain chain indent)
  (define indent-str (make-string indent #\space))
  (for ([element (agent-chain-elements chain)])
    (match element
      [(agent-element agent op label)
       (printf "~aAgent: ~a\n" indent-str
               (match agent
                 [(agent id) (agent-id-name id)]
                 [(node-reference id) (format "@~a" (agent-id-name id))]
                 [_ "Unknown agent type"]))
       (when op
         (printf "~a  Operation: ~a\n" indent-str
                 (operation-type op)))
       (when label
         (printf "~a  Label: ~a\n" indent-str
                 (agent-label-name label)))])))

(define (pretty-print-content item indent)
  (define indent-str (make-string indent #\space))
  (match item
    [(text-content text)
     (printf "~aText: ~a\n" indent-str text)]
    [(string-text text)
     (printf "~aString: \"~a\"\n" indent-str text)]
    [(link text url title)
     (printf "~aLink: [~a](~a)~a\n"
             indent-str text url
             (if title (format " \"~a\"" title) ""))]
    [(image alt url title)
     (printf "~aImage: ![~a](~a)~a\n"
             indent-str alt url
             (if title (format " \"~a\"" title) ""))]
    [(llm-md-command force? content)
     (printf "~aCommand~a:\n" indent-str (if force? " (forced)" ""))
     (pretty-print-command content (+ indent 2))]
    [(comment text)
     (printf "~aComment: ;; ~a\n" indent-str text)]
    [(escaped-text text)
     (printf "~aEscaped: ```~a```\n" indent-str text)]
    [(newline-content)
     (printf "~a<newline>\n" indent-str)]
    [_ (printf "~aUnknown content type: ~a\n" indent-str item)]))

(define (pretty-print-command cmd indent)
  (define indent-str (make-string indent #\space))
  (match cmd
    [(shell-command shell command)
     (printf "~aShell~a: ~a\n"
             indent-str
             (if shell (format " (~a)" shell) "")
             command)]
    [(variable-operation name value)
     (printf "~aVariable Operation: ~a = ~a\n"
             indent-str name value)]
    [(assignment var op value)
     (printf "~aAssignment: ~a ~a ~a\n"
             indent-str
             (variable-name var) op value)]
    [(return-statement expr)
     (printf "~aReturn: ~a\n" indent-str expr)]
    [(break-statement)
     (printf "~aBreak\n" indent-str)]
    [(continue-statement)
     (printf "~aContinue\n" indent-str)]
    [(pending-response)
     (printf "~aPending Response\n" indent-str)]
    [(variable name)
     (printf "~aVariable Reference: ~a\n" indent-str name)]
    [(text-content text)
     (printf "~aText: ~a\n" indent-str text)]))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Debugging and Profiling Support
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define enable-debug-output? (make-parameter #f))
(define enable-profiling? (make-parameter #f))

(define-syntax-rule (debug-print fmt arg ...)
  (when (enable-debug-output?)
    (printf fmt arg ...)))

(define execution-times (make-hash))

(define-syntax-rule (with-profiling name body ...)
  (if (enable-profiling?)
      (let ([start (current-inexact-milliseconds)])
        (begin0
          (begin body ...)
          (let ([end (current-inexact-milliseconds)])
            (hash-update! execution-times
                          name
                          (λ (old) (cons (- end start) old))
                          '()))))
      (begin body ...)))

(define (print-profile-report)
  (when (enable-profiling?)
    (printf "\nProfile Report:\n")
    (for ([(name times) (in-hash execution-times)])
      (define avg (/ (apply + times) (length times)))
      (define max (apply max times))
      (define min (apply min times))
      (printf "~a:\n" name)
      (printf "  Calls: ~a\n" (length times))
      (printf "  Average: ~ams\n" (real->decimal-string avg 2))
      (printf "  Maximum: ~ams\n" (real->decimal-string max 2))
      (printf "  Minimum: ~ams\n" (real->decimal-string min 2)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Main Interface Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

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
        (define result (interpret-llm-md-with-context ast))
        (when profile?
          (print-profile-report))
        result))))

(define (interpret-string str
                          #:debug? [debug? #f]
                          #:profile? [profile? #f])
  (parameterize ([enable-debug-output? debug?]
                 [enable-profiling? profile?])
    (with-profiling 'total-interpretation
      (let ([ast (with-input-from-string str
                   (λ () (parse-llm-md (current-input-port))))])
        (debug-print "Parsed AST:\n")
        (when debug?
          (pretty-print-ast ast))
        (define result (interpret-llm-md-with-context ast))
        (when profile?
          (print-profile-report))
        result))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Additional Test Cases for Main Interface
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (test-case "Interpret String"
             (define input-str
               "User >>> Assistant
Hello, world!")

             (check-not-exn
              (λ () (interpret-string input-str #:debug? #t)))

             (check-not-exn
              (λ () (interpret-string input-str #:profile? #t))))

  (test-case "Profile Report"
             (parameterize ([enable-profiling? #t])
               (with-profiling 'test
                 (sleep 0.1))
               (check-not-exn
                (λ () (print-profile-report)))))

  (test-case "Debug Output"
             (parameterize ([enable-debug-output? #t])
               (check-not-exn
                (λ () (debug-print "Test debug output: ~a\n" "success")))))

  (test-case "Full Integration"
             (define input-str
               "User >>> Assistant
Hello!
{{@name = \"Alice\"}}
{{@greeting = \"Hello, \" + @name}}
{{@greeting}}")

             (check-not-exn
              (λ ()
                (interpret-string input-str
                                  #:debug? #t
                                  #:profile? #t)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Extended Exports
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(provide
 (contract-out
  [interpret-llm-md (-> llm-md-file? any/c)]
  [interpret-message (-> message? any/c)]
  [interpret-agent-chain (-> agent-chain? any/c)]

  ;; Main interface functions
  [interpret-file (->* (path-string?)
                       (#:debug? boolean?
                        #:profile? boolean?)
                       any/c)]
  [interpret-string (->* (string?)
                         (#:debug? boolean?
                          #:profile? boolean?)
                         any/c)]

  ;; Context management
  [make-execution-context (->* (string?)
                               ((or/c execution-context? #f))
                               execution-context?)]
  [current-execution-context (parameter/c (or/c execution-context? #f))]

  ;; Environment management
  [make-environment (->* ()
                         ((or/c environment? #f))
                         environment?)]
  [lookup-variable (-> string? environment? any/c)]
  [set-variable! (-> string? any/c environment? void?)]

  ;; Debugging and profiling
  [enable-debug-output? (parameter/c boolean?)]
  [enable-profiling? (parameter/c boolean?)]
  [print-profile-report (-> void?)]
  [pretty-print-ast (-> llm-md-file? void?)]

  ;; Utility functions
  [with-error-handling (-> (-> any) any)]
  [with-profiling (-> symbol? (-> any) any)]

  ;; Structured types
  [struct-out execution-context]
  [struct-out environment]
  [struct-out agent-state]))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Documentation
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ doc
  (require scribble/manual)

  (define llm-md-interpreter-doc
    (section
     "LLM-MD Interpreter"
     (para
      "The LLM-MD interpreter processes abstract syntax trees (ASTs) generated by "
      "the LLM-MD parser. It supports sequential execution, fan-out/fan-in operations, "
      "variable management, and command execution.")

     (subsection
      "Main Interface"
      (list
       @item{@racket[interpret-file] - Interprets an LLM-MD file from disk}
       @item{@racket[interpret-string] - Interprets an LLM-MD string}))

     (subsection
      "Execution Context"
      (list
       @item{@racket[make-execution-context] - Creates a new execution context}
       @item{@racket[current-execution-context] - Parameter for the current context}
       @item{@racket[environment] - Manages variable bindings and scope}))

     (subsection
      "Debugging and Profiling"
      (list
       @item{@racket[enable-debug-output?] - Controls debug output}
       @item{@racket[enable-profiling?] - Enables execution profiling}
       @item{@racket[print-profile-report] - Prints profiling statistics}))

     (subsection
      "Error Handling"
      (list
       @item{@racket[with-error-handling] - Wrapper for error handling}
       @item{@racket[with-profiling] - Wrapper for profiling code blocks}))))

  ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
  ;; Implementation Notes
  ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

  #|

The LLM-MD interpreter implements the following key features:

1. Agent Chain Processing
   - Sequential execution
   - Fan-out operations for parallel processing
   - Fan-in operations for combining results

2. Variable Management
   - Lexical scoping
   - Environment chain for nested contexts
   - Variable operations and assignments

3. Command Execution
   - Shell command execution
   - Variable operations
   - Control flow statements

4. Error Handling
   - Structured error reporting
   - Debug output
   - Execution profiling

5. Context Management
   - Execution context tracking
   - Agent state management
   - Flow control handling

Usage Example:

(interpret-string
  "User >>> Assistant
   Hello, @name!
   {{@name = \"Alice\"}}
   {{@greeting = \"Hello, \" + @name}}
   {{@greeting}}"
  #:debug? #t
  #:profile? #t)

|#

  ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
  ;; Performance Optimizations
  ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

  ;; Cache for frequently accessed variables
  (define variable-cache (make-hash))

  ;; Cache for compiled expressions
  (define expression-cache (make-hash))

  ;; Optimize variable lookup with caching
  (define (optimized-lookup-variable name env)
    (hash-ref! variable-cache
               (cons name env)
               (λ () (lookup-variable name env))))

  ;; Optimize expression evaluation with caching (continued)
  (define (optimize-expression expr)
    (hash-ref! expression-cache
               expr
               (λ ()
                 (match expr
                   [(arithmetic-expression left op right)
                    (let ([opt-left (optimize-expression left)]
                          [opt-right (optimize-expression right)])
                      (arithmetic-expression opt-left op opt-right))]
                   [(variable name)
                    expr]
                   [(text-content text)
                    (if (string->number text)
                        (text-content text)
                        expr)]
                   [_ expr]))))

  ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
  ;; Cache Management
  ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

  (define (clear-caches!)
    (hash-clear! variable-cache)
    (hash-clear! expression-cache)
    (hash-clear! execution-times))

  (define (with-clean-caches thunk)
    (dynamic-wind
     clear-caches!
     thunk
     clear-caches!))

  ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
  ;; Memory Management
  ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

  ;; Weak hash for storing agent states
  (define agent-states (make-weak-hash))

  ;; Clear unused agent states
  (define (cleanup-agent-states!)
    (let ([current-time (current-seconds)])
      (for ([(id state) (in-hash agent-states)])
        (when (> (- current-time (agent-state-last-access state)) 3600)
          (hash-remove! agent-states id)))))

  ;; Update agent state access time
  (define (touch-agent-state! state)
    (set-agent-state-last-access! state (current-seconds)))

  ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
  ;; Final Exports and Contracts
  ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

  (provide
   (contract-out
    ;; Cache management
    [clear-caches! (-> void?)]
    [with-clean-caches (-> (-> any) any)]

    ;; Memory management
    [cleanup-agent-states! (-> void?)]

    ;; Optimized operations
    [optimized-lookup-variable (-> string? environment? any/c)]
    [optimize-expression (-> any/c any/c)]))

  ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
  ;; Final Test Cases
  ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

  (module+ test
    (test-case "Cache Management"
               (clear-caches!)
               (check-equal? (hash-count variable-cache) 0)
               (check-equal? (hash-count expression-cache) 0))

    (test-case "Expression Optimization"
               (define expr
                 (arithmetic-expression
                  (text-content "10")
                  "+"
                  (text-content "20")))

               (define optimized (optimize-expression expr))
               (check-pred arithmetic-expression? optimized))

    (test-case "Memory Management"
               (define state (make-agent-state "test-agent"))
               (hash-set! agent-states "test-agent" state)

               (cleanup-agent-states!)
               (check-true (hash-has-key? agent-states "test-agent"))

               (set-agent-state-last-access! state 0)
               (cleanup-agent-states!)
               (check-false (hash-has-key? agent-states "test-agent")))

    (test-case "Optimized Variable Lookup"
               (define env (make-environment))
               (set-variable! "x" 42 env)

               (check-equal? (optimized-lookup-variable "x" env) 42)
               ;; Second lookup should use cache
               (check-equal? (optimized-lookup-variable "x" env) 42))

    (test-case "Full Integration with Optimization"
               (define input-str
                 "User >>> Assistant
{{@x = 10}}
{{@y = 20}}
{{@result = @x + @y}}
{{@result}}")

               (with-clean-caches
                   (λ ()
                     (check-not-exn
                      (λ ()
                        (interpret-string input-str
                                          #:debug? #t
                                          #:profile? #t)))))))

  ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
  ;; Cleanup and Shutdown
  ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

  (define (shutdown-interpreter!)
    (clear-caches!)
    (cleanup-agent-states!)
    (log-info "Interpreter shutdown complete"))

  (define (initialize-interpreter!)
    (clear-caches!)
    (cleanup-agent-states!)
    (log-info "Interpreter initialized"))

  ;; Register cleanup procedure
  (when (equal? (system-type 'vm) 'racket)
    (register-finalizer interpreter-logger shutdown-interpreter!))

  ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
  ;; Module Initialization
  ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

  (module+ main
    (initialize-interpreter!)
    (command-line
     #:program "llm-md-interpreter"
     #:once-each
     [("-d" "--debug") "Enable debug output"
                       (enable-debug-output? #t)]
     [("-p" "--profile") "Enable profiling"
                         (enable-profiling? #t)]
     #:args (filename)
     (interpret-file filename
                     #:debug? (enable-debug-output?)
                     #:profile? (enable-profiling?))))

  ;; Provide additional exports for the main module
  (provide
   (contract-out
    [initialize-interpreter! (-> void?)]
    [shutdown-interpreter! (-> void?)]))

  ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
  ;; End of File
  ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
