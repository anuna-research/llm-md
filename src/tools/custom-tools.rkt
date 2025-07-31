#lang racket

#|
 @title{Custom Tools from Context Messages}
 @author{LLM-MD Development Team}
 @date{2025-01-31}

 This module implements custom tools that can be defined in context messages
 using TOML specifications, as per the LLM-MD tools specification.
|#

(provide (contract-out [parse-custom-tools-from-context (-> string? (listof custom-tool?))]
                       [register-custom-tools! (-> (listof custom-tool?) any/c void?)]
                       [execute-custom-tool
                        (-> string? string? (listof string?) hash? any/c tool-result?)]
                       [validate-custom-tool (-> custom-tool? boolean?)]
                       [format-custom-tool-manifest (-> custom-tool? hash?)]))

(require racket/contract
         racket/logging
         racket/string
         racket/system
         racket/port
         "../parser/ast.rkt"
         "../interpreter/environment.rkt"
         "registry.rkt"
         "permissions.rkt"
         "toml-parser.rkt")

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Custom Tool Parsing from Context Messages
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{parse-custom-tools-from-context}
;; @description{Parse custom tool definitions from context message content}
;; @param[context-content]{string?} The context message content
;; @returns{(listof custom-tool?)} List of parsed custom tools
;; @example{(parse-custom-tools-from-context context-text)}
(define (parse-custom-tools-from-context context-content)
  (define tool-blocks (extract-tool-blocks context-content))
  (for/list ([block tool-blocks])
    (parse-single-custom-tool block)))

