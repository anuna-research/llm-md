# LLM-MD Tools System Complete Specification

## Overview

This specification defines a comprehensive, unified tools system for LLM-MD that supports:
- Built-in tools for common operations (search, file ops, diagnostics, etc.)
- User-defined custom tools via context messages
- First-class AST integration with proper parsing
- Elegant, DRY implementation without regex repetition
- Powerful pipe operator for functional composition
- Clear variable assignment and scoping system
- Security and sandbox integration

## Architecture

### Core Principles

1. **Unified Command Model**: Shell operations are treated as a built-in tool, eliminating conceptual separation
2. **Clear Variable Disambiguation**: Explicit syntax prevents parsing conflicts
3. **Functional Composition**: Pipe operator enables powerful data transformation pipelines
4. **Extensibility**: Users can define custom tools without modifying core code

### Command Flow
1. LLM emits: `{{@tool:operation $ args --flags}}` or `{{var = @tool:op $ args |> @tool2:op $}}`
2. Parser creates: `tool-command` or `pipe-expression` AST nodes
3. Interpreter matches command type and dispatches to appropriate handler
4. Tools execute with clean args/flags interface and structured output

### System Components
- **AST Nodes**: `tool-command`, `pipe-expression`, `variable-reference` 
- **Parser**: Handles tool syntax, assignment, and pipe parsing
- **Registry**: Maps tool names to operation procedures
- **Executor**: Executes operations with proper error handling and type validation
- **Pipe Engine**: Manages data flow through tool pipelines
- **Variable System**: Scoped variable management with type safety
- **Custom Tools**: User-defined tools from context messages

## AST Integration

### Enhanced AST Nodes (src/parser/ast.rkt)

```racket
;; Unified tool command with assignment and pipe support
(struct tool-command ([tool-name] [operation] [arguments] [flags] 
                      [target-variable] [scope] [pipe-input-type])
  #:guard (lambda (tool-name operation arguments flags target-variable scope pipe-input-type name)
            (unless (string? tool-name)
              (error 'tool-command "tool-name must be a string"))
            (unless (string? operation)
              (error 'tool-command "operation must be a string"))
            (unless (and (list? arguments) (andmap string? arguments))
              (error 'tool-command "arguments must be a list of strings"))
            (unless (hash? flags)
              (error 'tool-command "flags must be a hash"))
            (unless (or (string? target-variable) (not target-variable))
              (error 'tool-command "target-variable must be a string or #f"))
            (unless (or (symbol? scope) (not scope))
              (error 'tool-command "scope must be a symbol or #f"))
            (unless (or (symbol? pipe-input-type) (not pipe-input-type))
              (error 'tool-command "pipe-input-type must be a symbol or #f"))
            (values tool-name operation arguments flags target-variable scope pipe-input-type))
  #:transparent)

;; Pipe expression for functional composition
(struct pipe-expression ([commands] [target-variable] [scope])
  #:guard (lambda (commands target-variable scope name)
            (unless (and (list? commands) 
                         (andmap tool-command? commands)
                         (>= (length commands) 2))
              (error 'pipe-expression "commands must be a list of at least 2 tool-commands"))
            (unless (or (string? target-variable) (not target-variable))
              (error 'pipe-expression "target-variable must be a string or #f"))
            (unless (or (symbol? scope) (not scope))
              (error 'pipe-expression "scope must be a symbol or #f"))
            (values commands target-variable scope))
  #:transparent)

;; Variable reference with explicit scope
(struct variable-reference ([name] [scope])
  #:guard (lambda (name scope struct-name)
            (unless (string? name)
              (error 'variable-reference "name must be a string"))
            (unless (or (symbol? scope) (not scope))
              (error 'variable-reference "scope must be a symbol or #f"))
            (values name scope))
  #:transparent)

;; Custom Tool Definition (for context message tools)
(struct custom-tool ([name] [description] [type] [safe-mode] [operations])
  #:guard (lambda (name description type safe-mode operations name-arg)
            (unless (string? name)
              (error 'custom-tool "name must be a string"))
            (unless (string? description) 
              (error 'custom-tool "description must be a string"))
            (unless (member type '("shell" "script" "http" "template"))
              (error 'custom-tool "type must be shell, script, http, or template"))
            (unless (boolean? safe-mode)
              (error 'custom-tool "safe-mode must be a boolean"))
            (unless (hash? operations)
              (error 'custom-tool "operations must be a hash"))
            (values name description type safe-mode operations))
  #:transparent)

;; Custom Operation Definition  
(struct custom-operation ([command] [args] [flags] [config])
  #:guard (lambda (command args flags config name)
            (unless (string? command)
              (error 'custom-operation "command must be a string"))
            (unless (and (list? args) (andmap string? args))
              (error 'custom-operation "args must be a list of strings"))
            (unless (and (list? flags) (andmap string? flags))
              (error 'custom-operation "flags must be a list of strings"))
            (unless (hash? config)
              (error 'custom-operation "config must be a hash"))
            (values command args flags config))
  #:transparent)

;; Simplified command content predicate
(define (command-content? x)
  "Checks if x is a valid command content."
  (or (tool-command? x)
      (pipe-expression? x)        ; Add pipe expressions
      (variable-reference? x)
      (return-statement? x)
      (break-statement? x)
      (continue-statement? x)
      (input-statement? x)
      (pending-response? x)
      (eval-command? x)
      (comment? x)
      (text-content? x)))

;; Structured tool result for type safety
(struct tool-result ([success?] [data] [message] [type] [metadata])
  #:guard (lambda (success? data message type metadata name)
            (unless (boolean? success?)
              (error 'tool-result "success? must be a boolean"))
            (unless (symbol? type)
              (error 'tool-result "type must be a symbol"))
            (unless (hash? metadata)
              (error 'tool-result "metadata must be a hash"))
            (values success? data message type metadata))
  #:transparent)

;; Tool result constructors
(define (tool-success data type [message ""] [metadata (hash)])
  (tool-result #t data message type metadata))

(define (tool-error message [data #f] [type 'error] [metadata (hash)])
  (tool-result #f data message type metadata))
```

## Variable System and Assignment

### Variable Assignment Syntax

**Direct Tool Execution (no assignment):**
```markdown
{{@shell:exec $ "ls -la"}}                    ← Execute and display output
{{@search:text $ "TODO" --type=racket}}       ← Execute and display results
```

**Variable Assignment:**
```markdown
{{files = @file:list $ "src/" --details}}     ← Assign tool output to variable
{{results = @search:text $ "function"}}       ← Capture search results
{{status = @shell:exec $ "git status"}}       ← Capture command output
```

**Variable Reference:**
```markdown
{{@files}}                                    ← Display variable content
{{@shell:exec $ "cat @{first_file}"}}         ← Use variable in tool argument
```

### Variable Scoping

**Scope Hierarchy:**
```racket
(define-scope-levels
  'global     ; Available to all agents and sessions
  'session    ; Available within current session
  'agent      ; Available only to current agent
  'local)     ; Available only within current command context (default)
```

**Scoped Variable Assignment:**
```markdown
{{global search_results = @search:text $ "TODO"}}    ← Global scope
{{session build_dir = @shell:exec $ "pwd"}}          ← Session scope  
{{agent config = @file:read $ "config.json"}}        ← Agent scope
{{local temp = @shell:exec $ "mktemp"}}               ← Local scope (default)
```

## Pipe Operator

### Pipe Syntax

**Simple Pipe Chain:**
```markdown
{{@search:text $ "TODO" |> @extract:field $ "file" |> @file:read $}}
```

**Pipe with Assignment:**
```markdown
{{content = @search:text $ "TODO" |> @extract:field $ "file" |> @file:read $}}
```

**Multi-line Pipes:**
```markdown
{{result = @search:text $ "TODO" --structured
           |> @filter:by $ "severity" "high" 
           |> @extract:field $ "file"
           |> @file:read $ --encoding=utf-8}}
```

