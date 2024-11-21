#lang racket

;; @title LLM-MD Interpreter
;; @description An interpreter for the LLM-MD language that processes abstract syntax trees
;; and executes commands, manages variables, and handles agent interactions.
;; @author Hugo O'Connor, Anuna Research

(require "ast.rkt"
         "parser.rkt"
         racket/contract
         racket/match)

(provide
 with-profiling ; macro
 (contract-out
  ;; Core structures
  [struct agent-state
    ([id string?]
     [context hash?]
     [history list?]
     [last-access number?])]

  [struct environment
    ([bindings hash?]
     [parent (or/c environment? #f)])]

  [struct execution-context
    ([current-agent string?]
     [flow-type symbol?]
     [parent-context (or/c execution-context? #f)]
     [variables environment?])]

  ;; Constructor functions
  [make-environment (->* () ((or/c environment? #f)) environment?)]
  [make-execution-context (->* (string?) ((or/c execution-context? #f)) execution-context?)]
  [make-agent-state (-> string? agent-state?)]

  ;; Core interpreter functions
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
  [current-execution-context (parameter/c (or/c execution-context? #f))]

  ;; Environment management
  [lookup-variable (-> string? environment? any/c)]
  [set-variable! (-> string? any/c environment? void?)]

  ;; Debugging and profiling
  [enable-debug-output? (parameter/c boolean?)]
  [enable-profiling? (parameter/c boolean?)]
  [print-profile-report (-> void?)]
  [pretty-print-ast (-> llm-md-file? void?)]

  ;; Utility functions
  [with-error-handling (-> (-> any) any)]

  ;; Cache management
  [clear-caches! (-> void?)]
  [with-clean-caches (-> (-> any) any)]

  ;; Memory management
  [cleanup-agent-states! (-> void?)]

  ;; Optimized operations
  [optimized-lookup-variable (-> string? environment? any/c)]
  [optimize-expression (-> any/c any/c)]

  ;; Initialization and shutdown
  [initialize-interpreter! (-> void?)]
  [shutdown-interpreter! (-> void?)]))

;; @struct environment
;; @description Represents a variable environment with parent chain
(struct environment
  (bindings    ; Hash table of variable bindings
   parent)     ; Parent environment or #f
  #:mutable
  #:transparent)

;; @function make-environment
;; @description Creates a new environment with optional parent
;; @param parent Optional parent environment
;; @return A new environment instance
(define (make-environment [parent #f])
  (environment (make-hash) parent))

;; @function lookup-variable
;; @description Looks up a variable in the environment chain
;; @param name The variable name to look up
;; @param env The environment to start the lookup from
;; @return The variable's value or #f if not found
(define (lookup-variable name env)
  (cond
    [(hash-ref (environment-bindings env) name #f) => values]
    [(environment-parent env) (lookup-variable name (environment-parent env))]
    [else #f]))

;; @function set-variable!
;; @description Sets a variable's value in the current environment
;; @param name The variable name
;; @param value The value to set
;; @param env The target environment
(define (set-variable! name value env)
  (hash-set! (environment-bindings env) name value))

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

;; @function interpret-agent-chain
;; @description Interprets an agent chain and its operations
;; @param chain The agent chain to interpret
;; @param env The current environment
;; @return The result of chain interpretation
(define (interpret-agent-chain chain [env (make-environment)])
  (for/list ([element (agent-chain-elements chain)])
    (interpret-agent-element element env)))

;; @function interpret-label
;; @description Interprets an agent label
;; @param label The label to interpret
;; @param env The current environment
;; @return The label's string value
(define (interpret-label label env)
  (match label
    [(agent-label name) name]
    [_ (error 'interpret-label "Invalid label type")]))

;; @function interpret-agent-element
;; @description Interprets a single agent element in a chain
;; @param element The agent element to interpret
;; @param env The current environment
;; @return The result of agent element interpretation
(define (interpret-agent-element element env)
  (match element
    [(agent-element agent operation label)
     (let ([agent-result (interpret-agent agent env)])
       (when operation
         (interpret-operation operation env))
       (when label
         (interpret-label label env))
       agent-result)]))

;; @function interpret-agent
;; @description Interprets an agent reference or definition
;; @param agent The agent to interpret
;; @param env The current environment
;; @return The agent's identifier or reference value
(define (interpret-agent agent env)
  (cond
    [(agent? agent)
     (agent-id-name (agent-identifier agent))]
    [(node-reference? agent)
     (lookup-variable (agent-id-name (node-reference-identifier agent)) env)]
    [else
     (error 'interpret-agent (format "Invalid agent type: ~a" agent))]))

;; @function interpret-operation
;; @description Interprets an operation type
;; @param op The operation to interpret
;; @param env The current environment
;; @return The operation symbol
(define (interpret-operation op env)
  (match op
    [(operation 'fan-out) 'fan-out]
    [(operation 'sequential) 'sequential]
    [(operation 'fan-in) 'fan-in]))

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

;; @function interpret-command
;; @description Interprets an LLM-MD command with improved type handling
;; @param cmd The command to interpret
;; @param force? Whether to force execution of shell commands
;; @param env The current environment
;; @return The result of command execution
(define (interpret-command cmd force? env)
  (match cmd
    [(shell-command shell command)
     (when force?
       (system (if shell
                   `(shell (@ (type ,shell) (command ,command)))
                   `(shell (@ (command ,command))))))]
    [(variable-operation name value)
     (let ([evaluated-value (interpret-expression value env)])
       ; Try to convert string numbers to actual numbers when setting variables
       (set-variable! name evaluated-value env)
       evaluated-value)]
    [(assignment var op value)
     (let ([evaluated-value (interpret-expression value env)])
       (set-variable! (variable-name var)
                     evaluated-value
                     env)
       evaluated-value)]
    [(return-statement expr)
     (interpret-expression expr env)]
    [(break-statement) 'break]
    [(continue-statement) 'continue]
    [(pending-response) 'pending]
    [(variable name) (lookup-variable name env)]
    [(text-content text) 
     ; Try to convert string numbers to actual numbers in text content
     (let ([num (string->number (string-trim text))])
       (if num
           num
           (string-trim text)))]))

;; @function convert-to-number
;; @description Safely converts a value to a number with proper type checking
;; @param val The value to convert
;; @return The converted number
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

; @function interpret-expression
;; @description Interprets an expression in the LLM-MD language with improved type handling
;; @param expr The expression to interpret
;; @param env The current environment
;; @return The evaluated expression result
(define (interpret-expression expr env)
  (match expr
    [(arithmetic-expression left op right)
     (let ([left-val (interpret-expression left env)]
           [right-val (interpret-expression right env)])
       (apply-operator op left-val right-val))]
    [(variable name)
     (lookup-variable name env)]
    [(text-content text)
     ; Only trim for number conversion attempt
     (let ([num (string->number (string-trim text))])
       (if num
           num
           text))]  ; Return original text without trimming
    [(pending-response) 'pending]
    [(llm-md-command force? content)
     (interpret-command content force? env)]
    [_ expr]))

;; @function apply-operator
;; @description Applies an arithmetic operator to two operands with improved type checking
;; @param op The operator as a string
;; @param left The left operand
;; @param right The right operand
;; @return The result of the operation
(define (apply-operator op left right)
  (case op
    [(".") ; String concatenation - preserve original spacing
     (string-append (->string left) (->string right))]
    [("+") (+ (convert-to-number left) (convert-to-number right))]
    [("-") (- (convert-to-number left) (convert-to-number right))]
    [("*") (* (convert-to-number left) (convert-to-number right))]
    [("/") (/ (convert-to-number left) (convert-to-number right))]
    [else (error 'apply-operator "Unknown operator: ~a" op)]))

;; Helper function to convert values to strings
(define (->string v)
  (cond
    [(string? v) v]  ; Keep original string with spaces
    [(number? v) (number->string v)]
    [(text-content? v) (text-content-text v)]  ; Keep original text content without trimming
    [else (format "~a" v)]))

;; @function variable-name
;; @description Extracts the name from a variable structure
;; @param var The variable structure
;; @return The variable name as a string
(define (variable-name var)
  (match var
    [(variable name) name]
    [_ (error 'variable-name "Invalid variable")]))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit)

  (test-case "Arithmetic Expression Handling"
             (define env (make-environment))

             ; Test basic arithmetic with whitespace
             (check-equal?
              (interpret-expression
               (arithmetic-expression
                (text-content " 10 ")
                "+"
                (text-content " 20 "))
               env)
              30)

             ; Test string concatenation
             (check-equal?
              (interpret-expression
               (arithmetic-expression
                (text-content "Hello")
                "."
                (text-content "World"))
               env)
              "HelloWorld")

             ; Test mixed number and string concatenation
             (check-equal?
              (interpret-expression
               (arithmetic-expression
                (text-content "Count: ")
                "."
                (text-content "42"))
               env)
              "Count: 42")

             ; Test error handling for invalid number conversion
             (check-exn
              exn:fail?
              (λ ()
                (interpret-expression
                 (arithmetic-expression
                  (text-content "abc")
                  "+"
                  (text-content "10"))
                 env))))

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
     (format "! [~a](~a)~a"
             alt
             url
             (if title (format " \"~a\"" title) ""))]
    [_ (format "~a" content)]))

;; @function with-error-handling
;; @description Executes code with error handling
;; @param thunk The function to execute
;; @return The result of thunk or raises an error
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

;; @function log-debug
;; @description Logs a debug message
;; @param msg The message format string
;; @param args The message format arguments
(define (log-debug msg . args)
  (log-message interpreter-logger 'debug msg #f args))

;; @function log-info
;; @description Logs an info message
;; @param msg The message format string
;; @param args The message format arguments
(define (log-info msg . args)
  (log-message interpreter-logger 'info msg #f args))

;; @function log-error
;; @description Logs an error message
;; @param msg The message format string
;; @param args The message format arguments
(define (log-error msg . args)
  (log-message interpreter-logger 'error msg #f args))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Extended Interpreter Features
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @struct agent-state
;; @description Represents the state of an agent
;; @field id Agent identifier
;; @field context Agent's context hash
;; @field history List of agent's historical actions
(struct agent-state
  (id       ; agent identifier
   context  ; agent's context hash
   history  ; list of agent's historical actions
   last-access) ; last access timestamp
  #:mutable
  #:transparent)

;; @function make-agent-state
;; @description Creates a new agent state
;; @param id The agent identifier
;; @return A new agent state instance
(define (make-agent-state id)
  (agent-state id (make-hash) '() (current-seconds)))

;; Global state management
(define agent-states (make-weak-hash))

;; @function get-agent-state
;; @description Retrieves or creates an agent state
;; @param agent-id The agent identifier
;; @return The agent state instance
(define (get-agent-state agent-id)
  (hash-ref! agent-states agent-id
             (λ () (make-agent-state agent-id))))

;; @function update-agent-context!
;; @description Updates an agent's context
;; @param agent-id The agent identifier
;; @param key Context key
;; @param value Context value
(define (update-agent-context! agent-id key value)
  (define state (get-agent-state agent-id))
  (touch-agent-state! state)
  (hash-set! (agent-state-context state) key value))

;; @function add-to-agent-history!
;; @description Adds an entry to an agent's history
;; @param agent-id The agent identifier
;; @param entry The history entry to add
(define (add-to-agent-history! agent-id entry)
  (define state (get-agent-state agent-id))
  (touch-agent-state! state)
  (set-agent-state-history!
   state
   (cons entry (agent-state-history state))))

;; Enhanced agent interpretation with state management
(define (interpret-agent-with-state agent env)
  (cond
    [(agent? agent)
     (let* ([id (agent-identifier agent)]
            [agent-id (agent-id-name id)]
            [state (get-agent-state agent-id)])
       (log-debug "Interpreting agent: ~a" agent-id)
       (add-to-agent-history! agent-id 'activated)
       agent-id)]
    [(node-reference? agent)
     (lookup-variable (agent-id-name (node-reference-identifier agent)) env)]
    [else (error 'interpret-agent "Invalid agent type")]))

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

;; @struct execution-context
;; @description Represents the current execution context
;; @field current-agent The currently executing agent
;; @field flow-type The current flow control type
;; @field parent-context The parent execution context
;; @field variables The current variable environment
(struct execution-context
  (current-agent    ; Currently executing agent
   flow-type        ; Current flow control type
   parent-context   ; Parent execution context
   variables)       ; Current variable environment
  #:mutable
  #:transparent)


;; @function make-execution-context
;; @description Creates a new execution context
;; @param agent-id The current agent identifier
;; @param parent Optional parent context
;; @return A new execution context
(define (make-execution-context agent-id [parent #f])
  (execution-context
   agent-id
   'sequential
   parent
   (make-environment
    (and parent (execution-context-variables parent)))))

;; @function handle-fan-out
;; @description Handles fan-out operation for parallel processing
;; @param chain The agent chain to process
;; @param context The current execution context
;; @return List of results from parallel execution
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

;; @function handle-fan-in
;; @description Handles fan-in operation for combining results
;; @param chain The agent chain to process
;; @param context The current execution context
;; @return Combined results from parallel execution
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

;; @function handle-sequential
;; @description Handles sequential operation processing
;; @param chain The agent chain to process
;; @param context The current execution context
;; @return Results from sequential execution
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

;; @function combine-fan-in-results
;; @description Combines results from fan-in operations
;; @param results List of results to combine
;; @return Combined result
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

;; @function interpret-agent-element-with-context
;; @description Interprets an agent element with execution context
;; @param element The agent element to interpret
;; @param context The current execution context
;; @return The result of agent element interpretation with context
(define (interpret-agent-element-with-context element context)
  (match element
    [(agent-element agent operation label)
     (let ([agent-result (interpret-agent-with-state agent
                                                     (execution-context-variables context))])
       (when operation
         (interpret-operation operation (execution-context-variables context)))
       (when label
         (interpret-label label (execution-context-variables context)))
       agent-result)]))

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
    (when (agent-element? element)
      (let ([agent-val (agent-element-agent element)]
            [op (agent-element-operation element)]
            [label (agent-element-label element)])
        (printf "~aAgent: ~a\n" indent-str
                (cond
                  [(agent? agent-val)
                   (agent-id-name (agent-identifier agent-val))]
                  [(node-reference? agent-val)
                   (format "@~a" (agent-id-name (node-reference-identifier agent-val)))]
                  [else "Unknown agent type"]))
        (when op
          (printf "~a  Operation: ~a\n" indent-str
                  (operation-type op)))
        (when label
          (printf "~a  Label: ~a\n" indent-str
                  (agent-label-name label)))))))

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
     (printf "~aImage: ! [~a](~a)~a\n"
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

;; @function with-profiling
;; @description Executes code with profiling if enabled
;; @param name The name for profiling data
;; @param body The code to execute and profile
;; @return The result of executing body
(define-syntax with-profiling
  (syntax-rules ()
    [(_ name body ...)  ; Note the _ pattern for the macro name itself
     (if (enable-profiling?)
         (let ([start (current-inexact-milliseconds)])
           (begin0
             (begin body ...)
             (let ([end (current-inexact-milliseconds)])
               (hash-update! execution-times
                             name  ; Remove quote since name should be a symbol
                             (λ (old) (cons (- end start) old))
                             '()))))
         (begin body ...))]))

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
         ;; Use let-values to properly receive all return values from parse-llm-md
         (let-values ([(ast start-pos end-pos)
                      (with-input-from-string str
                        (λ () (parse-llm-md (current-input-port))))])
           (debug-print "Parsed AST:\n")
           (when debug?
             (pretty-print-ast ast))
           
           ;; Get just the interpretation result
           (define result (interpret-llm-md-with-context ast))
           
           (when profile?
             (print-profile-report))
           
           ;; Return only the result value
           result))))))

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
    {{name = \"Alice\"}}
    {{greeting = \"Hello, \" + name}}
    {{greeting}}")

             (check-not-exn
              (λ ()
                (interpret-string input-str #:debug? #t #:profile? #t)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Documentation
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; (module+ doc
;;   (require scribble/manual)

;;   (define llm-md-interpreter-doc
;;     (section
;;      "LLM-MD Interpreter"
;;      (para
;;       "The LLM-MD interpreter processes abstract syntax trees (ASTs) generated by "
;;       "the LLM-MD parser. It supports sequential execution, fan-out/fan-in operations, "
;;       "variable management, and command execution.")

;;      (subsection
;;       "Main Interface"
;;       (list
;;        @item{@racket[interpret-file] - Interprets an LLM-MD file from disk}
;;        @item{@racket[interpret-string] - Interprets an LLM-MD string}))

;;      (subsection
;;       "Execution Context"
;;       (list
;;        @item{@racket[make-execution-context] - Creates a new execution context}
;;        @item{@racket[current-execution-context] - Parameter for the current context}
;;        @item{@racket[environment] - Manages variable bindings and scope}))

;;      (subsection
;;       "Debugging and Profiling"
;;       (list
;;        @item{@racket[enable-debug-output?] - Controls debug output}
;;        @item{@racket[enable-profiling?] - Enables execution profiling}
;;        @item{@racket[print-profile-report] - Prints profiling statistics}))

;;      (subsection
;;       "Error Handling"
;;       (list
;;        @item{@racket[with-error-handling] - Wrapper for error handling}
;;        @item{@racket[with-profiling] - Wrapper for profiling code blocks})))))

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

;; @function optimized-lookup-variable
;; @description Looks up a variable with caching
;; @param name The variable name
;; @param env The environment
;; @return The variable value
(define (optimized-lookup-variable name env)
  (hash-ref! variable-cache
             (cons name env)
             (λ () (lookup-variable name env))))

;; @function optimize-expression
;; @description Optimizes an expression for repeated evaluation
;; @param expr The expression to optimize
;; @return The optimized expression
(define (optimize-expression expr)
  (hash-ref! expression-cache
             expr
             (λ ()
               (match expr
                 [(arithmetic-expression left op right)
                  (let ([opt-left (optimize-expression left)]
                        [opt-right (optimize-expression right)])
                    (arithmetic-expression opt-left op opt-right))]
                 [(variable name) expr]
                 [(text-content text)
                  (if (string->number text)
                      (text-content text)
                      expr)]
                 [_ expr]))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Cache Management
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function clear-caches!
;; @description Clears all interpreter caches
(define (clear-caches!)
  (hash-clear! variable-cache)
  (hash-clear! expression-cache))

;; @function with-clean-caches
;; @description Executes code with fresh caches
;; @param thunk The function to execute
;; @return The result of thunk
(define (with-clean-caches thunk)
  (dynamic-wind
   clear-caches!
   thunk
   clear-caches!))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Memory Management
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function cleanup-agent-states!
;; @description Removes old agent states from memory
(define (cleanup-agent-states!)
  (let ([current-time (current-seconds)])
    (for ([(id state) (in-hash agent-states)])
      (when (> (- current-time (agent-state-last-access state)) 3600)
        (hash-remove! agent-states id)))))

;; @function touch-agent-state!
;; @description Updates the last access time of an agent state
;; @param state The agent state to update
(define (touch-agent-state! state)
  (set-agent-state-last-access! state (current-seconds)))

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

;; @function initialize-interpreter!
;; @description Initializes the interpreter
(define (initialize-interpreter!)
  (clear-caches!)
  (cleanup-agent-states!)
  (log-info "Interpreter initialized"))

;; @function shutdown-interpreter!
;; @description Performs cleanup when shutting down the interpreter
(define (shutdown-interpreter!)
  (clear-caches!)
  (cleanup-agent-states!)
  (log-info "Interpreter shutdown complete"))

;; Instead of using register-finalizer, we'll use plumber to handle cleanup
(define interpreter-plumber (make-plumber))
(plumber-add-flush! interpreter-plumber
                    (lambda (p)
                      (shutdown-interpreter!)))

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
                   #:profile? (enable-profiling?))
   ;; Call shutdown explicitly at end of main
   (shutdown-interpreter!)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; End of File
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