;; @function{extract-tool-blocks}
;; @description{Extract tool definition blocks from context content}
;; @param[content]{string?} Context content
;; @returns{(listof string?)} List of tool definition blocks
(define (extract-tool-blocks content)
  ;; Look for tool definition blocks marked with ```toml and ending with ```
  (define blocks '())
  (define lines (string-split content "\n"))
  (define in-tool-block? #f)
  (define current-block '())

  (for ([line lines])
    (cond
      [(and (not in-tool-block?) (string-contains? line "```toml"))
       (set! in-tool-block? #t)
       (set! current-block '())]
      [(and in-tool-block? (string-contains? line "```"))
       (set! in-tool-block? #f)
       (when (not (null? current-block))
         (set! blocks (cons (string-join (reverse current-block) "\n") blocks)))
       (set! current-block '())]
      [in-tool-block? (set! current-block (cons line current-block))]))

  (reverse blocks))

;; @function{parse-single-custom-tool}
;; @description{Parse a single custom tool from TOML definition}
;; @param[toml-content]{string?} TOML tool definition
;; @returns{custom-tool?} Parsed custom tool
(define (parse-single-custom-tool toml-content)
  (define parsed-toml (parse-toml-string toml-content))
  (define tool-name (hash-ref parsed-toml 'name))
  (define description (hash-ref parsed-toml 'description ""))
  (define tool-type (hash-ref parsed-toml 'type "shell"))
  (define safe-mode (hash-ref parsed-toml 'safe-mode #t))
  (define operations-hash (hash-ref parsed-toml 'operations (hash)))

  ;; Convert operations to custom-operation structs
  (define operations
    (for/hash ([(op-name op-config) (in-hash operations-hash)])
      (values (symbol->string op-name) (parse-custom-operation op-config))))

  (custom-tool tool-name description tool-type safe-mode operations))

;; @function{parse-custom-operation}
;; @description{Parse a custom operation from TOML configuration}
;; @param[op-config]{hash?} Operation configuration hash
;; @returns{custom-operation?} Parsed custom operation
(define (parse-custom-operation op-config)
  (define command (hash-ref op-config 'command ""))
  (define args (hash-ref op-config 'args '()))
  (define flags (hash-ref op-config 'flags '()))
  (define config (hash-ref op-config 'config (hash)))

  (custom-operation command args flags config))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Custom Tool Registration
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{register-custom-tools!}
;; @description{Register custom tools in the tools system}
;; @param[tools]{(listof custom-tool?)} List of custom tools to register
;; @param[env]{environment?} Environment for registration
;; @returns{void?} Side effect: registers tools
(define (register-custom-tools! tools env)
  (for ([tool tools])
    (when (validate-custom-tool tool)
      (register-single-custom-tool! tool env))))

;; @function{register-single-custom-tool!}
;; @description{Register a single custom tool}
;; @param[tool]{custom-tool?} Custom tool to register
;; @param[env]{environment?} Environment for registration
;; @returns{void?} Side effect: registers tool
(define (register-single-custom-tool! tool env)
  (define tool-name (custom-tool-name tool))
  (define operations (custom-tool-operations tool))

  ;; Create operation procedures
  (define operation-procs
    (for/hash ([(op-name op-def) (in-hash operations)])
      (values (string->symbol op-name)
              (lambda (args flags env) (execute-custom-operation tool op-def args flags env)))))

  ;; Register with the tools system
  (register-tool! tool-name operation-procs #:version "1.0.0")

  ;; Set tool effects and metadata
  (define effects (get-custom-tool-effects tool))
  (set-tool-effects! tool-name effects)
  (mark-tool-safe-mode-compatible! tool-name (custom-tool-safe-mode tool))

  (log-info "Registered custom tool: ~a with ~a operations"
            tool-name
            (length (hash-keys operations))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Custom Tool Execution
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{execute-custom-tool}
;; @description{Execute a custom tool operation}
;; @param[tool-name]{string?} Tool name
;; @param[operation]{string?} Operation name
;; @param[args]{(listof string?)} Arguments
;; @param[flags]{hash?} Flags
;; @param[env]{environment?} Environment
;; @returns{tool-result?} Execution result
(define (execute-custom-tool tool-name operation args flags env)
  ;; This is handled by the registered operation procedures
  ;; This function is mainly for direct calls
  (define tool-proc (lookup-tool tool-name operation))
  (if tool-proc
      (tool-proc args flags env)
      (tool-error (format "Custom tool operation ~a:~a not found" tool-name operation))))

;; @function{execute-custom-operation}
;; @description{Execute a specific custom operation}
;; @param[tool]{custom-tool?} The custom tool
;; @param[operation]{custom-operation?} The operation to execute
;; @param[args]{(listof string?)} Arguments
;; @param[flags]{hash?} Flags
;; @param[env]{environment?} Environment
;; @returns{any/c} Operation result
(define (execute-custom-operation tool operation args flags env)
  (define tool-type (custom-tool-type tool))

  (case tool-type
    [("shell") (execute-shell-operation operation args flags env)]
    [("script") (execute-script-operation operation args flags env)]
    [("http") (execute-http-operation operation args flags env)]
    [("template") (execute-template-operation operation args flags env)]
    [else (error 'execute-custom-operation "Unknown tool type: ~a" tool-type)]))

;; @function{execute-shell-operation}
;; @description{Execute a shell-based custom operation}
;; @param[operation]{custom-operation?} The operation definition
;; @param[args]{(listof string?)} Arguments
;; @param[flags]{hash?} Flags
;; @param[env]{environment?} Environment
;; @returns{string?} Shell command output
(define (execute-shell-operation operation args flags env)
  (define base-command (custom-operation-command operation))
  (define operation-args (custom-operation-args operation))
  (define operation-flags (custom-operation-flags operation))
  (define config (custom-operation-config operation))

  ;; Build the full command
  (define full-command (build-shell-command base-command operation-args args flags))

  ;; Execute with appropriate timeout and error handling
  (define timeout (hash-ref config 'timeout 30))
  (define result-port (open-output-string))
  (define error-port (open-output-string))

  (log-debug "Executing custom shell command: ~a" full-command)

  (define exit-code
    (with-handlers ([exn:fail? (λ (e) -1)])
      (parameterize ([current-output-port result-port]
                     [current-error-port error-port])
        (system full-command))))

  (define output (get-output-string result-port))
  (define error-output (get-output-string error-port))

  (if (= exit-code 0)
      output
      (error 'execute-shell-operation "Command failed: ~a\nError: ~a" full-command error-output)))

;; @function{build-shell-command}
;; @description{Build shell command from template and arguments}
;; @param[base-command]{string?} Base command template
;; @param[operation-args]{list?} Operation argument templates
;; @param[user-args]{list?} User-provided arguments
;; @param[flags]{hash?} User-provided flags
;; @returns{string?} Complete shell command
(define (build-shell-command base-command operation-args user-args flags)
  ;; Simple argument substitution for now
  ;; This could be enhanced with more sophisticated templating
  (define args-str (string-join user-args " "))
  (format "~a ~a" base-command args-str))

;; Placeholder implementations for other operation types
(define (execute-script-operation operation args flags env)
  (error 'execute-script-operation "Script operations not yet implemented"))

(define (execute-http-operation operation args flags env)
  (error 'execute-http-operation "HTTP operations not yet implemented"))

(define (execute-template-operation operation args flags env)
  (error 'execute-template-operation "Template operations not yet implemented"))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tool Validation and Utilities
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{validate-custom-tool}
;; @description{Validate a custom tool definition}
;; @param[tool]{custom-tool?} Tool to validate
;; @returns{boolean?} True if valid
(define (validate-custom-tool tool)
  (and (string? (custom-tool-name tool))
       (not (string=? (custom-tool-name tool) ""))
       (member (custom-tool-type tool) '("shell" "script" "http" "template"))
       (hash? (custom-tool-operations tool))
       (> (hash-count (custom-tool-operations tool)) 0)))

;; @function{get-custom-tool-effects}
;; @description{Determine effects for a custom tool}
;; @param[tool]{custom-tool?} Custom tool
;; @returns{(listof symbol?)} List of effects
(define (get-custom-tool-effects tool)
  (case (custom-tool-type tool)
    [("shell") '(exec-shell)]
    [("script") '(exec-shell process-spawn)]
    [("http") '(net-out net-in)]
    [("template") '()]
    [else '()]))

;; @function{format-custom-tool-manifest}
;; @description{Format custom tool as manifest for introspection}
;; @param[tool]{custom-tool?} Custom tool
;; @returns{hash?} Tool manifest
(define (format-custom-tool-manifest tool)
  (hash 'name
        (custom-tool-name tool)
        'description
        (custom-tool-description tool)
        'type
        (custom-tool-type tool)
        'safe-mode-compatible
        (custom-tool-safe-mode tool)
        'operations
        (hash-keys (custom-tool-operations tool))
        'effects
        (get-custom-tool-effects tool)
        'custom
        #t))

;; Helper function for string containment check
(define (string-contains? str substr)
  (and (regexp-match (regexp-quote substr) str) #t))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit)

  (test-case "Custom tool TOML parsing"
    (define toml-content
      #<<EOF
name = "git-helper"
description = "Git operations helper"
type = "shell"
safe-mode = false

[operations.status]
command = "git status"
args = []
flags = []

[operations.add]
command = "git add"
args = ["files"]
flags = ["--all"]
EOF
      )

    (define tools (parse-custom-tools-from-context (format "```toml\n~a\n```" toml-content)))
    (check-equal? (length tools) 1)

    (define tool (first tools))
    (check-equal? (custom-tool-name tool) "git-helper")
    (check-equal? (custom-tool-type tool) "shell")
    (check-false (custom-tool-safe-mode tool))
    (check-equal? (hash-count (custom-tool-operations tool)) 2))

  (test-case "Tool validation"
    (define valid-tool
      (custom-tool "test" "desc" "shell" #t (hash "op1" (custom-operation "cmd" '() '() (hash)))))
    (check-true (validate-custom-tool valid-tool))

    (define invalid-tool (custom-tool "" "desc" "shell" #t (hash)))
    (check-false (validate-custom-tool invalid-tool))))