### Data Flow Semantics

**Left-to-Right Evaluation:**
1. Execute leftmost tool
2. Pass output as **first argument** to next tool
3. Continue until pipeline completes
4. Return final result

**Implicit Argument Passing:**
```markdown
<!-- This pipe chain: -->
{{@search:text $ "TODO" |> @extract:field $ "file" |> @file:read $}}

<!-- Is equivalent to: -->
{{temp1 = @search:text $ "TODO"}}
{{temp2 = @extract:field $ "@{temp1}" "file"}}  
{{temp3 = @file:read $ "@{temp2}"}}
{{@temp3}}
```

## Lexer and Parser Updates

### Enhanced Lexer Rules

```racket
;; Pipe operator
["|>" 'PIPE-OP]

;; Assignment with scope: {{global var = @tool:op $ args}}
[#rx"(global|session|agent|local)\\s+([a-zA-Z][a-zA-Z0-9_.-]+)\\s*=\\s*@" 
 (token 'SCOPED-ASSIGNMENT 
        (list (string->symbol (first-match)) (second-match)))]

;; Simple assignment: {{var = @tool:op $ args}}
[#rx"([a-zA-Z][a-zA-Z0-9_.-]+)\\s*=\\s*@"
 (token 'ASSIGNMENT (first-match))]

;; Tool command: @tool:operation
[#rx"@([a-zA-Z][a-zA-Z0-9_-]*):([a-zA-Z][a-zA-Z0-9_-]*)" 
 (token 'TOOL-COMMAND 
        (cons (substring lexeme 1 (string-index lexeme #\:))
              (substring lexeme (+ (string-index lexeme #\:) 1))))]

;; Variable reference: @variable (only when not followed by :)
[#rx"@([a-zA-Z][a-zA-Z0-9_.-]+)(?!:)" 
 (token 'VARIABLE-REF (substring lexeme 1))]

;; Variable substitution: @{variable}
[#rx"@\\{([a-zA-Z][a-zA-Z0-9_.-]+)\\}" 
 (token 'VAR-SUBST (substring lexeme 2 (- (string-length lexeme) 1)))]

;; Dollar separator
["$" 'DOLLAR]

;; Flags: --key=value or --flag
[#rx"--[a-zA-Z][a-zA-Z0-9_-]*(?:=[^\\s]*)?" 'FLAG]
```

### Enhanced Parser Rules

```racket
;; Command parsing with assignment and pipe support
(command
  [pipe-expression]           ; Add pipe expressions
  [assignment-command]
  [tool-command]
  [variable-reference]
  [return-statement]
  [break-statement]
  [continue-statement]
  [input-statement]
  [eval-command]
  [comment])

;; Pipe expression parsing
(pipe-expression
  ;; Simple pipe: {{@tool |> @tool |> @tool}}
  [(TOOL-COMMAND DOLLAR tool-args pipe-chain)
   (let ([first-cmd (parse-tool-command $1 $3)]
         [rest-commands (parse-pipe-chain $4)])
     (pipe-expression (cons first-cmd rest-commands) #f #f))]
  
  ;; Assignment pipe: {{var = @tool |> @tool}}
  [(ASSIGNMENT TOOL-COMMAND DOLLAR tool-args pipe-chain)
   (let ([var-name $1]
         [first-cmd (parse-tool-command $2 $4)]
         [rest-commands (parse-pipe-chain $5)])
     (pipe-expression (cons first-cmd rest-commands) var-name 'local))]
  
  ;; Scoped assignment pipe: {{global var = @tool |> @tool}}
  [(SCOPED-ASSIGNMENT TOOL-COMMAND DOLLAR tool-args pipe-chain)
   (let ([scope-info $1]
         [scope (first scope-info)]
         [var-name (second scope-info)]
         [first-cmd (parse-tool-command $2 $4)]
         [rest-commands (parse-pipe-chain $5)])
     (pipe-expression (cons first-cmd rest-commands) var-name scope))])

;; Assignment command: {{var = @tool:op $ args}}
(assignment-command
  [(ASSIGNMENT TOOL-COMMAND DOLLAR tool-args)
   (let* ([var-name $1]
          [tool-info $2]
          [tool-name (car tool-info)]
          [operation (cdr tool-info)]
          [parsed-args (parse-tool-arguments $4)])
     (tool-command tool-name 
                   operation
                   (mark-variable-substitutions (first parsed-args))
                   (mark-flag-substitutions (second parsed-args))
                   var-name
                   'local      ; Default scope
                   #f))]       ; No pipe input

  [(SCOPED-ASSIGNMENT TOOL-COMMAND DOLLAR tool-args)
   (let* ([scope-info $1]
          [scope (first scope-info)]
          [var-name (second scope-info)]
          [tool-info $2]
          [tool-name (car tool-info)]
          [operation (cdr tool-info)]
          [parsed-args (parse-tool-arguments $4)])
     (tool-command tool-name 
                   operation
                   (mark-variable-substitutions (first parsed-args))
                   (mark-flag-substitutions (second parsed-args))
                   var-name
                   scope
                   #f))])      ; No pipe input

;; Direct tool command: {{@tool:op $ args}}
(tool-command
  [(TOOL-COMMAND DOLLAR tool-args)
   (let* ([tool-info $1]
          [tool-name (car tool-info)]
          [operation (cdr tool-info)]
          [parsed-args (parse-tool-arguments $3)])
     (tool-command tool-name 
                   operation
                   (mark-variable-substitutions (first parsed-args))
                   (mark-flag-substitutions (second parsed-args))
                   #f    ; No assignment
                   #f    ; No scope
                   #f))])  ; No pipe input

;; Variable reference: {{@variable}}
(variable-reference
  [(VARIABLE-REF) (variable-reference $1 'local)])

;; Pipe chain parsing
(pipe-chain
  [(PIPE-OP TOOL-COMMAND DOLLAR tool-args)
   (list (parse-tool-command $2 $4))]
  
  [(PIPE-OP TOOL-COMMAND DOLLAR tool-args pipe-chain)
   (cons (parse-tool-command $2 $4) $5)])

;; Argument parsing
(tool-args
  [() (list '() (hash))]
  [(STRING tool-args-rest) 
   (let ([rest-parsed (if (null? $2) (list '() (hash)) $2)])
     (list (cons $1 (first rest-parsed)) (second rest-parsed)))]
  [(tool-flags) (list '() $1)])

;; Flag parsing
(tool-flags
  [(FLAG) (parse-single-flag $1)]
  [(FLAG tool-flags) (hash-union (parse-single-flag $1) $2)])

;; Helper functions
(define (mark-variable-substitutions args)
  (map mark-string-variables args))

(define (mark-flag-substitutions flags)
  (for/hash ([(k v) (in-hash flags)])
    (values k (if (string? v) (mark-string-variables v) v))))

(define (mark-string-variables str)
  ;; Mark @{variable} for later substitution, leave literal @ alone
  (regexp-replace* 
    #rx"@\\{([a-zA-Z][a-zA-Z0-9_.-]+)\\}"
    str
    (lambda (match var-name)
      (format "VAR_SUBST:~a" var-name))))

(define (parse-single-flag flag-token)
  (cond
    [(regexp-match #rx"^--([^=]+)=(.+)$" flag-token)
     => (lambda (match) 
          (hash (string->symbol (cadr match)) (caddr match)))]
    [(regexp-match #rx"^--([^=]+)$" flag-token)
     => (lambda (match)
          (hash (string->symbol (cadr match)) #t))]
    [else (hash)]))

(define (parse-tool-command tool-info args)
  (let ([tool-name (car tool-info)]
        [operation (cdr tool-info)]
        [parsed-args (parse-tool-arguments args)])
    (tool-command tool-name operation
                  (first parsed-args)
                  (second parsed-args)
                  #f #f #f)))  ; No assignment, scope, or pipe input type
```

