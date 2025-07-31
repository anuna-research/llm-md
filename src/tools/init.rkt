#lang racket

#|
 @title{Tools System Initialization}
 @author{LLM-MD Development Team}
 @date{2025-01-31}

 This module provides initialization and management for the complete LLM-MD
 tools system, coordinating all components and providing a unified interface.
|#

(provide (contract-out [initialize-tools-system! (-> void?)]
                       [initialize-tools-with-context! (-> string? any/c void?)]
                       [execute-tool-command (-> tool-command? any/c tool-result?)]
                       [tool-system-ready? (-> boolean?)]))

(require racket/contract
         racket/logging
         "registry.rkt"
         "builtin.rkt"
         "introspection.rkt"
         "pipe-engine.rkt"
         "permissions.rkt"
         "non-monotonic.rkt"
         "agent-knowledge.rkt"
         "explanations.rkt"
         "custom-tools.rkt"
         "../parser/ast.rkt"
         "../interpreter/environment.rkt")

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; System Initialization
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define tools-system-initialized? #f)

;; @function{initialize-tools-system!}
;; @description{Initialize the complete tools system with all built-in tools}
;; @returns{void?} Initializes global state
;; @example{(initialize-tools-system!)}
;; @note{This function must be called before using any tools}
(define (initialize-tools-system!)
  (log-info "Initializing LLM-MD tools system...")

  ;; Register built-in tools
  (register-builtin-tools!)

  ;; Register introspection tools
  (register-introspection-tool!)

  ;; Register non-monotonic logic tools
  (register-non-monotonic-tools!)

  ;; Register agent knowledge tools
  (register-agent-knowledge-tools!)

  ;; Register explanations tools
  (register-explanations-tools!)

  (set! tools-system-initialized? #t)
  (log-info "Tools system initialized successfully"))

;; @function{initialize-tools-with-context!}
;; @description{Initialize tools system and parse custom tools from context}
;; @param[context-content]{string?} Context message content that may contain tool definitions
;; @param[env]{environment?} Environment for tool registration
;; @returns{void?} Initializes tools including custom ones
;; @example{(initialize-tools-with-context! context-text env)}
(define (initialize-tools-with-context! context-content env)
  ;; First initialize the base tools system
  (initialize-tools-system!)

  ;; Parse and register custom tools from context
  (define custom-tools (parse-custom-tools-from-context context-content))
  (when (not (null? custom-tools))
    (log-info "Found ~a custom tools in context" (length custom-tools))
    (register-custom-tools! custom-tools env)))

(define (tool-system-ready?)
  "Check if the tools system is ready for use."
  tools-system-initialized?)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Error Mode Handling
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{parse-timeout}
;; @description{Parse timeout from flag value}
;; @param[timeout-str]{(or/c string? #f)} The timeout string
;; @returns{(or/c number? #f)} Timeout in seconds or #f if not specified
(define (parse-timeout timeout-str)
  (if timeout-str
      (let ([match (regexp-match #rx"^([0-9]+)(s|ms|m|h)$" timeout-str)])
        (if match
            (let ([amount (string->number (second match))]
                  [unit (third match)])
              (case unit
                [("ms") (/ amount 1000.0)]
                [("s") amount]
                [("m") (* amount 60)]
                [("h") (* amount 3600)]
                [else amount]))
            #f))
      #f))

;; @function{parse-memory-limit}
;; @description{Parse memory limit from flag value}
;; @param[memory-str]{(or/c string? #f)} The memory string
;; @returns{(or/c number? #f)} Memory limit in bytes or #f if not specified
(define (parse-memory-limit memory-str)
  (if memory-str
      (let ([match (regexp-match #rx"^([0-9]+)(B|KB|MB|GB)$" memory-str)])
        (if match
            (let ([amount (string->number (second match))]
                  [unit (third match)])
              (case unit
                [("B") amount]
                [("KB") (* amount 1024)]
                [("MB") (* amount 1024 1024)]
                [("GB") (* amount 1024 1024 1024)]
                [else amount]))
            #f))
      #f))

;; @function{parse-error-mode}
;; @description{Parse error mode from flag value}
;; @param[error-mode-str]{string?} The error mode string
;; @returns{hash?} Parsed error mode configuration
(define (parse-error-mode error-mode-str)
  (cond
    [(string=? error-mode-str "fail-fast") (hash 'type 'fail-fast)]
    [(string=? error-mode-str "continue") (hash 'type 'continue)]
    [(regexp-match #rx"^retry:([0-9]+):([0-9]+)(s|ms|m|h)$" error-mode-str)
     =>
     (lambda (match)
       (define attempts (string->number (second match)))
       (define delay-amount (string->number (third match)))
       (define delay-unit (fourth match))
       (define delay-ms
         (case delay-unit
           [("ms") delay-amount]
           [("s") (* delay-amount 1000)]
           [("m") (* delay-amount 60000)]
           [("h") (* delay-amount 3600000)]
           [else delay-amount]))
       (hash 'type 'retry 'attempts attempts 'delay delay-ms))]
    [else (hash 'type 'fail-fast)]))

;; @function{execute-with-error-mode}
;; @description{Execute tool with specified error handling mode}
;; @param[tool-name]{string?} The tool name
;; @param[operation]{string?} The operation name
;; @param[args]{list?} The arguments
;; @param[flags]{hash?} The flags
;; @param[env]{environment?} The environment
;; @param[error-mode]{hash?} The error mode configuration
;; @returns{tool-result?} The result of tool execution
(define (execute-with-error-mode tool-name operation args flags env error-mode)
  (define error-type (hash-ref error-mode 'type 'fail-fast))

  (case error-type
    ;; Default behavior - let errors propagate
    ['fail-fast (execute-tool-basic tool-name operation args flags env)]

    ['continue
     ;; Catch errors and return error result instead of throwing
     (with-handlers ([exn:fail? (λ (e) (tool-error (exn-message e) #f 'recoverable-error))])
       (execute-tool-basic tool-name operation args flags env))]

    ['retry
     ;; Retry with specified attempts and delay
     (define attempts (hash-ref error-mode 'attempts 3))
     (define delay-ms (hash-ref error-mode 'delay 1000))
     (execute-with-retry tool-name operation args flags env attempts delay-ms)]

    ;; Unknown error mode - fall back to fail-fast
    [else (execute-tool-basic tool-name operation args flags env)]))

;; @function{execute-with-retry}
;; @description{Execute tool with retry logic}
;; @param[tool-name]{string?} The tool name
;; @param[operation]{string?} The operation name
;; @param[args]{list?} The arguments
;; @param[flags]{hash?} The flags
;; @param[env]{environment?} The environment
;; @param[attempts]{integer?} Number of retry attempts
;; @param[delay-ms]{integer?} Delay between retries in milliseconds
;; @returns{tool-result?} The result of tool execution
(define (execute-with-retry tool-name operation args flags env attempts delay-ms)
  (define (try-execution attempt)
    (with-handlers ([exn:fail? (λ (e)
                                 (if (< attempt attempts)
                                     (begin
                                       (log-debug "Retry ~a/~a for ~a:~a after ~ams"
                                                  (+ attempt 1)
                                                  attempts
                                                  tool-name
                                                  operation
                                                  delay-ms)
                                       (sleep (/ delay-ms 1000.0)) ; sleep takes seconds
                                       (try-execution (+ attempt 1)))
                                     (tool-error (exn-message e) #f 'retry-exhausted)))])
      (execute-tool-basic tool-name operation args flags env)))
  (try-execution 1))

;; @function{execute-with-controls}
;; @description{Execute tool with error handling and resource controls}
;; @param[tool-name]{string?} The tool name
;; @param[operation]{string?} The operation name
;; @param[args]{list?} The arguments
;; @param[flags]{hash?} The flags
;; @param[env]{environment?} The environment
;; @param[error-mode]{hash?} The error mode configuration
;; @param[resource-controls]{hash?} The resource control configuration
;; @returns{tool-result?} The result of tool execution
(define (execute-with-controls tool-name operation args flags env error-mode resource-controls)
  (define timeout (hash-ref resource-controls 'timeout #f))
  (define memory-limit (hash-ref resource-controls 'memory #f))

  (log-debug "Executing ~a:~a with timeout: ~a, memory limit: ~a"
             tool-name
             operation
             timeout
             memory-limit)

  (if timeout
      ;; Execute with timeout
      (execute-with-timeout tool-name operation args flags env error-mode timeout)
      ;; Execute without timeout controls
      (execute-with-error-mode tool-name operation args flags env error-mode)))

;; @function{execute-with-timeout}
;; @description{Execute tool with timeout control}
;; @param[tool-name]{string?} The tool name
;; @param[operation]{string?} The operation name
;; @param[args]{list?} The arguments
;; @param[flags]{hash?} The flags
;; @param[env]{environment?} The environment
;; @param[error-mode]{hash?} The error mode configuration
;; @param[timeout-seconds]{number?} Timeout in seconds
;; @returns{tool-result?} The result of tool execution
(define (execute-with-timeout tool-name operation args flags env error-mode timeout-seconds)
  ;; For now, implement a simple timeout using thread and sync/timeout
  ;; In production, this could be enhanced with more sophisticated resource controls
  (define result-box (box #f))
  (define error-box (box #f))

  (define worker-thread
    (thread (lambda ()
              (with-handlers ([exn:fail? (λ (e) (set-box! error-box e))])
                (define result
                  (execute-with-error-mode tool-name operation args flags env error-mode))
                (set-box! result-box result)))))

  (define completed? (sync/timeout timeout-seconds worker-thread))

  (if completed?
      ;; Tool completed within timeout
      (if (unbox error-box)
          (raise (unbox error-box)) ; Re-raise the error
          (unbox result-box)) ; Return the result
      ;; Tool timed out
      (begin
        (kill-thread worker-thread)
        (tool-error
         (format "Tool ~a:~a timed out after ~a seconds" tool-name operation timeout-seconds)
         #f
         'timeout
         (hash 'tool tool-name 'operation operation 'timeout timeout-seconds)))))

;; @function{execute-tool-basic}
;; @description{Basic tool execution without error handling}
;; @param[tool-name]{string?} The tool name
;; @param[operation]{string?} The operation name
;; @param[args]{list?} The arguments
;; @param[flags]{hash?} The flags
;; @param[env]{environment?} The environment
;; @returns{tool-result?} The result of tool execution
(define (execute-tool-basic tool-name operation args flags env)
  ;; Get current agent ID (defaulting to "system" if not specified)
  (define agent-id (lookup-variable/default "current-agent-id" env "system"))

  ;; Get required effects for this tool
  (define required-effects (get-tool-effects tool-name))

  ;; Check permissions before execution (this will raise an exception if denied)
  (check-tool-permissions agent-id tool-name operation required-effects env)

  ;; Check if tool requires user confirmation
  (when (requires-confirmation? tool-name operation)
    (define confirmation (lookup-variable/default "user-confirmations" env (hash)))
    (define tool-key (format "~a:~a" tool-name operation))
    (unless (hash-ref confirmation tool-key #f)
      (log-warning "Tool ~a:~a requires user confirmation (not implemented in this context)"
                   tool-name
                   operation)))

  ;; Get version from flags if specified
  (define version (hash-ref flags 'version ""))
  (define tool-proc (lookup-tool tool-name operation #:version version))
  (with-handlers ([exn:fail? (λ (e)
                               (tool-error (exn-message e)
                                           #f
                                           'execution-error
                                           (hash 'tool tool-name 'operation operation)))])
    ;; Execute the tool with substituted arguments
    (define substituted-args (substitute-variables-in-args args env))
    (define result-data (tool-proc substituted-args flags env))
    (tool-success result-data
                  (infer-result-type result-data)
                  (format "~a:~a completed successfully" tool-name operation)
                  (hash 'tool tool-name 'operation operation))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tool Execution Interface
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (execute-tool-command cmd env)
  "Execute a single tool command."
  (unless tools-system-initialized?
    (error 'execute-tool-command "Tools system not initialized"))

  ;; Variable scopes are handled by the environment system

  ;; Execute the command using the pipe engine
  (define tool-name (tool-command-tool-name cmd))
  (define operation (tool-command-operation cmd))
  (define args (tool-command-arguments cmd))
  (define flags (tool-command-flags cmd))

  (log-debug "Executing ~a:~a with args ~a" tool-name operation args)

  ;; Parse error mode if specified
  (define error-mode-str (hash-ref flags 'error-mode "fail-fast"))
  (define error-mode (parse-error-mode error-mode-str))

  ;; Parse resource controls if specified
  (define timeout-str (hash-ref flags 'timeout #f))
  (define memory-str (hash-ref flags 'memory #f))
  (define resource-controls
    (hash 'timeout (parse-timeout timeout-str) 'memory (parse-memory-limit memory-str)))

  ;; Look up the tool operation
  (define version (hash-ref flags 'version ""))
  (define tool-proc
    (with-handlers ([exn:fail? (lambda (e) #f)])
      (lookup-tool tool-name operation #:version version)))
  (if tool-proc
      (execute-with-controls tool-name operation args flags env error-mode resource-controls)
      (tool-error (format "Tool operation ~a:~a not found" tool-name operation)
                  #f
                  'not-found
                  (hash 'tool tool-name 'operation operation))))

;; Note: execute-pipe-expression is provided directly from pipe-engine.rkt

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Helper Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (infer-result-type data)
  "Infer the type of result data."
  (cond
    [(string? data) 'string]
    [(list? data)
     (cond
       [(andmap hash? data) 'list-of-objects]
       [(andmap string? data) 'list-of-strings]
       [else 'list])]
    [(hash? data) 'hash]
    [(number? data) 'number]
    [(boolean? data) 'boolean]
    [else 'unknown]))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit)

  (test-case "System initialization"
    (initialize-tools-system!)
    (check-true (tool-system-ready?))
    (check-true (tool-exists? "file"))
    (check-true (tool-exists? "tools")))

  (test-case "Tool execution"
    (initialize-tools-system!)
    (define env (make-environment))

    ;; Test simple tool execution
    (define cmd (tool-command "tools" "list" '() (hash) #f #f #f))
    (define result (execute-tool-command cmd env))

    (check-true (tool-result? result))
    (check-true (tool-result-success? result))
    (check-true (string? (tool-result-data result))))

  (test-case "Variable integration"
    (initialize-tools-system!)
    (define env (make-environment))

    ;; Set a variable and use it
    (set-variable! "test_var" "hello" env)
    (check-equal? (lookup-variable "test_var" env) "hello")))
