#lang racket

#|
 @title{Pipe Execution Engine}
 @author{LLM-MD Development Team}
 @date{2025-01-31}

 This module provides a comprehensive pipe execution engine for tool composition,
 supporting data flow, type validation, and input positioning in tool chains.
|#

(provide (contract-out [execute-pipe-expression (-> pipe-expression? any/c tool-result?)]
                       [execute-pipe-chain (-> (listof tool-command?) any/c tool-result?)]
                       [execute-tool-command-with-input (-> tool-command? any/c any/c tool-result?)]
                       [process-input-positioning (-> (listof string?) any/c (listof string?))]
                       [serialize-for-pipe (-> any/c string?)]
                       [type-compatible? (-> symbol? (listof symbol?) boolean?)]
                       [validate-pipe-chain (-> (listof tool-command?) void?)]
                       [substitute-variables-in-args (-> (listof string?) any/c (listof string?))]))

(require racket/contract
         racket/logging
         racket/string
         json
         "../parser/ast.rkt"
         "registry.rkt"
         "../interpreter/environment.rkt")

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Type System for Pipes
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Built-in tool metadata with input/output types
(define DEFAULT-TOOL-METADATA
  (hash "file"
        (hash 'operations
              (hash "read"
                    (hash 'input-types '(string) 'output-type 'string)
                    "write"
                    (hash 'input-types '(string string) 'output-type 'boolean)
                    "list"
                    (hash 'input-types '(string) 'output-type 'list-of-files)))
        "search"
        (hash 'operations
              (hash "text"
                    (hash 'input-types '() 'output-type 'list-of-matches)
                    "function"
                    (hash 'input-types '() 'output-type 'list-of-functions)))
        "extract"
        (hash 'operations
              (hash "field"
                    (hash 'input-types '(list-of-matches list-of-functions hash) 'output-type 'any)
                    "item"
                    (hash 'input-types '(list) 'output-type 'any)))
        "shell"
        (hash 'operations (hash "exec" (hash 'input-types '(string) 'output-type 'string)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Pipe Expression Execution
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{execute-pipe-expression}
;; @description{Execute a pipe expression with data flow and variable assignment}
;; @param[pipe-expr]{pipe-expression?} The pipe expression AST node to execute
;; @param[env]{hash?} The execution environment with variables and tools
;; @returns{tool-result?} The final result of the pipe chain execution
;; @example{(execute-pipe-expression pipe-expr env)}
(define (execute-pipe-expression pipe-expr env)
  (define commands (pipe-expression-commands pipe-expr))
  (define target-var (pipe-expression-target-variable pipe-expr))
  (define scope (pipe-expression-scope pipe-expr))

  ;; Validate pipe chain types
  (validate-pipe-chain commands)

  ;; Determine pipe type from commands (check for soft-pipe operators)
  (define pipe-type (if (has-soft-pipes? commands) 'soft 'regular))

  ;; Execute pipe chain
  (define final-result (execute-pipe-chain commands env pipe-type))

  ;; Assign result if target variable specified
  (when target-var
    (set-scoped-variable! target-var (tool-result-data final-result) (or scope 'local) env))

  final-result)

;; @function{execute-pipe-chain}
;; @description{Execute a chain of tool commands with piped data flow}
;; @param[commands]{(listof tool-command?)} List of tool commands to execute in sequence
;; @param[env]{hash?} The execution environment
;; @param[pipe-type]{symbol?} Either 'regular (fail-fast) or 'soft (error-tolerant)
;; @returns{tool-result?} The final result after executing all commands
;; @example{(execute-pipe-chain commands env 'regular)}
(define (execute-pipe-chain commands env [pipe-type 'regular])
  (define first-command (first commands))
  (define rest-commands (rest commands))

  ;; Execute first command
  (define current-result (execute-tool-command first-command env))

  ;; Pipe through remaining commands
  (for/fold ([result current-result]) ([cmd rest-commands])
    (case pipe-type
      ['regular
       ;; Fail-fast: stop on first error
       (if (tool-result-success? result)
           (execute-tool-command-with-input cmd (tool-result-data result) env)
           result)] ; Pass error through
      ['soft
       ;; Error-tolerant: continue even on errors, pass error objects downstream
       (define input-data
         (if (tool-result-success? result)
             (tool-result-data result)
             (create-error-object result)))
       (execute-tool-command-with-input cmd input-data env)]
      [else (error 'execute-pipe-chain "Unknown pipe type: ~a" pipe-type)])))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tool Command Execution
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{execute-tool-command}
;; @description{Execute a single tool command without piped input}
;; @param[cmd]{tool-command?} The tool command to execute
;; @param[env]{hash?} The execution environment
;; @returns{tool-result?} The result of executing the tool command
;; @example{(execute-tool-command cmd env)}
(define (execute-tool-command cmd env)
  (define tool-name (tool-command-tool-name cmd))
  (define operation (tool-command-operation cmd))
  (define args (tool-command-arguments cmd))
  (define flags (tool-command-flags cmd))

  (log-debug "Executing ~a:~a with args ~a" tool-name operation args)

  ;; Look up the tool operation
  (define tool-proc (lookup-tool tool-name operation))
  (if tool-proc
      (with-handlers ([exn:fail? (λ (e)
                                   (tool-error (exn-message e)
                                               #f
                                               'execution-error
                                               (hash 'tool tool-name 'operation operation)))])
        ;; Execute the tool with substituted arguments
        (define substituted-args (substitute-variables-in-args args env))
        (define result-data (apply tool-proc substituted-args))
        (tool-success result-data
                      (infer-result-type result-data)
                      (format "~a:~a completed successfully" tool-name operation)
                      (hash 'tool tool-name 'operation operation)))
      (tool-error (format "Tool operation ~a:~a not found" tool-name operation)
                  #f
                  'not-found
                  (hash 'tool tool-name 'operation operation))))

(define (execute-tool-command-with-input cmd input env)
  "Execute a tool command with piped input data."
  (define tool-name (tool-command-tool-name cmd))
  (define operation (tool-command-operation cmd))
  (define args (tool-command-arguments cmd))
  (define flags (tool-command-flags cmd))

  ;; Handle input positioning
  (define processed-args (process-input-positioning args input))

  ;; Create updated command with processed args
  (define updated-cmd (tool-command tool-name operation processed-args flags #f #f #f))

  (log-debug "Piping ~a to ~a:~a" (infer-result-type input) tool-name operation)
  (execute-tool-command updated-cmd env))

(define (process-input-positioning args input)
  "Process input positioning in arguments, handling placeholder substitution."
  (define input-str (serialize-for-pipe input))

  ;; Check if there's a placeholder
  (if (member "_" args)
      ;; Replace all placeholders with input
      (map (lambda (arg) (if (string=? arg "_") input-str arg)) args)
      ;; No placeholder, prepend input as first argument
      (cons input-str args)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data Serialization for Pipes
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (serialize-for-pipe data)
  "Serialize data for piping between tools."
  (cond
    [(string? data) data]
    [(list? data) (serialize-list-for-pipe data)]
    [(hash? data) (serialize-hash-for-pipe data)]
    [(number? data) (number->string data)]
    [(boolean? data) (if data "true" "false")]
    [else (format "~a" data)]))

(define (serialize-list-for-pipe lst)
  "Serialize a list for pipe transmission."
  (cond
    [(null? lst) ""]
    [(andmap hash? lst) (jsexpr->string lst)] ; Structured data as JSON
    [(andmap string? lst) (string-join lst "\n")] ; String list as lines
    [else (string-join (map (lambda (x) (format "~a" x)) lst) "\n")]))

(define (serialize-hash-for-pipe hsh)
  "Serialize a hash for pipe transmission."
  (jsexpr->string hsh))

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
;; Type Validation
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (validate-pipe-chain commands)
  "Validate type compatibility in a pipe chain."
  (for ([cmd commands]
        [next-cmd (rest commands)])
    (define current-output-type (get-tool-output-type cmd))
    (define next-input-types (get-tool-input-types next-cmd))

    (unless (or (null? next-input-types) ; Tool accepts any input
                (member current-output-type next-input-types)
                (type-compatible? current-output-type next-input-types))
      (log-warning "Type mismatch: ~a outputs ~a but ~a expects ~a"
                   (format-tool-name cmd)
                   current-output-type
                   (format-tool-name next-cmd)
                   next-input-types))))

(define (get-tool-output-type cmd)
  "Get the output type for a tool command."
  (define tool-name (tool-command-tool-name cmd))
  (define operation (tool-command-operation cmd))
  (define tool-meta (hash-ref DEFAULT-TOOL-METADATA tool-name #f))
  (if tool-meta
      (let ([op-meta (hash-ref (hash-ref tool-meta 'operations) operation #f)])
        (if op-meta
            (hash-ref op-meta 'output-type 'unknown)
            'unknown))
      'unknown))

(define (get-tool-input-types cmd)
  "Get the input types for a tool command."
  (define tool-name (tool-command-tool-name cmd))
  (define operation (tool-command-operation cmd))
  (define tool-meta (hash-ref DEFAULT-TOOL-METADATA tool-name #f))
  (if tool-meta
      (let ([op-meta (hash-ref (hash-ref tool-meta 'operations) operation #f)])
        (if op-meta
            (hash-ref op-meta 'input-types '())
            '()))
      '()))

(define (type-compatible? output-type input-types)
  "Check if output type is compatible with any of the input types."
  (or (and (member 'any input-types) #t) ; Tool accepts any type
      (and (member output-type input-types) #t) ; Direct type match
      (subtype? output-type input-types))) ; Subtype relationship

(define (subtype? output-type input-types)
  "Check subtype relationships."
  (case output-type
    ['list-of-matches (and (member 'list input-types) #t)]
    ['list-of-files (and (member 'list input-types) #t)]
    ['list-of-functions (and (member 'list input-types) #t)]
    ['list-of-objects (and (member 'list input-types) #t)]
    ['list-of-strings (and (member 'list input-types) #t)]
    [else #f]))

(define (format-tool-name cmd)
  "Format tool command name for display."
  (format "~a:~a" (tool-command-tool-name cmd) (tool-command-operation cmd)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Soft Pipe Support Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{has-soft-pipes?}
;; @description{Check if any command in the list uses soft pipes}
;; @param[commands]{(listof tool-command?)} List of tool commands
;; @returns{boolean?} True if soft pipes are used
(define (has-soft-pipes? commands)
  ;; For now, detect soft pipes from flags or command metadata
  ;; This would need to be enhanced when parser supports ||> syntax
  (for/or ([cmd commands])
    (hash-ref (tool-command-flags cmd) 'soft-pipe #f)))

;; @function{create-error-object}
;; @description{Create an error object for soft pipe transmission}
;; @param[result]{tool-result?} The failed tool result
;; @returns{hash?} Error object for downstream tools
(define (create-error-object result)
  (hash 'type
        'error
        'message
        (tool-result-message result)
        'original-type
        (tool-result-type result)
        'metadata
        (tool-result-metadata result)
        'success
        #f))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Variable Substitution
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (substitute-variables-in-args args env)
  "Substitute variables in tool arguments."
  (map (lambda (arg) (substitute-string-variables arg env)) args))

;; @function{substitute-string-variables}
;; @description{Substitute variable references in a string with their values}
;; @param[str]{string?} String potentially containing variable references
;; @param[env]{any/c} Environment containing variable values
;; @returns{string?} String with variables substituted
;; @example{(substitute-string-variables "Hello $var" env)}
(define (substitute-string-variables str env)
  "Substitute variable references in a string."
  (define result str)

  ;; Simple variable substitution for $var patterns
  (define var-regex #rx"\\$([a-zA-Z_][a-zA-Z0-9_]*)")
  (set! result
        (regexp-replace* var-regex
                         result
                         (lambda (match var-name)
                           (define value (lookup-variable var-name env))
                           (if value
                               (format "~a" value)
                               match)))) ; Keep original if variable not found

  ;; Handle ${var} patterns
  (define brace-var-regex #rx"\\$\\{([a-zA-Z_][a-zA-Z0-9_]*)\\}")
  (set! result
        (regexp-replace* brace-var-regex
                         result
                         (lambda (match var-name)
                           (define value (lookup-variable var-name env))
                           (if value
                               (format "~a" value)
                               match)))) ; Keep original if variable not found

  result)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit)

  (test-case "Data serialization"
    (check-equal? (serialize-for-pipe "hello") "hello")
    (check-equal? (serialize-for-pipe 42) "42")
    (check-equal? (serialize-for-pipe #t) "true")
    (check-equal? (serialize-for-pipe '("a" "b" "c")) "a\nb\nc"))

  (test-case "Input positioning"
    (check-equal? (process-input-positioning '("arg1" "_" "arg3") "input") '("arg1" "input" "arg3"))
    (check-equal? (process-input-positioning '("arg1" "arg2") "input") '("input" "arg1" "arg2")))

  (test-case "Type compatibility"
    (check-true (type-compatible? 'string '(string)))
    (check-true (type-compatible? 'list-of-matches '(list)))
    (check-false (type-compatible? 'string '(number))))

  (test-case "Type inference"
    (check-equal? (infer-result-type "hello") 'string)
    (check-equal? (infer-result-type '("a" "b")) 'list-of-strings)
    (check-equal? (infer-result-type (hash 'key "value")) 'hash)))