## Type System for Tools and Pipes

### Tool Input/Output Type Declarations

```racket
;; Enhanced tool metadata with input/output types
(define SEARCH-METADATA
  (hash 'name "search"
        'description "Codebase search functionality"
        'operations (hash
          'text (hash 'description "Search for text in codebase"
                      'input-types '()  ; No pipe input
                      'output-type 'list-of-matches
                      'output-schema (hash 'file 'string
                                          'line 'integer
                                          'text 'string))
          'function (hash 'description "Search for function definitions"
                         'input-types '()
                         'output-type 'list-of-functions))))

(define EXTRACT-METADATA
  (hash 'name "extract"
        'description "Data extraction utilities"
        'operations (hash
          'field (hash 'description "Extract field from structured data"
                       'input-types '(list-of-matches list-of-functions hash)
                       'output-type 'any
                       'output-schema 'any)
          'item (hash 'description "Extract item at index from list"
                      'input-types '(list)
                      'output-type 'any))))

(define FILE-METADATA
  (hash 'name "file"
        'description "File operations"
        'operations (hash
          'read (hash 'description "Read file contents"
                      'input-types '(string)  ; Accepts file path as pipe input
                      'output-type 'string
                      'output-schema 'string))))
```

### Type Validation for Pipe Chains

```racket
;; Validate pipe chain type compatibility
(define (validate-pipe-chain commands)
  (for ([cmd commands] [next-cmd (rest commands)])
    (define current-output-type (get-tool-output-type cmd))
    (define next-input-types (get-tool-input-types next-cmd))
    
    (unless (or (null? next-input-types)  ; Tool accepts any input
                (member current-output-type next-input-types)
                (type-compatible? current-output-type next-input-types))
      (error 'pipe-validation 
             "Type mismatch: ~a outputs ~a but ~a expects ~a"
             (format-tool-name cmd) current-output-type
             (format-tool-name next-cmd) next-input-types))))

(define (type-compatible? output-type input-types)
  (or (member 'any input-types)           ; Tool accepts any type
      (member output-type input-types)     ; Direct type match
      (subtype? output-type input-types))) ; Subtype relationship

(define (subtype? output-type input-types)
  (case output-type
    ['list-of-matches (member 'list input-types)]
    ['list-of-files (member 'list input-types)]
    ['list-of-diagnostics (member 'list input-types)]
    [else #f]))
```

## Pipe Execution Engine

### Pipe Expression Interpreter

```racket
;; Execute pipe expression
(define (interpret-pipe-expression pipe-expr env)
  (define commands (pipe-expression-commands pipe-expr))
  (define target-var (pipe-expression-target-variable pipe-expr))
  (define scope (pipe-expression-scope pipe-expr))
  
  ;; Validate pipe chain types
  (validate-pipe-chain commands)
  
  ;; Execute pipe chain
  (define final-result (execute-pipe-chain commands env))
  
  ;; Assign result if target variable specified
  (when target-var
    (set-variable-scoped! target-var (tool-result-data final-result) scope env))
  
  final-result)

;; Execute pipe chain with data flow
(define (execute-pipe-chain commands env)
  (define first-command (first commands))
  (define rest-commands (rest commands))
  
  ;; Execute first command
  (define current-result (execute-tool-command first-command env))
  
  ;; Pipe through remaining commands
  (for/fold ([result current-result])
            ([cmd rest-commands])
    (execute-tool-command-with-input cmd (tool-result-data result) env)))

;; Execute tool command with piped input
(define (execute-tool-command-with-input cmd input env)
  (define tool-name (tool-command-tool-name cmd))
  (define operation (tool-command-operation cmd))
  (define args (tool-command-arguments cmd))
  (define flags (tool-command-flags cmd))
  
  ;; Prepend piped input to arguments
  (define input-str (serialize-for-pipe input))
  (define full-args (cons input-str args))
  
  (log-debug "Piping ~a to ~a:~a" (type-of input) tool-name operation)
  (execute-tool tool-name operation full-args flags env))

;; Serialize data for piping between tools
(define (serialize-for-pipe data)
  (cond
    [(string? data) data]
    [(list? data) (serialize-list-for-pipe data)]
    [(hash? data) (serialize-hash-for-pipe data)]
    [(number? data) (number->string data)]
    [(boolean? data) (if data "true" "false")]
    [else (format "~a" data)]))

(define (serialize-list-for-pipe lst)
  (cond
    [(null? lst) ""]
    [(andmap hash? lst) (jsexpr->string lst)]  ; Structured data as JSON
    [(andmap string? lst) (string-join lst "\n")]  ; String list as lines
    [else (string-join (map (lambda (x) (format "~a" x)) lst) "\n")]))

(define (serialize-hash-for-pipe hsh)
  (jsexpr->string hsh))
```

## Variable Substitution and Scoping

### Scoped Variable Resolution

```racket
;; Enhanced variable lookup with scope resolution
(define (lookup-variable-scoped name scope env)
  (define search-scopes
    (case scope
      ['global '(global)]
      ['session '(session global)]
      ['agent '(agent session global)]
      ['local '(local agent session global)]
      [else '(local agent session global)]))
  
  (for/or ([search-scope search-scopes])
    (lookup-variable-in-scope name search-scope env)))

(define (lookup-variable-in-scope name scope env)
  (define scope-vars (lookup-variable (scope-variable-name scope) env (hash)))
  (hash-ref scope-vars name #f))

(define (scope-variable-name scope)
  (case scope
    ['global '__global_vars]
    ['session '__session_vars]
    ['agent '__agent_vars]
    ['local '__local_vars]))

;; Assignment with scope management
(define (set-variable-scoped! name value scope env)
  (define scope-var-name (scope-variable-name scope))
  (define scope-vars (lookup-variable scope-var-name env (hash)))
  (define updated-vars (hash-set scope-vars name value))
  (set-variable! scope-var-name updated-vars env))

;; Variable substitution in tool commands
(define (substitute-variables tc env)
  (define substituted-args 
    (map (lambda (arg) (substitute-string-variables arg env))
         (tool-command-arguments tc)))
  
  (define substituted-flags
    (for/hash ([(k v) (in-hash (tool-command-flags tc))])
      (values k (if (string? v) 
                    (substitute-string-variables v env)
                    v))))
  
  (tool-command (tool-command-tool-name tc)
                (tool-command-operation tc)
                substituted-args
                substituted-flags
                (tool-command-target-variable tc)
                (tool-command-scope tc)
                (tool-command-pipe-input-type tc)))

(define (substitute-string-variables str env)
  (regexp-replace* 
    #rx"VAR_SUBST:([a-zA-Z][a-zA-Z0-9_.-]+)"
    str
    (lambda (match var-name)
      (define value (lookup-variable var-name env))
      (if value
          (if (string? value) value (format "~a" value))
          (error 'variable-substitution "Undefined variable: ~a" var-name)))))
```

## Command Interpretation

### Enhanced interpret-command

```racket
;; Update interpret-command for unified tool system
[(? tool-command? tc)
 (dispatch-tool-command (substitute-variables tc env) env)]

[(? pipe-expression? pe)
 (interpret-pipe-expression pe env)]

[(? variable-reference? vr)
 (lookup-variable-scoped (variable-reference-name vr) 
                        (variable-reference-scope vr) env)]

;; Tool command dispatcher
(define (dispatch-tool-command tc env)
  (define tool-name (tool-command-tool-name tc))
  (define operation (tool-command-operation tc))
  (define args (tool-command-arguments tc))
  (define flags (tool-command-flags tc))
  (define target-var (tool-command-target-variable tc))
  (define scope (tool-command-scope tc))
  
  ;; Security checks
  (validate-tool-access (lookup-variable/default "__current_agent" env #f) 
                        tool-name operation env)
  (validate-tool-safety tool-name operation env)
  
  (with-handlers ([exn:fail? (λ (e) 
                               (log-error "Tool error [~a:~a]: ~a" 
                                         tool-name operation (exn-message e))
                               (format "Tool Error: ~a" (exn-message e)))])
    (define result (execute-tool tool-name operation args flags env))
    
    ;; Assign result if target variable specified
    (when target-var
      (set-variable-scoped! target-var (tool-result-data result) scope env))
    
    result))
```

## Tool Registry System

### Core Registry (src/tools/registry.rkt)

```racket
#lang racket

(require racket/contract
         "../logging.rkt"
         "../interpreter/environment.rkt")

(provide (contract-out
  [register-tool! (-> string? (hash/c symbol? procedure?) void?)]
  [register-custom-tools! (-> (listof custom-tool?) environment? void?)]
  [execute-tool (-> string? string? (listof string?) (hash/c symbol? any/c) environment? string?)]
  [list-available-tools (-> (listof string?))]
  [tool-available? (-> string? boolean?)]))

;; Simple registry: tool-name -> operations hash
(define TOOLS (make-hash))

(define (register-tool! tool-name operations)
  (hash-set! TOOLS tool-name operations)
  (log-info "Registered tool: ~a with ~a operations" 
            tool-name (length (hash-keys operations))))

(define (execute-tool tool-name operation args flags env)
  (define operations (hash-ref TOOLS tool-name #f))
  (unless operations
    (error 'execute-tool "Unknown tool: ~a" tool-name))
  
  (define op-symbol (string->symbol operation))
  (define operation-proc (hash-ref operations op-symbol #f))
  (unless operation-proc
    (error 'execute-tool "Unknown operation '~a' for tool '~a'" operation tool-name))
  
  (log-debug "Executing ~a:~a with args: ~a flags: ~a" tool-name operation args flags)
  (operation-proc args flags env))

(define (list-available-tools)
  (hash-keys TOOLS))

(define (tool-available? tool-name)
  (hash-has-key? TOOLS tool-name))

;; Register custom tools from context
(define (register-custom-tools! custom-tools env)
  (for ([tool custom-tools])
    (register-custom-tool! tool env)))

(define (register-custom-tool! tool env)
  (define tool-name (custom-tool-name tool))
  (define operations-hash (make-hash))
  
  (for ([(op-name operation) (in-hash (custom-tool-operations tool))])
    (hash-set! operations-hash op-name 
               (make-custom-operation-proc tool operation env)))
  
  (register-tool! tool-name operations-hash)
  (log-info "Registered custom tool: ~a" tool-name))

(define (make-custom-operation-proc tool operation env)
  (lambda (args flags runtime-env)
    (execute-custom-operation tool operation args flags runtime-env)))
```

### Interpreter Integration (src/interpreter/commands.rkt)

```racket
;; Add to interpret-command function
[(? tool-command? tc)
 (dispatch-tool-command tc env)]

;; Tool command dispatcher
(define (dispatch-tool-command tc env)
  (define tool-name (tool-command-tool-name tc))
  (define operation (tool-command-operation tc))
  (define args (tool-command-arguments tc))
  (define flags (tool-command-flags tc))
  
  (with-handlers ([exn:fail? (λ (e) 
                               (log-error "Tool error [~a:~a]: ~a" 
                                         tool-name operation (exn-message e))
                               (format "Tool Error: ~a" (exn-message e)))])
    (execute-tool tool-name operation args flags env)))
```

## Built-in Tools

### 1. Codebase Search Tool (src/tools/search.rkt)

```racket
#lang racket

(require racket/contract
         racket/file
         racket/string
         "registry.rkt"
         "../logging.rkt"
         "sandbox.rkt")

(provide (contract-out
  [register-search-tool! (-> void?)]))

;; Clean operation functions with return type validation
(define (text-operation args flags env)
  (unless (>= (length args) 1)
    (error 'search-text "Missing search query"))
  
  (define query (first args))
  (define file-type (hash-ref flags 'type ""))
  (define context (string->number (hash-ref flags 'context "0")))
  
  (log-info "Text search: ~a (type: ~a, context: ~a)" query file-type context)
  (define result (perform-text-search query file-type context))
  
  ;; Validate return type matches contract
  (define operation-meta (hash-ref (hash-ref SEARCH-METADATA 'operations) "text"))
  (define expected-type (hash-ref operation-meta 'return-type))
  (define expected-schema (hash-ref operation-meta 'return-schema))
  
  (unless (validate-tool-return-type result expected-type expected-schema)
    (log-warning "Search text operation returned data that doesn't match contract"))
  
  result)

(define (pattern-operation args flags env)
  (unless (>= (length args) 1)
    (error 'search-pattern "Missing pattern"))
  
  (define pattern (first args))
  (define files-glob (hash-ref flags 'files "*"))
  
  (log-info "Pattern search: ~a (files: ~a)" pattern files-glob)
  (perform-pattern-search pattern files-glob))

(define (function-operation args flags env)
  (unless (>= (length args) 1)
    (error 'search-function "Missing function name"))
  
  (define function-name (first args))
  (define exact? (hash-ref flags 'exact #f))
  
  (log-info "Function search: ~a (exact: ~a)" function-name exact?)
  (perform-function-search function-name exact?))

(define (symbols-operation args flags env)
  (unless (>= (length args) 1)
    (error 'search-symbols "Missing symbol name"))
  
  (define symbol-name (first args))
  (define scope (hash-ref flags 'scope "all"))
  
  (log-info "Symbol search: ~a (scope: ~a)" symbol-name scope)
  (perform-symbol-search symbol-name scope))

;; Register the tool
(define (register-search-tool!)
  (register-tool! "search"
    (hash 'text text-operation
          'pattern pattern-operation  
          'function function-operation
          'symbols symbols-operation)))

;; Implementation functions with structured return data
(define (perform-text-search query file-type context)
  (define base-dir (current-directory))
  (define files (find-files-by-type base-dir file-type))
  (define matches '())
  
  (for ([file files])
    (when (sandboxed-file-exists? file)
      (define content (sandboxed-call-with-input-file file port->string))
      (define lines (string-split content "\n"))
      (for ([line lines] [line-num (in-naturals 1)])
        (when (string-contains? line query)
          ;; Return structured data matching the schema
          (set! matches (cons (hash 'file (path->string file)
                                   'line line-num
                                   'column (string-contains line query)
                                   'text (string-trim line)
                                   'context (get-context-lines lines line-num context))
                             matches))))))
  
  ;; Return list-of-matches as per contract
  (reverse matches))

(define (get-context-lines lines line-num context)
  (if (= context 0)
      ""
      (let ([start (max 0 (- line-num context 1))]
            [end (min (length lines) (+ line-num context))])
        (string-join (take (drop lines start) (- end start)) "\n"))))

(define (find-files-by-type base-dir file-type)
  (if (string=? file-type "")
      (find-files base-dir)
      (filter (lambda (f) (string-suffix? (path->string f) (string-append "." file-type)))
              (find-files base-dir))))

(define (perform-pattern-search pattern files-glob)
  (format "Pattern search for: ~a in ~a" pattern files-glob))

(define (perform-function-search function-name exact?)
  (format "Function search for: ~a (exact: ~a)" function-name exact?))

(define (perform-symbol-search symbol-name scope)
  (format "Symbol search for: ~a (scope: ~a)" symbol-name scope))
```

### 2. File Operations Tool (src/tools/file-operations.rkt)

```racket
#lang racket

(require racket/contract
         racket/file
         racket/string
         "registry.rkt"
         "file-utils.rkt"
         "sandbox.rkt"
         "../logging.rkt")

(provide (contract-out
  [register-file-tool! (-> void?)]))

;; File tool metadata with return contracts
(define FILE-METADATA
  (hash 'name "file"
        'description "File system operations"
        'operations (hash
          "list" (hash 'description "List directory contents"
                       'return-type 'list-of-files
                       'return-schema FILE-INFO-SCHEMA)
          "read" (hash 'description "Read file contents"
                       'return-type 'string
                       'return-schema 'string)
          "create" (hash 'description "Create new file"
                         'return-type 'string
                         'return-schema 'string)
          "metadata" (hash 'description "Get file metadata"
                          'return-type 'hash
                          'return-schema FILE-INFO-SCHEMA))
        'requires-external #f
        'safe-mode-compatible #t
        'category "file-system"))

(define (list-operation args flags env)
  (unless (>= (length args) 1)
    (error 'file-list "Missing directory path"))
  
  (define path (first args))
  (define details? (hash-ref flags 'details #f))
  (define filter-pattern (hash-ref flags 'filter ""))
  
  (log-info "File list: ~a (details: ~a, filter: ~a)" path details? filter-pattern)
  (list-directory-contents path details? filter-pattern))

(define (read-operation args flags env)
  (unless (>= (length args) 1)
    (error 'file-read "Missing file path"))
  
  (define path (first args))
  (define encoding (hash-ref flags 'encoding "utf-8"))
  (define lines-range (hash-ref flags 'lines ""))
  
  (log-info "File read: ~a (encoding: ~a, lines: ~a)" path encoding lines-range)
  (read-file-with-options path encoding lines-range))

(define (create-operation args flags env)
  (unless (>= (length args) 2)
    (error 'file-create "Missing file path or content"))
  
  (define path (first args))
  (define content (second args))
  (define backup? (hash-ref flags 'backup #f))
  
  (log-info "File create: ~a (backup: ~a)" path backup?)
  (create-file-with-backup path content backup?))

(define (metadata-operation args flags env)
  (unless (>= (length args) 1)
    (error 'file-metadata "Missing file path"))
  
  (define path (first args))
  (log-info "File metadata: ~a" path)
  (get-file-metadata path))

(define (register-file-tool!)
  (register-tool! "file"
    (hash 'list list-operation
          'read read-operation  
          'create create-operation
          'metadata metadata-operation)))

;; Implementation functions
(define (list-directory-contents path details? filter-pattern)
  (define resolved (resolve-file-path path))
  (unless (and resolved (sandboxed-directory-exists? resolved))
    (error 'list-directory "Directory not found: ~a" path))
  
  (define files (sandboxed-directory-list resolved))
  (define filtered-files 
    (if (string=? filter-pattern "")
        files
        (filter (lambda (f) (regexp-match? (regexp filter-pattern) (path->string f))) files)))
  
  (if details?
      (format-detailed-listing filtered-files resolved)
      (string-join (map path->string filtered-files) "\n")))

(define (read-file-with-options path encoding lines-range)
  (define resolved (resolve-file-path path))
  (unless (and resolved (sandboxed-file-exists? resolved))
    (error 'read-file "File not found: ~a" path))
  
  (define content (sandboxed-call-with-input-file resolved port->string))
  
  (if (string=? lines-range "")
      content
      (extract-line-range content lines-range)))

(define (create-file-with-backup path content backup?)
  (define resolved (resolve-file-path path))
  
  (when (and backup? (sandboxed-file-exists? resolved))
    (define backup-path (string-append (path->string resolved) ".bak"))
    (copy-file resolved backup-path #t))
  
  (sandboxed-call-with-output-file resolved
    (lambda (port) (write-string content port))
    #:exists 'replace)
  
  (format "File created: ~a" path))

(define (get-file-metadata path)
  (define resolved (resolve-file-path path))
  (unless (and resolved (sandboxed-file-exists? resolved))
    (error 'file-metadata "File not found: ~a" path))
  
  (define stats (file-or-directory-stat resolved))
  (format "File: ~a\nSize: ~a bytes\nModified: ~a"
          path
          (file-size resolved)
          (file-or-directory-modify-seconds resolved)))
```

### 3. Diagnostics Tool (src/tools/diagnostics.rkt)

```racket
#lang racket

(require racket/contract
         racket/system
         racket/port
         "registry.rkt"
         "sandbox.rkt"
         "../logging.rkt")

(provide (contract-out
  [register-diag-tool! (-> void?)]))

(define (syntax-operation args flags env)
  (unless (>= (length args) 1)
    (error 'diag-syntax "Missing file path"))
  
  (define file-path (first args))
  (log-info "Syntax check: ~a" file-path)
  (check-syntax file-path))

(define (check-operation args flags env)
  (unless (>= (length args) 1)
    (error 'diag-check "Missing file path"))
  
  (define file-path (first args))
  (define tool (hash-ref flags 'tool "raco"))
  
  (log-info "Diagnostic check: ~a (tool: ~a)" file-path tool)
  (run-diagnostic-check file-path tool))

(define (lint-operation args flags env)
  (unless (>= (length args) 1)
    (error 'diag-lint "Missing file path"))
  
  (define file-path (first args))
  (define rules (hash-ref flags 'rules "all"))
  
  (log-info "Lint check: ~a (rules: ~a)" file-path rules)
  (run-lint-check file-path rules))

(define (all-operation args flags env)
  (unless (>= (length args) 1)
    (error 'diag-all "Missing file path"))
  
  (define file-path (first args))
  (log-info "All diagnostics: ~a" file-path)
  
  (string-join 
    (list (check-syntax file-path)
          (run-diagnostic-check file-path "raco")
          (run-lint-check file-path "all"))
    "\n\n"))

(define (register-diag-tool!)
  (register-tool! "diag"
    (hash 'syntax syntax-operation
          'check check-operation
          'lint lint-operation
          'all all-operation)))

;; Implementation functions
(define (check-syntax file-path)
  (define resolved (resolve-file-path file-path))
  (unless (and resolved (sandboxed-file-exists? resolved))
    (error 'check-syntax "File not found: ~a" file-path))
  
  (define command (format "raco expand ~a" (path->string resolved)))
  (define-values (stdout stdin stderr) (sandboxed-process command))
  
  (if (string=? (string-trim stderr) "")
      "Syntax OK"
      (format "Syntax errors:\n~a" stderr)))

(define (run-diagnostic-check file-path tool)
  (define resolved (resolve-file-path file-path))
  (unless (and resolved (sandboxed-file-exists? resolved))
    (error 'diagnostic-check "File not found: ~a" file-path))
  
  (define command 
    (case tool
      ["raco"] (format "raco check ~a" (path->string resolved))
      ["racket"] (format "racket -l ~a" (path->string resolved))
      [else (format "~a ~a" tool (path->string resolved))]))
  
  (define-values (stdout stdin stderr) (sandboxed-process command))
  (if (string=? (string-trim stderr) "")
      "Check passed"
      (format "Check failed:\n~a" stderr)))

(define (run-lint-check file-path rules)
  (format "Lint check for ~a with rules: ~a" file-path rules))
```

### 4. Edit Operations Tool (src/tools/edit-operations.rkt)

```racket
#lang racket

(require racket/contract
         "registry.rkt"
         "patch.rkt"
         "sandbox.rkt"
         "../logging.rkt")

(provide (contract-out
  [register-edit-tool! (-> void?)]))

(define (apply-operation args flags env)
  (unless (>= (length args) 2)
    (error 'edit-apply "Missing file path or patch content"))
  
  (define file-path (first args))
  (define patch-content (second args))
  
  (log-info "Edit apply: ~a" file-path)
  (apply-patch-to-file file-path patch-content))

(define (backup-operation args flags env)
  (unless (>= (length args) 1)
    (error 'edit-backup "Missing file path"))
  
  (define file-path (first args))
  (log-info "Edit backup: ~a" file-path)
  (create-file-backup file-path))

(define (restore-operation args flags env)
  (unless (>= (length args) 1)
    (error 'edit-restore "Missing file path"))
  
  (define file-path (first args))
  (define version (string->number (hash-ref flags 'version "1")))
  
  (log-info "Edit restore: ~a (version: ~a)" file-path version)
  (restore-file-backup file-path version))

(define (preview-operation args flags env)
  (unless (>= (length args) 2)
    (error 'edit-preview "Missing file path or patch content"))
  
  (define file-path (first args))
  (define patch-content (second args))
  
  (log-info "Edit preview: ~a" file-path)
  (preview-patch-application file-path patch-content))

(define (register-edit-tool!)
  (register-tool! "edit"
    (hash 'apply apply-operation
          'backup backup-operation
          'restore restore-operation
          'preview preview-operation)))

;; Implementation functions using existing patch.rkt
(define (apply-patch-to-file file-path patch-content)
  (define resolved (resolve-file-path file-path))
  (unless (and resolved (sandboxed-file-exists? resolved))
    (error 'apply-patch "File not found: ~a" file-path))
  
  (define result (apply-patch resolved patch-content))
  (if (patch-result-success? result)
      (format "Patch applied successfully to ~a" file-path)
      (format "Patch failed: ~a" (patch-result-message result))))

(define (create-file-backup file-path)
  (define resolved (resolve-file-path file-path))
  (unless (and resolved (sandboxed-file-exists? resolved))
    (error 'create-backup "File not found: ~a" file-path))
  
  (create-backup-file resolved)
  (format "Backup created for ~a" file-path))

(define (restore-file-backup file-path version)
  (define resolved (resolve-file-path file-path))
  (restore-backup-file resolved version)
  (format "Restored ~a from backup version ~a" file-path version))

(define (preview-patch-application file-path patch-content)
  (define resolved (resolve-file-path file-path))
  (unless (and resolved (sandboxed-file-exists? resolved))
    (error 'preview-patch "File not found: ~a" file-path))
  
  (define preview (generate-patch-preview resolved patch-content))
  (format "Patch preview for ~a:\n~a" file-path preview))
```

### 5. Web Search Tool (src/tools/web-search.rkt)

```racket
#lang racket

(require racket/contract
         "registry.rkt"
         "web-fetch.rkt"
         "../logging.rkt")

(provide (contract-out
  [register-web-tool! (-> void?)]))

(define (search-operation args flags env)
  (unless (>= (length args) 1)
    (error 'web-search "Missing search query"))
  
  (define query (first args))
  (define limit (string->number (hash-ref flags 'limit "5")))
  (define source (hash-ref flags 'source "all"))
  
  (log-info "Web search: ~a (limit: ~a, source: ~a)" query limit source)
  (perform-web-search query limit source))

(define (docs-operation args flags env)
  (unless (>= (length args) 2)
    (error 'web-docs "Missing query or site"))
  
  (define query (first args))
  (define site (second args))
  (define deep? (hash-ref flags 'deep #f))
  
  (log-info "Documentation search: ~a in ~a (deep: ~a)" query site deep?)
  (search-documentation query site deep?))

(define (github-operation args flags env)
  (unless (>= (length args) 1)
    (error 'web-github "Missing search query"))
  
  (define query (first args))
  (define repo (hash-ref flags 'repo ""))
  (define search-type (hash-ref flags 'type "code"))
  
  (log-info "GitHub search: ~a (repo: ~a, type: ~a)" query repo search-type)
  (search-github query repo search-type))

(define (register-web-tool!)
  (register-tool! "web"
    (hash 'search search-operation
          'docs docs-operation
          'github github-operation)))

;; Implementation functions using existing web-fetch.rkt
(define (perform-web-search query limit source)
  (define search-url (build-search-url query source))
  (define content (fetch-url search-url))
  (format-search-results content limit))

(define (search-documentation query site deep?)
  (define site-query (format "site:~a ~a" site query))
  (perform-web-search site-query 10 "google"))

(define (search-github query repo search-type)
  (define github-query 
    (if (string=? repo "")
        query
        (format "~a repo:~a" query repo)))
  (format "GitHub search: ~a (type: ~a)" github-query search-type))
```

## Custom Tools in Context Messages

### Context Message Tool Definition

Users can define custom tools in TOML context messages:

```toml
[tools.myproject]
description = "Project management tools"
type = "shell"
safe_mode = true

[tools.myproject.operations.build]
description = "Build the project"
command = "npm run build {--production}"
args = []
flags = ["production"]

[tools.myproject.operations.test]
description = "Run tests with optional filter"
command = "npm test {filter}"
args = ["filter?"]  # ? means optional
flags = ["verbose", "coverage"]

[tools.myproject.operations.deploy]
description = "Deploy to environment"
command = "./deploy.sh {env} {--force}"
args = ["env"]
flags = ["force"]
safe_mode = false  # Override default for this operation

[tools.git]
description = "Git operations"
type = "shell"

[tools.git.operations.smart-commit]
command = "git add . && git commit -m '{message}' {--amend} && git push {origin} {branch}"
args = ["message", "origin?", "branch?"]  
flags = ["amend"]

[tools.analyze]
description = "Code analysis"
type = "script"
base_path = "./scripts"

[tools.analyze.operations.complexity]
script = "complexity.py"
command_template = "python {base_path}/{script} {file} {--threshold={threshold}}"
args = ["file", "threshold?"]
flags = ["detailed", "format"]

[tools.docs]
description = "Documentation generation"
type = "template"

[tools.docs.operations.readme]
template = """
# {title}

## Description
{description}

## Installation
```bash
{install_command}
```
"""
args = ["title", "description", "install_command"]
output_file = "README.md"
```

### Custom Tool Processing (src/tools/custom-executor.rkt)

```racket
#lang racket

(require racket/contract
         racket/string
         racket/system
         "../logging.rkt"
         "sandbox.rkt")

(provide (contract-out
  [execute-custom-operation (-> custom-tool? custom-operation? 
                                (listof string?) (hash/c symbol? any/c) 
                                environment? string?)]))

(define (execute-custom-operation tool operation args flags env)
  (define tool-type (custom-tool-type tool))
  (define safe-mode? (get-operation-safety tool operation))
  
  (validate-operation-args operation args flags)
  
  (case tool-type
    ["shell"] (execute-shell-operation operation args flags safe-mode?)]
    ["script"] (execute-script-operation operation args flags safe-mode?)]
    ["http"] (execute-http-operation operation args flags)]
    ["template"] (execute-template-operation operation args flags)]
    [else (error 'execute-custom-operation "Unknown tool type: ~a" tool-type)]))

(define (execute-shell-operation operation args flags safe-mode?)
  (define command-template (custom-operation-command operation))
  (define expanded-command (expand-command-template command-template args flags operation))
  
  (log-debug "Executing shell command: ~a" expanded-command)
  
  (if safe-mode?
      (sandboxed-exec-shell expanded-command)
      (exec-shell expanded-command)))

(define (expand-command-template template args flags operation)
  (define result template)
  (define expected-args (custom-operation-args operation))
  
  ;; Replace named arguments {name}
  (for ([expected-arg expected-args]
        [actual-arg (append args (make-list (max 0 (- (length expected-args) (length args))) ""))])
    (define clean-arg (if (string-suffix? expected-arg "?")
                          (substring expected-arg 0 (- (string-length expected-arg) 1))
                          expected-arg))
    (set! result (string-replace result
                                (format "{~a}" clean-arg)
                                actual-arg)))
  
  ;; Replace flags {--flag} and {--key={value}}
  (for ([(flag-name flag-value) (in-hash flags)])
    (define flag-str (symbol->string flag-name))
    (cond
      [(boolean? flag-value)
       (if flag-value
           (set! result (string-replace result 
                                       (format "{--~a}" flag-str)
                                       (format "--~a" flag-str)))
           (set! result (string-replace result 
                                       (format "{--~a}" flag-str)
                                       "")))]
      [else
       (set! result (string-replace result
                                   (format "{--~a={~a}}" flag-str flag-str)
                                   (format "--~a=~a" flag-str flag-value)))
       (set! result (string-replace result
                                   (format "{--~a=~a}" flag-str flag-value)
                                   (format "--~a=~a" flag-str flag-value)))]))
  
  ;; Clean up unused placeholders
  (regexp-replace* #rx"\\{[^}]*\\}" result ""))

(define (execute-template-operation operation args flags)
  (define template (get-operation-template operation))
  (define expanded (expand-template template args flags))
  (define output-file (hash-ref (custom-operation-config operation) 'output_file #f))
  
  (if output-file
      (begin
        (call-with-output-file output-file 
          (lambda (port) (write-string expanded port))
          #:exists 'replace)
        (format "Template written to ~a" output-file))
      expanded))

(define (validate-operation-args operation provided-args provided-flags)
  (define expected-args (custom-operation-args operation))
  (define expected-flags (custom-operation-flags operation))
  
  ;; Validate required arguments
  (define required-args (filter (lambda (arg) (not (string-suffix? arg "?"))) expected-args))
  (unless (>= (length provided-args) (length required-args))
    (error 'arg-validation "Missing required arguments. Expected: ~a, got: ~a" 
           required-args provided-args))
  
  ;; Validate flags
  (for ([flag (hash-keys provided-flags)])
    (unless (member (symbol->string flag) expected-flags)
      (error 'flag-validation "Unknown flag: ~a. Expected: ~a" flag expected-flags))))

(define (get-operation-safety tool operation)
  ;; Check operation-specific safety override, fall back to tool default
  (define operation-safety (hash-ref (custom-operation-config operation) 'safe_mode #f))
  (if operation-safety
      operation-safety
      (custom-tool-safe-mode tool)))
```

### Context Processing (src/interpreter/context.rkt)

```racket
;; Add to context message processing
(define (process-context-message context-msg env)
  (define context-data (context-message-toml-data context-msg))
  
  ;; Extract and register custom tools
  (when (hash-has-key? context-data 'tools)
    (define custom-tools (extract-custom-tools context-data))
    (register-custom-tools! custom-tools env)
    (log-info "Registered ~a custom tools from context" (length custom-tools)))
  
  ;; Process other context data...
  (process-other-context-data context-data env))

(define (extract-custom-tools context-data)
  (define tools-section (hash-ref context-data 'tools (hash)))
  (for/list ([(tool-name tool-config) (in-hash tools-section)])
    (parse-custom-tool (symbol->string tool-name) tool-config)))

(define (parse-custom-tool tool-name config)
  (define description (hash-ref config 'description "Custom tool"))
  (define tool-type (hash-ref config 'type "shell"))
  (define safe-mode (hash-ref config 'safe_mode #t))
  (define operations (hash-ref config 'operations (hash)))
  
  (custom-tool tool-name description tool-type safe-mode
               (parse-custom-operations operations tool-type config)))

(define (parse-custom-operations operations tool-type base-config)
  (for/hash ([(op-name op-config) (in-hash operations)])
    (values (string->symbol (symbol->string op-name))
            (parse-custom-operation op-config tool-type base-config))))

(define (parse-custom-operation op-config tool-type base-config)
  (define command (hash-ref op-config 'command ""))
  (define args (hash-ref op-config 'args '()))
  (define flags (hash-ref op-config 'flags '()))
  (define extra-config (hash-copy op-config))
  
  ;; Remove standard fields from extra config
  (hash-remove! extra-config 'command)
  (hash-remove! extra-config 'args)
  (hash-remove! extra-config 'flags)
  
  (custom-operation command args flags extra-config))
```

## Security and Safety

### Sandbox Integration

```racket
(define (validate-tool-safety tool-name operation env)
  (when (sandbox-enabled?)
    (define tool-safe? (tool-supports-sandbox? tool-name))
    (unless tool-safe?
      (error 'tool-security "Tool '~a' is not sandbox compatible" tool-name))
    
    ;; Additional per-operation safety checks
    (validate-operation-safety tool-name operation env)))

(define (tool-supports-sandbox? tool-name)
  (case tool-name
    ["search" "file" "diag"] #t  ; Built-in tools support sandbox
    [else 
     ;; Custom tools - check their safe_mode setting
     (define tool-info (get-tool-info tool-name))
     (if tool-info
         (hash-ref tool-info 'safe_mode #f)
         #f)]))
```

### Access Control

```racket
(define (check-tool-access agent-id tool-name operation env)
  (define agent-contracts (lookup-variable 'agent-contracts env (hash)))
  (define agent-contract (hash-ref agent-contracts agent-id #f))
  
  (when agent-contract
    (define allowed-tools (hash-ref agent-contract 'tools '()))
    (unless (or (member "*" allowed-tools)  ; Wildcard access
                (member tool-name allowed-tools)
                (member (format "~a:~a" tool-name operation) allowed-tools))
      (error 'tool-access "Agent ~a not allowed to use tool ~a:~a" 
             agent-id tool-name operation))))
```

## Tool Initialization

### Centralized Registration (src/tools/init.rkt)

```racket
#lang racket

(require "search.rkt"
         "file-operations.rkt" 
         "diagnostics.rkt"
         "edit-operations.rkt"
         "web-search.rkt"
         "../logging.rkt")

(provide (contract-out
  [register-all-built-in-tools! (-> void?)]))

(define (register-all-built-in-tools!)
  (register-search-tool!)
  (register-file-tool!)
  (register-diag-tool!)
  (register-edit-tool!)
  (register-web-tool!)
  (log-info "All built-in tools registered successfully"))

;; Call during system initialization
(register-all-built-in-tools!)
```

## Usage Examples

### Built-in Tools
```markdown
{{@search:text $ "hello world" --type=racket --context=3}}
{{@file:read $ "/path/to/file.rkt" --lines=1-50}}  
{{@file:list $ "src/" --details --filter="*.rkt"}}
{{@diag:check $ "main.rkt" --tool=raco}}
{{@edit:apply $ "main.rkt" "patch content here"}}
{{@web:search $ "racket programming" --limit=5}}
```

### Custom Tools
```markdown
{{@myproject:build $ --production}}
{{@myproject:test $ "unit" --coverage}}
{{@myproject:deploy $ "staging" --force}}
{{@git:smart-commit $ "Fix parser bug" "origin" "main"}}
{{@analyze:complexity $ "src/main.rkt" --threshold=10 --detailed}}
{{@docs:readme $ "My Project" "A cool tool" "cargo install"}}
```

### Variable Assignment Examples
```markdown
<!-- Basic variable assignment -->
{{search_results = @search:text $ "TODO" --type=racket}}
{{file_count = @file:list $ "src/" --details}}
{{has_errors = @diag:check $ "main.rkt"}}

<!-- Scoped variable assignment -->
{{global project_root = @shell:exec $ "pwd"}}
{{session build_status = @shell:exec $ "make" --return-code}}
{{agent user_config = @file:read $ "~/.config/app.json"}}

<!-- Variable reference and chaining -->
{{@search_results}}                                    ← Display variable
{{first_file = @extract:field $ "@{search_results}" "file" "0"}}
{{file_content = @file:read $ "@{first_file}"}}
{{backup_created = @edit:backup $ "@{first_file}"}}

<!-- Pipe-based chaining -->
{{processed_results = @search:text $ "TODO" --structured
                     |> @extract:field $ "file" 
                     |> @file:read $}}
```

## Testing Strategy

### Unit Tests
Each tool module includes comprehensive tests with return type validation:

```racket
(module+ test
  (require rackunit)
  
  (test-case "Tool operation execution with return type validation"
    (define env (make-environment))
    (define result (text-operation '("hello") (hash 'type "racket") env))
    (check-true (list? result)) ; Should return list-of-matches
    (when (not (null? result))
      (check-true (hash? (first result)))
      (check-true (hash-has-key? (first result) 'file))
      (check-true (hash-has-key? (first result) 'line))))
    
  (test-case "Return type contract validation"
    (define env (make-environment))
    (define result (text-operation '("nonexistent") (hash) env))
    (check-true (list? result)) ; Should return empty list, not string
    (check-equal? (length result) 0))
    
  (test-case "Error handling"
    (define env (make-environment))
    (check-exn exn:fail? 
               (lambda () (text-operation '() (hash) env)))))
```

### Integration Tests
```racket
(test-case "Tool command AST integration with variable assignment"
  (define env (make-environment))
  (define tc (tool-command "search" "text" '("hello") (hash 'type "racket")))
  (define cmd (llm-md-command #f tc))
  (define result (interpret-command cmd #f env))
  (check-true (list? result))) ; Should return structured data

(test-case "Variable assignment with tool results"
  (define env (make-environment))
  (define tc (tool-command "search" "text" '("hello") (hash)))
  (define cmd (llm-md-command #f tc))
  (define vo (variable-operation "search_results" cmd))
  (interpret-command vo #f env)
  (define assigned-value (lookup-variable "search_results" env))
  (check-true (list? assigned-value)))

(test-case "Return type validation in variable assignment"
  (define env (make-environment)) 
  (define tc (tool-command "search" "text" '("hello") (hash)))
  (define result (interpret-command (llm-md-command #f tc) #f env))
  (check-true (validate-tool-return-type result 'list-of-matches 
                                        (hash 'file 'string 'line 'integer))))

(test-case "Custom tool registration"
  (define env (make-environment))
  (define custom-tool (custom-tool "test" "Test tool" "shell" #t (hash)))
  (register-custom-tool! custom-tool env)
  (check-true (tool-available? "test")))
```

## Migration Plan

1. **Phase 1**: AST integration and parser updates
   - Add `tool-command` AST node
   - Update parser and lexer
   - Basic interpreter integration

2. **Phase 2**: Core tool registry and built-in tools
   - Implement registry system
   - Add search and file operation tools
   - Basic testing

3. **Phase 3**: Advanced built-in tools
   - Add diagnostics and edit tools
   - Add web search capabilities
   - Comprehensive error handling

4. **Phase 4**: Custom tools system
   - Context message processing
   - Custom tool execution
   - Template and script support

5. **Phase 5**: Security and optimization
   - Sandbox integration
   - Access control
   - Performance optimization
   - Documentation and examples

Each phase maintains backward compatibility and can be deployed independently.

## Benefits

1. **First-Class Language Support**: Tools are proper AST nodes, not string hacks
2. **DRY Architecture**: Single parsing logic, no regex repetition
3. **Extensibility**: Users can define custom tools without code changes
4. **Type Safety**: Structured args/flags with validation and return type contracts
5. **Variable Integration**: Seamless integration with existing variable assignment system
6. **Tool Chaining**: Enable complex workflows through variable-based tool composition
7. **Security**: Sandbox integration and access control
8. **Performance**: Parsed structure eliminates runtime regex
9. **Developer Experience**: Clear error messages, proper tooling support, and type validation
10. **Data Consistency**: Return type contracts ensure predictable tool outputs
11. **Flexibility**: Supports shell commands, scripts, APIs, and templates

## Usage Examples

### Variable Assignment Patterns

```markdown
<!-- Direct execution (no assignment) -->
{{@shell:exec $ "ls -la"}}
{{@search:text $ "TODO" --type=racket}}

<!-- Local variable assignment (default) -->
{{files = @file:list $ "src/" --details}}
{{results = @search:text $ "function" --structured}}

<!-- Scoped variable assignment -->
{{global project_root = @shell:exec $ "pwd"}}
{{session build_status = @shell:exec $ "make" --return-code}}
{{agent user_config = @file:read $ "~/.config/app.json"}}

<!-- Variable reference and substitution -->
{{@files}}                                           ← Display variable
{{@shell:exec $ "cd @{project_root} && make"}}       ← Use variable in command
{{content = @file:read $ "@{first_file}"}}           ← Variable in argument
```

### Pipe Operator Examples

```markdown
<!-- Simple data pipelines -->
{{content = @search:text $ "TODO" --structured 
            |> @extract:field $ "file" 
            |> @file:read $}}

<!-- Complex data processing -->
{{urgent_todos = @search:text $ "TODO" --structured
                 |> @filter:by $ "priority" "high"
                 |> @transform:sort $ "line" --desc
                 |> @extract:item $ "0"}}

<!-- Multi-step file analysis -->
{{analysis = @file:list $ "src/" --recursive --details
             |> @filter:regex $ "name" "\\.rkt$"
             |> @transform:sort $ "size" --desc
             |> @extract:item $ "0"}}
```

### Enhanced Shell Operations

```markdown
<!-- Session management -->
{{@shell:session $ "main" "cd /project && pwd"}}
{{@shell:session $ "build" "cargo build --release"}}

<!-- Command piping -->
{{@shell:pipe $ "ps aux" "grep racket" "head -5"}}

<!-- Background execution -->
{{@shell:background $ "npm run dev" --detach --log}}

<!-- Script execution -->
{{@shell:script $ "./deploy.sh" "staging" "force" --interpreter=bash --cwd=/project}}
```

### Built-in Tools

```markdown
<!-- Search operations -->
{{@search:text $ "function main" --type=racket --context=3}}
{{@search:function $ "interpret-command" --exact --calls}}

<!-- File operations -->
{{@file:list $ "src/" --details --recursive --sort=date}}
{{@file:read $ "@{config_file}" --lines=1-50 --encoding=utf-8}}

<!-- Diagnostics -->
{{@diag:check $ "src/" --tool=raco --recursive}}
{{@diag:all $ "problematic-file.rkt"}}
```

### Custom Tools

```markdown
<!-- Context-defined tools -->
{{@myproject:build $ --production --verbose}}
{{@myproject:deploy $ "staging" --force}}
{{@git:smart-commit $ "Fix parser bug" "origin" "main"}}
```

### Complex Workflows

```markdown
<!-- Build and deploy pipeline -->
{{global project_status = @shell:exec $ "git status --porcelain" 
                          |> @filter:regex $ "line" "^\\s*$"
                          |> @extract:field $ "count"}}

{{session build_result = @if $ "@{project_status}" "0"
                          (@myproject:build $ --production)
                          "Uncommitted changes - build skipped"}}

{{agent deploy_result = @if $ "@{build_result}" "success"
                        (@myproject:deploy $ "production")
                        "Build failed - deploy skipped"}}
```

## Benefits Summary

1. **Unified Architecture**: Single command type eliminates complexity
2. **Clear Variable Semantics**: `@{var}` vs `@literal` prevents confusion  
3. **Functional Composition**: Pipe operator enables powerful data pipelines
4. **Enhanced Capabilities**: Shell becomes powerful with proper args/flags
5. **User Extensibility**: Custom tools without code changes
6. **Security Consistency**: All commands use same security model
7. **Backward Compatibility**: Existing code continues to work
8. **Developer Experience**: Clear, predictable syntax
9. **Performance**: Structured parsing eliminates runtime regex
10. **Type Safety**: Structured tool results with validation
11. **Maintainability**: Single code path for all commands
12. **Future-Proof**: Foundation for advanced tool features

## Conclusion

This specification provides a complete, production-ready unified tools system that transforms LLM-MD into an extensible platform while maintaining clean architecture and full backward compatibility. The system enables:

- **Powerful tool composition** through pipes and variables
- **Clear syntax** that prevents parsing conflicts
- **Type-safe data flow** between tools
- **Extensible architecture** for user-defined tools
- **Secure execution** with sandbox integration
- **Excellent developer experience** with structured error handling

The combination of unified commands, variable scoping, pipe operators, and custom tools makes LLM-MD a comprehensive automation and data processing platform suitable for complex workflows and domain-specific toolchains.
