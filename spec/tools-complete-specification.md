# LLM-MD Tools System Complete Specification

## Document Organization

This specification is organized into three main parts:

1. **Language Reference** (Sections 1-4): Formal grammar, semantics, syntax rules, and core concepts
2. **Implementation Guide** (Sections 5-8): Racket-specific AST structures, parser rules, and runtime design
3. **Reference Implementation** (Sections 9-12): Complete code examples, built-in tools, and testing approaches

## Overview

This specification defines a comprehensive, unified tools system for LLM-MD that supports:
- Built-in tools for common operations (search, file ops, diagnostics, etc.)
- User-defined custom tools via context messages with versioning
- First-class AST integration with proper parsing
- Elegant, DRY implementation without regex repetition
- Powerful pipe operator with advanced dataflow options
- Clear variable assignment and scoping system
- Comprehensive security and permission model
- Resource controls (timeouts, memory limits, concurrency)
- Error handling modes (fail-fast, continue, retry)
- Tool introspection and discovery
- Robust testing and validation framework

# Part 1: Language Reference

## Formal Grammar (EBNF)

### Core Constants
```ebnf
IDENTIFIER     = [a-zA-Z][a-zA-Z0-9_.-]*
TOOL_NAME      = [a-zA-Z][a-zA-Z0-9_-]*
OPERATION      = [a-zA-Z][a-zA-Z0-9_-]*
STRING_LITERAL = '"' [^"]* '"' | "'" [^']* "'"
FLAG_NAME      = [a-zA-Z][a-zA-Z0-9_-]*
SCOPE_KEYWORD  = "global" | "session" | "agent" | "local"
ERROR_MODE     = "fail-fast" | "continue" | "retry:" INTEGER ":" DURATION
DURATION       = INTEGER ("s" | "ms" | "m" | "h")
```

### Command Structure
```ebnf
command_body     ::= "{{" ws* command_content ws* "}}"
command_content  ::= assignment | pipe_expression | tool_call | variable_reference

assignment       ::= scope_assignment | simple_assignment
scope_assignment ::= SCOPE_KEYWORD ws+ IDENTIFIER ws* "=" ws* tool_expression
simple_assignment::= IDENTIFIER ws* "=" ws* tool_expression

pipe_expression  ::= tool_expression (pipe_operator tool_expression)+
pipe_operator    ::= "|>" | "||>"  ; regular pipe | soft pipe (error-tolerant)

tool_expression  ::= tool_call | variable_reference
tool_call        ::= "@" tool_spec "$" ws* arguments? ws* flags?
tool_spec        ::= tool_name ":" operation version_spec?
tool_name        ::= TOOL_NAME
operation        ::= OPERATION
version_spec     ::= "@" semver

variable_reference ::= "@" IDENTIFIER | "@{" IDENTIFIER "}"

arguments        ::= argument (ws+ argument)*
argument         ::= STRING_LITERAL | placeholder | variable_substitution | bare_word
placeholder      ::= "_"  ; receives piped input
variable_substitution ::= "@{" IDENTIFIER "}"
bare_word        ::= [^@\s{}|>$]+

flags            ::= flag (ws+ flag)*
flag             ::= long_flag | resource_flag
long_flag        ::= "--" FLAG_NAME ("=" flag_value)?
resource_flag    ::= "--timeout=" DURATION | "--memory=" memory_spec | "--error-mode=" ERROR_MODE
flag_value       ::= STRING_LITERAL | bare_word | variable_substitution

memory_spec      ::= INTEGER ("B" | "KB" | "MB" | "GB")
semver           ::= INTEGER "." INTEGER "." INTEGER ("-" pre_release)?
```

### Escaping and Quoting Rules
```ebnf
escaped_sequence ::= "\@" | "\{" | "\}" | "\$" | "\|" | "\\" | "\""
quoted_string    ::= '"' (escaped_sequence | [^"\\])* '"'
multiline_pipe   ::= tool_expression (ws* "\\" ws* newline ws* "|>" tool_expression)+
```

## Language Semantics

### Variable Scoping Hierarchy
1. **local** (default): Available only within current command context
2. **agent**: Available only to current agent throughout its lifecycle  
3. **session**: Available within current session across all agents
4. **global**: Available to all agents and sessions

### Pipe Dataflow Semantics
1. **Regular Pipe** (`|>`): Fail-fast on first error, pass output as input to next stage
2. **Soft Pipe** (`||>`): Continue on errors, pass error objects downstream
3. **Input Positioning**: Use `_` placeholder for custom positioning, otherwise prepend as first argument
4. **Type Preservation**: Keep native Racket types internally, serialize only at boundaries

### Error Handling Modes
- **fail-fast** (default): Abort pipeline on first `success? = #f`
- **continue**: Propagate error objects downstream for handling
- **retry:N:Δt**: Retry idempotent operations N times with Δt delay

## Architecture

### Core Principles

1. **Unified Command Model**: Shell operations are treated as a built-in tool, eliminating conceptual separation
2. **Clear Variable Disambiguation**: Explicit syntax prevents parsing conflicts
3. **Functional Composition**: Pipe operator enables powerful data transformation pipelines with error handling
4. **Extensibility**: Users can define custom tools without modifying core code
5. **Type Safety**: Structured data flows with contract validation
6. **Resource Control**: Built-in timeouts, memory limits, and concurrency management
7. **Security by Design**: Permission-based access control with effect tracking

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

## Security and Permission Model

### Tool Effects and Categories
Tools declare their potential effects for permission validation:

```racket
(define TOOL-EFFECTS
  '(read-fs write-fs delete-fs exec-shell net-in net-out env-read env-write process-spawn))

(define TOOL-CATEGORIES  
  '(file-system network process security development diagnostics))
```

### Permission Manifests
Custom tools must declare their effects and requirements:

```json
{
  "name": "custom-deploy",
  "version": "1.0.0", 
  "description": "Deploy application to staging",
  "effects": ["net-out", "exec-shell", "read-fs"],
  "category": "deployment",
  "safe-mode-compatible": false,
  "requires-confirmation": true,
  "idempotent": false
}
```

### Session Permission Policies
```markdown
{{@session:configure $ --allow="read-fs,diagnostics" --deny="net-out,delete-fs"}}
{{@session:interactive $ "exec-shell"}}  <!-- prompt for shell access -->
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

## Enhanced Pipe Operator

### Pipe Syntax with Input Positioning

**Simple Pipe Chain (input prepended):**
```markdown
{{@search:text $ "TODO" |> @extract:field $ "file" |> @file:read $}}
```

**Custom Input Positioning with Placeholder:**
```markdown
{{@search:text $ "TODO" |> @grep:pattern $ _ --file="README.md"}}  ← input replaces _
{{@file:list $ "src/" |> @filter:by $ "size" _ "1MB"}}             ← input at position 2
```

**Soft Pipes (Error-Tolerant):**
```markdown
{{@network:fetch $ "api.com" ||> @parse:json $ ||> @extract:field $ "data"}}
<!-- Continues even if fetch fails, passes error object downstream -->
```

**Pipe with Assignment and Error Handling:**
```markdown
{{content = @search:text $ "TODO" --error-mode=retry:3:1s
            |> @extract:field $ "file" --error-mode=continue
            |> @file:read $ --timeout=5s}}
```

**Multi-line Pipes with Resource Controls:**
```markdown
{{result = @search:text $ "TODO" --structured \
           |> @filter:by $ "severity" "high" --timeout=10s \
           |> @extract:field $ "file" \
           |> @file:read $ --encoding=utf-8 --memory=64MB}}
```

### Enhanced Data Flow Semantics

**Input Positioning Rules:**
1. If `_` placeholder present: replace placeholder with piped input
2. If no placeholder: prepend input as first argument
3. Multiple placeholders: replace all with same input value

**Error Propagation Modes:**
- **Regular Pipe** (`|>`): Fail-fast, abort on first error
- **Soft Pipe** (`||>`): Continue, pass error objects downstream
- **Error Objects**: `{type: 'error', message: '...', original-input: ...}`

**Type-Aware Data Flow:**
```markdown
<!-- This pipe chain: -->
{{@search:text $ "TODO" |> @extract:field $ "file" |> @file:read $}}

<!-- Internally flows as: -->
{{temp1 = @search:text $ "TODO"}}          ; → list-of-matches
{{temp2 = @extract:field $ temp1 "file"}}  ; → string (preserved as Racket value)
{{temp3 = @file:read $ temp2}}             ; → string
{{@temp3}}
```

## Lexer and Parser Updates

# Part 2: Implementation Guide

## Enhanced Lexer Rules

```racket
;; Core token patterns
(define IDENTIFIER-PATTERN "[a-zA-Z][a-zA-Z0-9_.-]+")
(define TOOL-NAME-PATTERN "[a-zA-Z][a-zA-Z0-9_-]+")
(define FLAG-NAME-PATTERN "[a-zA-Z][a-zA-Z0-9_-]+")

;; Pipe operators
["|>" 'PIPE-OP]
["||>" 'SOFT-PIPE-OP]

;; Input placeholder
["_" 'PLACEHOLDER]

;; Assignment with scope: {{global var = @tool:op $ args}}
[#rx"(global|session|agent|local)\\s+([a-zA-Z][a-zA-Z0-9_.-]+)\\s*=\\s*@" 
 (token 'SCOPED-ASSIGNMENT 
        (list (string->symbol (first-match)) (second-match)))]

;; Simple assignment: {{var = @tool:op $ args}}
[#rx"([a-zA-Z][a-zA-Z0-9_.-]+)\\s*=\\s*@"
 (token 'ASSIGNMENT (first-match))]

;; Tool command with version: @tool:operation@1.2.0
[#rx"@([a-zA-Z][a-zA-Z0-9_-]*):([a-zA-Z][a-zA-Z0-9_-]*)@([0-9]+\.[0-9]+\.[0-9]+)" 
 (token 'VERSIONED-TOOL-COMMAND 
        (list (substring lexeme 1 (string-index lexeme #\:))
              (substring lexeme (+ (string-index lexeme #\:) 1) (string-rindex lexeme #\@))
              (substring lexeme (+ (string-rindex lexeme #\@) 1))))]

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

;; Resource control flags
[#rx"--timeout=([0-9]+)(s|ms|m|h)" 'TIMEOUT-FLAG]
[#rx"--memory=([0-9]+)(B|KB|MB|GB)" 'MEMORY-FLAG]
[#rx"--error-mode=(fail-fast|continue|retry:[0-9]+:[0-9]+[smh])" 'ERROR-MODE-FLAG]

;; Regular flags: --key=value or --flag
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

## Tool Introspection System

### Built-in Tools Introspection (@tools:*)

```markdown
<!-- List all available tools -->
{{@tools:list $}}
<!-- Output: ["file@1.0.0", "search@1.2.1", "shell@2.0.0", ...] -->

<!-- Describe a specific tool -->
{{@tools:describe $ "file"}}
<!-- Output: {name: "file", operations: {...}, effects: [...], ...} -->

<!-- Get usage examples -->
{{@tools:usage $ "file:read"}}
<!-- Output: "@file:read $ 'path/to/file' --encoding=utf-8" -->

<!-- Check tool compatibility -->
{{@tools:compatible $ "file:read" "extract:field"}}
<!-- Output: {compatible: true, output-type: "string", input-types: [...]} -->

<!-- List tools by category -->
{{@tools:by-category $ "file-system"}}
<!-- Output: ["file", "path", "archive", ...] -->

<!-- List tools by permission requirement -->
{{@tools:by-effect $ "read-fs"}}
<!-- Output: ["file", "search", "diagnostics", ...] -->
```

### Introspection Tool Implementation (src/tools/introspection.rkt)

```racket
(define (list-operation args flags env)
  (define include-versions? (hash-ref flags 'versions #f))
  (define filter-category (hash-ref flags 'category ""))
  
  (define tools 
    (if (string=? filter-category "")
        (get-all-registered-tools)
        (filter-tools-by-category filter-category)))
  
  (if include-versions?
      (map format-tool-with-version tools)
      (map tool-name tools)))

(define (describe-operation args flags env)
  (unless (>= (length args) 1)
    (error 'tools-describe "Missing tool name"))
  
  (define tool-name (first args))
  (define include-examples? (hash-ref flags 'examples #f))
  
  (get-tool-metadata tool-name include-examples?))

(define (register-introspection-tool!)
  (register-tool! "tools"
    (hash 'list list-operation
          'describe describe-operation
          'usage usage-operation
          'compatible compatible-operation
          'by-category by-category-operation
          'by-effect by-effect-operation)))
```

## Registry Versioning and Robustness

### Versioned Tool Registration

```racket
;; Enhanced registry with versioning
(define TOOLS (make-hash))  ; tool-name -> versions-hash
(define TOOL-METADATA (make-hash))  ; (tool-name . version) -> metadata

(define (register-tool! tool-name operations #:version [version "1.0.0"] #:force? [force? #f])
  (define versions-hash (hash-ref TOOLS tool-name (hash)))
  
  ;; Check for shadowing unless forced
  (when (and (hash-has-key? versions-hash version) (not force?))
    (log-warning "Tool ~a@~a already registered, use #:force? #t to override" 
                 tool-name version))
  
  ;; Register tool version
  (hash-set! versions-hash version operations)
  (hash-set! TOOLS tool-name versions-hash)
  
  (log-info "Registered tool: ~a@~a with ~a operations" 
            tool-name version (length (hash-keys operations))))

(define (resolve-tool-version tool-name version-spec)
  (define versions-hash (hash-ref TOOLS tool-name #f))
  (unless versions-hash
    (error 'resolve-tool "Unknown tool: ~a" tool-name))
  
  (cond
    [(string=? version-spec "") ; No version specified, use latest
     (find-latest-compatible-version versions-hash)]
    [(string=? version-spec "latest")
     (find-latest-version versions-hash)]
    [(hash-has-key? versions-hash version-spec)
     version-spec]
    [else
     (find-compatible-version versions-hash version-spec)]))

(define (find-latest-compatible-version versions-hash)
  (define sorted-versions (sort (hash-keys versions-hash) semver-compare))
  (last sorted-versions))
```

## Error Handling and Resource Controls

### Enhanced Tool Execution with Error Modes

```racket
(define (execute-tool-with-controls tool-name operation args flags env)
  (define error-mode (parse-error-mode (hash-ref flags 'error-mode "fail-fast")))
  (define timeout (parse-timeout (hash-ref flags 'timeout "")))
  (define memory-limit (parse-memory-limit (hash-ref flags 'memory "")))
  
  (with-resource-limits timeout memory-limit
    (case (error-mode-type error-mode)
      ['fail-fast 
       (execute-tool tool-name operation args flags env)]
      ['continue
       (with-handlers ([exn:fail? (λ (e) (tool-error (exn-message e) #f 'recoverable-error))])
         (execute-tool tool-name operation args flags env))]
      ['retry
       (execute-with-retry tool-name operation args flags env 
                          (error-mode-attempts error-mode)
                          (error-mode-delay error-mode))])))

(define (execute-with-retry tool-name operation args flags env attempts delay)
  (define (try-execution attempt)
    (with-handlers ([exn:fail? 
                     (λ (e) 
                       (if (< attempt attempts)
                           (begin
                             (log-debug "Retry ~a/~a for ~a:~a after ~a" 
                                       (+ attempt 1) attempts tool-name operation delay)
                             (sleep (/ delay 1000))  ; delay in ms
                             (try-execution (+ attempt 1)))
                           (tool-error (exn-message e) #f 'retry-exhausted)))])
      (execute-tool tool-name operation args flags env)))
  (try-execution 1))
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

## Reserved Words and Migration Guide

### Reserved Words
The following identifiers are reserved and cannot be used as variable names:
- **Scope keywords**: `global`, `session`, `agent`, `local`
- **Boolean literals**: `true`, `false`
- **Error modes**: `fail-fast`, `continue`, `retry`
- **Special symbols**: `_` (placeholder), `latest` (version specifier)

### Migration Path from Legacy Tools

**Step 1: Map existing tools to unified registry**
```racket
;; OLD: Direct shell commands
{{shell $ "ls -la"}}

;; NEW: Via unified registry  
{{@shell:exec $ "ls -la"}}
```

**Step 2: Update variable references**
```racket
;; OLD: Direct variable syntax
{{shell $ "cat {file}"}}

;; NEW: Explicit variable substitution
{{@shell:exec $ "cat @{file}"}}
```

**Step 3: Migrate to typed operations**
```racket
;; OLD: Generic search command
{{search "TODO"}}

;; NEW: Typed search with explicit operation
{{@search:text $ "TODO" --type=racket}}
```

**Step 4: Adopt error handling and resource controls**
```racket
;; OLD: No error handling
{{network_fetch "http://api.com"}}

;; NEW: With comprehensive error handling
{{@network:fetch $ "http://api.com" --timeout=10s --error-mode=retry:3:2s}}
```

**Deprecation Schedule:**
- **Phase 1** (v2.0): Both old and new syntax supported, warnings for old syntax
- **Phase 2** (v2.1): Old syntax deprecated, migration guide provided
- **Phase 3** (v3.0): Old syntax removed, only unified tools system supported

# Part 3: Testing and Validation Framework

## Comprehensive Testing Strategy

### 1. Parser Golden File Tests

**Test Structure (tests/parser/golden/):**
```
golden/
├── basic-tool-calls.md          → basic-tool-calls.expected.sexp
├── pipe-expressions.md          → pipe-expressions.expected.sexp
├── variable-assignments.md      → variable-assignments.expected.sexp
├── error-handling-modes.md      → error-handling-modes.expected.sexp
├── resource-controls.md         → resource-controls.expected.sexp
└── complex-combinations.md      → complex-combinations.expected.sexp
```

**Example Golden Test (tests/parser/golden/pipe-expressions.md):**
```markdown
{{@search:text $ "TODO" |> @extract:field $ "file" |> @file:read $}}

{{result = @search:text $ "TODO" --error-mode=retry:3:1s 
           |> @extract:field $ "file" --error-mode=continue
           |> @file:read $ --timeout=5s}}

{{@network:fetch $ "api.com" ||> @parse:json $ ||> @extract:field $ "data"}}
```

**Expected AST (tests/parser/golden/pipe-expressions.expected.sexp):**
```racket
((pipe-expression
  ((tool-command "search" "text" ("TODO") (hash) #f #f #f)
   (tool-command "extract" "field" ("file") (hash) #f #f #f)
   (tool-command "file" "read" () (hash) #f #f #f))
  #f #f)
 
 (pipe-expression
  ((tool-command "search" "text" ("TODO") (hash 'error-mode "retry:3:1s") #f #f #f)
   (tool-command "extract" "field" ("file") (hash 'error-mode "continue") #f #f #f)
   (tool-command "file" "read" () (hash 'timeout "5s") #f #f #f))
  "result" 'local)
  
 (soft-pipe-expression
  ((tool-command "network" "fetch" ("api.com") (hash) #f #f #f)
   (tool-command "parse" "json" () (hash) #f #f #f)
   (tool-command "extract" "field" ("data") (hash) #f #f #f))
  #f #f))
```

### 2. Tool Contract Validation Tests

**Automated Tool Validation (tests/tools/contract-validation.rkt):**
```racket
(define (test-all-registered-tools)
  "Test every registered tool with valid/invalid inputs to ensure proper tool-result contracts"
  (for ([tool-name (list-available-tools)])
    (test-tool-contracts tool-name)))

(define (test-tool-contracts tool-name)
  (define tool-metadata (get-tool-metadata tool-name))
  (define operations (hash-ref tool-metadata 'operations))
  
  (for ([(op-name op-metadata) (in-hash operations)])
    ;; Test with valid inputs
    (test-valid-inputs tool-name op-name op-metadata)
    ;; Test with invalid inputs  
    (test-invalid-inputs tool-name op-name op-metadata)
    ;; Test return type contracts
    (test-return-contracts tool-name op-name op-metadata)))

(define (test-valid-inputs tool-name op-name op-metadata)
  (define sample-args (generate-sample-args op-metadata))
  (define sample-flags (generate-sample-flags op-metadata))
  
  (with-handlers ([exn:fail? (λ (e) 
                               (fail (format "~a:~a failed with valid inputs: ~a" 
                                           tool-name op-name (exn-message e))))])
    (define result (execute-tool tool-name op-name sample-args sample-flags (test-env)))
    (check-pred tool-result? result "Must return tool-result struct")
    (check-return-type-contract result op-metadata)))
```

### 3. Integration Test Suite

**Tool Pipeline Integration Tests (tests/integration/pipeline-tests.rkt):**
```racket
(define integration-tests
  '(;; File operations pipeline
    (test-name "file-search-read-pipeline"
     commands ("{{files = @file:list $ 'src/' --filter='*.rkt'}}"
               "{{content = @file:read $ '@{files}' --lines='1-10'}}"))
    
    ;; Error handling pipeline
    (test-name "error-recovery-pipeline" 
     commands ("{{result = @network:fetch $ 'invalid-url' ||> @default:value $ 'fallback'}}")
     expected-type 'string)
    
    ;; Resource control pipeline
    (test-name "timeout-memory-limits"
     commands ("{{@shell:exec $ 'sleep 10' --timeout=2s}}")
     expected-error 'timeout)))

(define (run-integration-test test-spec)
  (match test-spec
    [`(test-name ,name commands ,commands . ,rest)
     (printf "Running integration test: ~a\n" name)
     (for ([cmd commands])
       (test-command-execution cmd rest))]))
```

### 4. Security and Sandboxing Tests

**Permission Validation Tests (tests/security/permission-tests.rkt):**
```racket
(define (test-permission-enforcement)
  ;; Test that tools respect permission boundaries
  (define restricted-env (create-test-env #:permissions '(read-fs)))
  
  ;; Should succeed
  (check-no-exn (λ () (execute-tool "file" "read" '("test.txt") (hash) restricted-env)))
  
  ;; Should fail with permission error
  (check-exn exn:fail:permission? 
             (λ () (execute-tool "shell" "exec" '("rm test.txt") (hash) restricted-env)))
  
  ;; Test custom tool manifests
  (define custom-tool (custom-tool "deploy" "Deploy app" "shell" #f 
                                  (hash 'deploy (custom-operation "deploy.sh" '() '() (hash)))))
  (check-exn exn:fail:permission?
             (λ () (register-custom-tool! custom-tool restricted-env))))
```

### 5. Performance and Load Tests

**Concurrency and Resource Tests (tests/performance/load-tests.rkt):**
```racket
(define (test-concurrent-pipelines)
  "Test that multiple pipelines can run concurrently without interference"
  (define futures
    (for/list ([i (in-range 10)])
      (future (λ () 
                (execute-command 
                  (format "{{result~a = @search:text $ 'function' |> @extract:field $ 'file'}}" i)
                  (test-env))))))
  
  (define results (map touch futures))
  (check-equal? (length results) 10)
  (check-true (andmap tool-result? results)))

(define (test-memory-limits)
  "Test that memory limits are properly enforced"
  (check-exn exn:fail:resource?
             (λ () (execute-tool "shell" "exec" 
                                '("python -c \"x='a'*1000000000\"") 
                                (hash 'memory "10MB") 
                                (test-env)))))
```

### 6. Build Integration and CI

**Makefile/CI Integration:**
```makefile
# Testing targets
test-parser-golden:
	raco test tests/parser/golden/ --verbose

test-tool-contracts:
	raco test tests/tools/contract-validation.rkt

test-integration:
	raco test tests/integration/ --timeout 30

test-security: 
	raco test tests/security/ --verbose

test-performance:
	raco test tests/performance/ --timeout 60

test-all: test-parser-golden test-tool-contracts test-integration test-security
	@echo "All tool system tests passed"

# CI-specific target with coverage
ci-test-tools: test-all
	raco cover tests/
	raco cover --format html --dest coverage-html
```

**GitHub Actions Integration (.github/workflows/tools-tests.yml):**
```yaml
name: Tools System Tests
on: [push, pull_request]

jobs:
  test-tools:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
      - name: Setup Racket
        uses: Bogdanp/setup-racket@v1.9
        with:
          version: '8.10'
      - name: Install dependencies
        run: raco pkg install --auto
      - name: Run parser golden tests
        run: make test-parser-golden
      - name: Run tool contract validation
        run: make test-tool-contracts  
      - name: Run integration tests
        run: make test-integration
      - name: Run security tests
        run: make test-security
      - name: Generate coverage report
        run: raco cover tests/ --format json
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

# Part 4: Tool Distribution and Package Management

## Tool Package Format

### Tool Manifest (tool.json)
```json
{
  "name": "git-utils",
  "version": "1.2.0",
  "description": "Git workflow automation tools",
  "author": "jane.dev@example.com",
  "license": "MIT",
  "homepage": "https://github.com/jane/llm-md-git-utils",
  "keywords": ["git", "vcs", "automation", "workflow"],
  
  "llm-md": {
    "min-version": "2.0.0",
    "max-version": "3.0.0"
  },
  
  "effects": ["read-fs", "write-fs", "exec-shell"],
  "category": "development",
  "safe-mode-compatible": false,
  "requires-confirmation": true,
  
  "operations": {
    "commit": {
      "description": "Create a commit with conventional commit format",
      "command": "./scripts/commit.sh",
      "args": ["message", "type?"],
      "flags": ["--scope", "--breaking", "--dry-run"],
      "examples": [
        "@git-utils:commit $ 'add new feature' --type=feat --scope=auth"
      ]
    },
    "branch": {
      "description": "Create and switch to a new branch",
      "command": "./scripts/branch.sh", 
      "args": ["branch-name"],
      "flags": ["--from", "--push"],
      "idempotent": false
    },
    "status": {
      "description": "Get detailed git status with suggestions",
      "command": "./scripts/status.sh",
      "args": [],
      "flags": ["--suggestions", "--short"],
      "output-type": "structured",
      "idempotent": true
    }
  },
  
  "dependencies": {
    "shell-utils": "^1.0.0",
    "text-processing": ">=2.1.0 <3.0.0"
  },
  
  "files": [
    "scripts/",
    "templates/",
    "README.md",
    "LICENSE"
  ],
  
  "install": {
    "pre-install": "./scripts/check-git.sh",
    "post-install": "./scripts/setup-hooks.sh"
  }
}
```

### Package Directory Structure
```
git-utils/
├── tool.json                  # Tool manifest
├── scripts/                   # Executable scripts
│   ├── commit.sh
│   ├── branch.sh
│   ├── status.sh
│   ├── check-git.sh          # Pre-install check
│   └── setup-hooks.sh        # Post-install setup
├── templates/                 # Template files
│   ├── commit-template.txt
│   └── pr-template.md
├── tests/                     # Tool tests
│   ├── test-commit.sh
│   └── test-branch.sh
├── README.md                  # Documentation
├── LICENSE                    # License file
└── .llm-md-ignore            # Files to exclude from package
```

## Tool Registry and Discovery

### Public Tool Registry
```
Registry URL: https://registry.llm-md.org
API Endpoints:
  GET  /tools                     # List all tools
  GET  /tools/search?q=git        # Search tools
  GET  /tools/{name}              # Get tool metadata
  GET  /tools/{name}/{version}    # Get specific version
  POST /tools                     # Publish tool (authenticated)
```

### Tool Discovery Commands
```markdown
<!-- Search for tools -->
{{@registry:search $ "git workflow"}}
{{@registry:search $ "file processing" --category=file-system}}

<!-- Get tool information -->
{{@registry:info $ "git-utils"}}
{{@registry:versions $ "git-utils"}}

<!-- Browse by category -->
{{@registry:browse $ --category=development}}
{{@registry:trending $ --period=week}}
```

## Local Tool Management

### Installation Commands
```markdown
<!-- Install from registry -->
{{@tools:install $ "git-utils"}}
{{@tools:install $ "git-utils@1.2.0"}}
{{@tools:install $ "git-utils" --global}}

<!-- Install from URL -->
{{@tools:install $ "https://github.com/jane/llm-md-git-utils.git"}}
{{@tools:install $ "file:///path/to/local/tool"}}

<!-- Install from archive -->
{{@tools:install $ "git-utils-1.2.0.tar.gz"}}
```

### Local Tool Management
```markdown
<!-- List installed tools -->
{{@tools:list $ --local}}
{{@tools:list $ --global}}

<!-- Update tools -->
{{@tools:update $ "git-utils"}}
{{@tools:update $ --all}}

<!-- Remove tools -->
{{@tools:remove $ "git-utils"}}
{{@tools:remove $ "git-utils@1.0.0"}}

<!-- Tool information -->
{{@tools:info $ "git-utils" --local}}
{{@tools:deps $ "git-utils"}}  # Show dependencies

<!-- Enable/disable tools -->
{{@tools:enable $ "git-utils"}}
{{@tools:disable $ "git-utils"}}
```

## Tool Storage and Scopes

### Installation Scopes
```
~/.llm-md/tools/              # User-local tools
  ├── git-utils@1.2.0/
  ├── text-processing@2.1.5/
  └── registry/               # Registry cache
      └── index.json

/usr/local/llm-md/tools/      # System-global tools (requires sudo)
  └── system-utils@1.0.0/

./project/.llm-md/tools/      # Project-local tools  
  └── project-specific@1.0.0/
```

### Tool Resolution Order
1. **Project-local** (`./project/.llm-md/tools/`)
2. **User-local** (`~/.llm-md/tools/`)  
3. **System-global** (`/usr/local/llm-md/tools/`)
4. **Built-in** (core LLM-MD tools)

## Agent Integration and Configuration

### Agent Tool Configuration
```markdown
<!-- Configure agent with specific tools -->
{{@agent:configure $ --tools="git-utils,file-ops,search" --scope=project}}

<!-- Create agent profile with tool set -->
{{@profile:create $ "dev-agent" 
    --tools="git-utils@1.2.0,diagnostics,shell" 
    --permissions="read-fs,write-fs,exec-shell"
    --safe-mode=false}}

<!-- Use profile for agent -->
{{@agent:start $ "dev-assistant" --profile="dev-agent"}}

<!-- Runtime tool management -->
{{@agent:load-tool $ "git-utils"}}
{{@agent:unload-tool $ "git-utils"}}
{{@agent:list-tools $}}
```

### Project Tool Configuration (.llm-md/config.json)
```json
{
  "tools": {
    "enabled": [
      "git-utils@1.2.0",
      "file-ops@latest", 
      "diagnostics@^2.0.0"
    ],
    "disabled": [
      "network-tools"
    ],
    "auto-install": true,
    "update-policy": "minor"
  },
  
  "agent-profiles": {
    "developer": {
      "tools": ["git-utils", "diagnostics", "file-ops"],
      "permissions": ["read-fs", "write-fs", "exec-shell"],
      "safe-mode": false
    },
    "reviewer": {
      "tools": ["file-ops", "search", "diagnostics"],
      "permissions": ["read-fs"],
      "safe-mode": true
    }
  }
}
```

## Tool Development and Publishing

### Development Workflow
```bash
# Initialize new tool
llm-md tool init my-tool
cd my-tool

# Test tool locally  
llm-md tool test
llm-md tool lint

# Install locally for testing
llm-md tool install . --dev

# Test with agent
llm-md agent test --tools=my-tool

# Package for distribution
llm-md tool pack

# Publish to registry
llm-md tool publish --registry=https://registry.llm-md.org
```

### Tool Template Generator
```markdown
<!-- Generate tool template -->
{{@dev:init-tool $ "my-awesome-tool" 
    --type=shell 
    --category=development
    --effects="read-fs,exec-shell"}}

<!-- Generates: -->
my-awesome-tool/
├── tool.json
├── scripts/template.sh
├── tests/basic-test.sh  
├── README.md
└── LICENSE
```

## Security and Trust Model

### Tool Verification
```markdown
<!-- Verify tool integrity -->
{{@tools:verify $ "git-utils@1.2.0"}}

<!-- Check tool security -->
{{@tools:audit $ "git-utils" --security-scan}}

<!-- Show tool permissions -->
{{@tools:permissions $ "git-utils"}}
```

### Trust Levels
```json
{
  "trust-policy": {
    "official": {
      "auto-install": true,
      "auto-update": true,
      "requires-confirmation": false
    },
    "verified": {
      "auto-install": false,
      "auto-update": false, 
      "requires-confirmation": true
    },
    "community": {
      "auto-install": false,
      "auto-update": false,
      "requires-confirmation": true,
      "security-scan": true
    },
    "unknown": {
      "auto-install": false,
      "blocked": true
    }
  }
}
```

### Digital Signatures
```bash
# Sign tool package
llm-md tool sign my-tool-1.0.0.tar.gz --key=~/.llm-md/keys/private.pem

# Verify signature
llm-md tool verify my-tool-1.0.0.tar.gz --trust-store=~/.llm-md/trusted-keys/
```

## Implementation Architecture

### Tool Manager Service (src/tools/manager.rkt)
```racket
(define (install-tool tool-spec #:scope [scope 'user] #:force? [force? #f])
  "Install tool from registry, URL, or local path"
  (define resolved-spec (resolve-tool-spec tool-spec))
  (define install-path (get-install-path resolved-spec scope))
  
  ;; Download and verify
  (define package (download-tool-package resolved-spec))
  (verify-tool-package package)
  
  ;; Check dependencies
  (resolve-dependencies package)
  
  ;; Install
  (extract-package package install-path)
  (run-install-hooks package)
  (register-installed-tool package scope))

(define (load-agent-tools agent-id profile-name)
  "Load tools for specific agent based on profile"
  (define profile (get-agent-profile profile-name))
  (define enabled-tools (profile-tools profile))
  
  (for ([tool-spec enabled-tools])
    (define tool-path (resolve-installed-tool tool-spec))
    (load-tool-for-agent agent-id tool-path)))
```

## LLM-MD Tools vs MCP Tools

### Architecture Comparison

| Aspect | LLM-MD Tools | MCP Tools |
|--------|--------------|-----------|
| **Execution** | Local scripts/binaries | Remote JSON-RPC servers |
| **Latency** | ~1-10ms (local exec) | ~50-200ms (network + RPC) |
| **Installation** | Package files to disk | Server setup + configuration |
| **Lifecycle** | Managed by LLM-MD | Separate server processes |
| **Distribution** | Archives/packages | Docker/services |
| **Security** | File permissions + sandbox | Network isolation |

### Performance Benefits

**LLM-MD Tools (Local Execution):**
```markdown
{{@file:read $ "large-file.txt"}}  
<!-- ~2ms - direct file system access -->

{{@search:text $ "pattern" |> @extract:field $ "line" |> @format:json $}}
<!-- ~5ms - pipe chain executes locally with native data types -->
```

**MCP Tools (Network RPC):**
```markdown
{{@mcp-file:read $ "large-file.txt"}}  
<!-- ~80ms - JSON-RPC call + file transfer over network -->

{{@mcp-search:text $ "pattern" |> @mcp-extract:field $ "line"}}
<!-- ~160ms - multiple RPC calls, serialize/deserialize between each step -->
```

### When to Use Each

**LLM-MD Tools (Recommended for):**
- ✅ **File operations** (read, write, search)
- ✅ **Local development tools** (git, build, test)
- ✅ **Text processing pipelines** 
- ✅ **Quick utilities** (format, validate, transform)
- ✅ **High-frequency operations**

**MCP Tools (Better for):**
- ✅ **External services** (APIs, databases, cloud)
- ✅ **Long-running processes** (monitoring, indexing)
- ✅ **Cross-language integration** (Python ML models, etc.)
- ✅ **Shared enterprise tools** (multiple teams)
- ✅ **Security-sensitive operations** (requiring network isolation)

### Hybrid Approach Examples

#### Example 1: Code Review Workflow

```markdown
<!-- FAST: Local git operations (~5ms total) -->
{{changes = @git:diff $ "HEAD~1..HEAD" --name-only}}
{{modified_files = @file:filter $ "@{changes}" --exists --type=source}}

<!-- FAST: Local file analysis (~15ms total) -->
{{content = @file:read $ "@{modified_files}" --batch}}
{{metrics = @code:analyze $ "@{content}" --complexity --security --style}}

<!-- SLOWER: External AI review via MCP (~2000ms) -->
{{ai_review = @mcp-openai:code-review $ "@{content}" 
                --context="@{metrics}" 
                --model=gpt-4 
                --focus=security,performance}}

<!-- FAST: Local report generation (~8ms) -->
{{report = @template:render $ "code-review" 
             --changes="@{changes}"
             --metrics="@{metrics}" 
             --ai_feedback="@{ai_review}"}}

<!-- SLOWER: External notification via MCP (~150ms) -->
{{@mcp-slack:notify $ "@{report}" --channel=#code-review}}
```

**Performance Breakdown:**
- Local operations: ~30ms total
- MCP operations: ~2150ms total  
- **Total time: ~2.2 seconds** (vs ~15+ seconds if everything was MCP)

#### Example 2: Documentation Generation Pipeline

```markdown
<!-- FAST: Local codebase scanning (~25ms) -->
{{rust_files = @file:find $ "src/" --pattern="*.rs" --recursive}}
{{functions = @rust:extract-functions $ "@{rust_files}" --with-docs --public-only}}
{{modules = @rust:extract-modules $ "@{rust_files}" --hierarchy}}

<!-- FAST: Local git history (~10ms) -->
{{recent_changes = @git:log $ "--since=1 month" --format=json}}
{{changed_functions = @git:blame $ "@{functions}" --recently-modified}}

<!-- SLOWER: AI documentation enhancement via MCP (~3000ms) -->
{{enhanced_docs = @mcp-claude:enhance-docs $ "@{functions}"
                    --context="@{modules}"
                    --style=technical
                    --add-examples=true}}

<!-- SLOWER: External API reference check via MCP (~800ms) -->
{{api_compat = @mcp-crates-io:check-compatibility $ "@{functions}" 
                 --version=latest}}

<!-- FAST: Local documentation generation (~50ms) -->
{{docs = @docs:generate $ --functions="@{enhanced_docs}" 
                          --modules="@{modules}"
                          --changes="@{recent_changes}"
                          --compatibility="@{api_compat}"}}

{{@file:write $ "target/docs/README.md" "@{docs}"}}
```

#### Example 3: CI/CD Pipeline with External Services

```markdown
<!-- FAST: Local build and test (~2000ms, but unavoidable) -->
{{build_result = @cargo:build $ --release --verbose}}
{{test_result = @cargo:test $ --all --coverage}}

<!-- FAST: Local artifact collection (~15ms) -->
{{artifacts = @file:find $ "target/release/" --pattern="*" --type=file}}
{{coverage = @coverage:parse $ "@{test_result}" --format=lcov}}

<!-- SLOWER: External security scan via MCP (~5000ms) -->
{{security_scan = @mcp-snyk:scan $ "@{artifacts}" --severity=high}}

<!-- SLOWER: External deployment via MCP (~10000ms) -->
{{deploy_result = @mcp-aws:deploy $ "@{artifacts}"
                    --environment=staging
                    --health-check=true
                    --rollback-on-failure=true}}

<!-- SLOWER: External monitoring setup via MCP (~500ms) -->
{{monitoring = @mcp-datadog:setup-alerts $ 
                 --service="@{deploy_result.service_name}"
                 --environment=staging}}

<!-- FAST: Local report generation (~20ms) -->
{{pipeline_report = @template:render $ "ci-report"
                      --build="@{build_result}"
                      --tests="@{test_result}" 
                      --security="@{security_scan}"
                      --deployment="@{deploy_result}"}}

<!-- SLOWER: External notifications (~300ms) -->
{{@mcp-teams:notify $ "@{pipeline_report}" --channel=deployments}}
```

#### Example 4: Real-time Development Assistant

```markdown
<!-- User types: "analyze this function for bugs" -->

<!-- FAST: Local context gathering (~5ms) -->
{{current_file = @editor:get-current-file $}}
{{cursor_function = @code:get-function-at-cursor $ "@{current_file}"}}
{{related_files = @code:find-dependencies $ "@{cursor_function}"}}

<!-- FAST: Local static analysis (~20ms) -->
{{syntax_check = @rust:check $ "@{current_file}" --json}}
{{lint_results = @clippy:run $ "@{current_file}" --pedantic}}

<!-- SLOWER: External AI analysis via MCP (~1500ms) -->
{{bug_analysis = @mcp-anthropic:analyze-code $ "@{cursor_function}"
                   --context="@{related_files}"
                   --focus=bugs,edge-cases
                   --model=claude-3.5-sonnet}}

<!-- FAST: Local suggestions integration (~5ms) -->
{{suggestions = @editor:format-suggestions $ "@{bug_analysis}" 
                  --with-fixes=true
                  --inline=true}}

{{@editor:show-suggestions $ "@{suggestions}"}}
```

**Key Benefits of Hybrid Approach:**

1. **Speed Where It Matters**: File ops, git, local analysis stay fast
2. **Power When Needed**: AI, external APIs, cloud services via MCP  
3. **Optimal Resource Usage**: No network calls for local operations
4. **Best of Both Worlds**: Fast feedback + powerful external processing
5. **Graceful Degradation**: Local tools work offline, MCP tools can timeout gracefully

```markdown
<!-- Error handling with fallbacks -->
{{ai_review = @mcp-openai:code-review $ "@{content}" --timeout=5s
              ||> @local-analyzer:review $ "@{content}" --fast-mode}}
<!-- Falls back to local analysis if AI service is slow/unavailable -->
```

### Implementation: Direct vs RPC Execution

**LLM-MD Tools - Direct Execution:**
```racket
(define (execute-local-tool tool-name operation args flags env)
  ;; Direct subprocess execution - minimal overhead
  (define tool-path (resolve-local-tool-path tool-name))
  (define command (build-command tool-path operation args flags))
  
  ;; ~1-5ms execution time
  (subprocess-execute command #:capture-output #t))
```

**MCP Tools - RPC Protocol:**
```racket
(define (execute-mcp-tool tool-name operation args flags env)
  ;; JSON-RPC over network - higher latency
  (define rpc-request (build-rpc-request tool-name operation args flags))
  
  ;; ~50-200ms including network + processing
  (http-post mcp-server-url rpc-request))
```

## Conclusion

This enhanced specification provides a comprehensive, production-ready tools system for LLM-MD with:

✅ **Formal grammar and clear semantics**  
✅ **Advanced pipe operations with error handling**  
✅ **Comprehensive security and permission model**  
✅ **Tool versioning and introspection**  
✅ **Resource controls and timeout management**  
✅ **Extensive testing and validation framework**  
✅ **Clear migration path for existing tools**

The system is designed to be:
- **Type-safe** with structured data flows and contract validation
- **Secure** with effect-based permissions and sandboxing
- **Robust** with comprehensive error handling and resource limits
- **Extensible** with custom tools and versioning support
- **Maintainable** with clear separation of concerns and extensive testing

Implementation can proceed incrementally, with each component building on the previous ones while maintaining backward compatibility during migration.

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

## Custom Tools System

### Unified TOML Tool Definition Format

Tools use a consistent TOML format whether defined in context messages, standalone files, or distributed packages.

#### Standard Tool Definition Schema

```toml
# Tool metadata (same format everywhere)
[tool]
name = "myproject"
description = "Project-specific development tools"
version = "1.0.0"
author = "Your Name <email@example.com>"
type = "shell"
safe_mode = true
requires = ["git", "npm"]  # External dependencies

# Global tool configuration
[tool.config]
base_path = "./scripts"
default_shell = "/bin/bash"
timeout = 30

# Operation definitions
[tool.operations.build]
description = "Build the project with optional flags"
command = "npm run build {--production} {--verbose}"
args = []
flags = ["production", "verbose"]
input_types = []
output_type = "string"

[tool.operations.test]
description = "Run tests with optional filter"
command = "npm test {filter} {--coverage} {--watch}"
args = ["filter?"]  # ? means optional
flags = ["coverage", "watch"]
input_types = []
output_type = "string"

[tool.operations.deploy]
description = "Deploy to specified environment"
command = "./scripts/deploy.sh {env} {--force} {--dry-run}"
args = ["env"]
flags = ["force", "dry-run"]
safe_mode = false  # Override default for this operation
input_types = []
output_type = "string"
```

#### Advanced Tool Examples

**Git Enhancement Tool:**
```toml
[tool]
name = "git-enhanced"
description = "Enhanced Git operations"
version = "2.1.0"
type = "shell"
safe_mode = true

[tool.operations.smart-commit]
description = "Add, commit, and push in one command"
command = "git add . && git commit -m '{message}' {--amend} && git push {origin} {branch}"
args = ["message", "origin?", "branch?"]  
flags = ["amend"]
input_types = []
output_type = "string"

[tool.operations.branch-cleanup]
description = "Clean up merged branches"
command = "git branch --merged | grep -v '\\*\\|main\\|develop' | xargs -n 1 git branch -d"
args = []
flags = ["force"]
input_types = []
output_type = "string"
```

**Documentation Generator Tool:**
```toml
[tool]
name = "docs-generator"
description = "Documentation generation from templates"
version = "1.2.0"
type = "template"
safe_mode = true

[tool.config]
template_dir = "./templates"
output_dir = "./docs"

[tool.operations.readme]
description = "Generate README from template"
template = """
# {title}

## Description
{description}

## Installation
```bash
{install_command}
```

## Usage
{usage_info}
"""
args = ["title", "description", "install_command", "usage_info"]
output_file = "README.md"
input_types = []
output_type = "string"

[tool.operations.api-docs]
description = "Generate API documentation"
template_file = "api-docs.md.tmpl"
args = ["api_spec", "version"]
flags = ["include-examples"]
input_types = ["hash"]  # Can accept structured API data via pipe
output_type = "string"
```

**HTTP API Tool:**
```toml
[tool]
name = "api-client"
description = "REST API testing and interaction"
version = "1.0.0"
type = "http"
safe_mode = true

[tool.config]
base_url = "https://api.example.com"
timeout = 10
retry_count = 3

[tool.config.headers]
"Accept" = "application/json"
"User-Agent" = "LLM-MD-Tools/1.0"

[tool.operations.get]
description = "GET request to API endpoint"
method = "GET"
path = "/{endpoint}"
args = ["endpoint"]
flags = ["format", "auth"]
input_types = []
output_type = "hash"

[tool.operations.post]
description = "POST data to API endpoint"
method = "POST"
path = "/{endpoint}"
args = ["endpoint", "data"]
flags = ["async"]
input_types = ["hash", "string"]
output_type = "hash"
```

### Tool Distribution Methods

#### 1. Context Message Tools (Inline Definition)

In context messages, tools use the same schema but nested under `[tools.toolname]`:

```toml
# In context message - same schema, different nesting
[tools.myproject]
description = "Project tools"
version = "1.0.0"
type = "shell"
safe_mode = true

[tools.myproject.config]
base_path = "./scripts"

[tools.myproject.operations.build]
description = "Build the project"
command = "npm run build {--production}"
args = []
flags = ["production"]
input_types = []
output_type = "string"
```

#### 2. Standalone Tool Files

**File: `tools/myproject.toml`**
```toml
[tool]
name = "myproject"
description = "Project-specific development tools"
version = "1.0.0"
type = "shell"
# ... complete tool definition using same schema
```

**File: `tools/git-enhanced.toml`**
```toml
[tool]
name = "git-enhanced"
description = "Enhanced Git operations"
version = "2.1.0"
type = "shell"
# ... complete tool definition using same schema
```

#### 3. Distributed Tool Packages

**File: `~/.llm-md/tools/community/react-tools.toml`**
```toml
[tool]
name = "react-tools"
description = "React development utilities"
version = "2.3.1"
author = "React Community <tools@react.dev>"
homepage = "https://github.com/react-community/llm-md-tools"
license = "MIT"
type = "shell"

[tool.dependencies]
node = ">= 16.0.0"
npm = ">= 8.0.0"

[tool.config]
base_path = "./node_modules/.bin"

[tool.operations.create-component]
description = "Create a new React component"
command = "npx create-react-component {name} {--typescript} {--styled}"
args = ["name"]
flags = ["typescript", "styled"]
input_types = []
output_type = "string"

[tool.operations.build]
description = "Build React application"
command = "npm run build {--production} {--analyze}"
args = []
flags = ["production", "analyze"]
input_types = []
output_type = "string"
```

#### 4. Tool Registries Configuration

**File: `~/.llm-md/config/registries.toml`**
```toml
[registries.official]
url = "https://tools.llm-md.org/registry"
enabled = true
priority = 1

[registries.community]
url = "https://community-tools.llm-md.org/registry"
enabled = true
priority = 2

[registries.local]
path = "./tools"
enabled = true
priority = 0  # Highest priority
```

### Tool Loading and Discovery

#### Tool Resolution Order

LLM-MD discovers and loads tools in this priority order:

1. **Context Message Tools** (highest priority) - defined inline in current context
2. **Local Project Tools** - `./tools/*.toml` files in current directory
3. **User Tools** - `~/.llm-md/tools/*.toml` user-installed tools
4. **Registry Tools** - tools from configured registries
5. **Built-in Tools** (lowest priority) - core system tools

#### Tool Loading System (src/tools/loader.rkt)

```racket
#lang racket

(require racket/contract
         racket/file
         "toml-parser.rkt"
         "registry.rkt"
         "../logging.rkt")

(provide (contract-out
  [load-all-tools! (-> environment? void?)]
  [load-tool-from-file (-> path-string? (or/c custom-tool? #f))]
  [discover-tools (-> (listof path-string?))]
  [resolve-tool-conflicts (-> (listof custom-tool?) (listof custom-tool?))]))

;; Load tools from all sources
(define (load-all-tools! env)
  (define all-tools '())
  
  ;; 1. Load context message tools (already loaded)
  (define context-tools (lookup-variable/default "__context_tools" env '()))
  (set! all-tools (append all-tools context-tools))
  
  ;; 2. Load local project tools
  (define local-tools (load-tools-from-directory "./tools"))
  (set! all-tools (append all-tools local-tools))
  
  ;; 3. Load user tools
  (define user-tools (load-tools-from-directory "~/.llm-md/tools"))
  (set! all-tools (append all-tools user-tools))
  
  ;; 4. Load registry tools
  (define registry-tools (load-tools-from-registries))
  (set! all-tools (append all-tools registry-tools))
  
  ;; 5. Resolve conflicts and register
  (define resolved-tools (resolve-tool-conflicts all-tools))
  (for ([tool resolved-tools])
    (register-custom-tool! tool env))
  
  (log-info "Loaded ~a custom tools" (length resolved-tools)))

;; Load tools from directory
(define (load-tools-from-directory dir-path)
  (with-handlers ([exn:fail:filesystem? (λ (e) '())])
    (define expanded-path (expand-user-path dir-path))
    (if (directory-exists? expanded-path)
        (filter-map load-tool-from-file 
                    (find-files expanded-path #rx"\\.toml$"))
        '())))

;; Load single tool from TOML file
(define (load-tool-from-file file-path)
  (with-handlers ([exn:fail? (λ (e) 
                               (log-error "Failed to load tool from ~a: ~a" 
                                         file-path (exn-message e))
                               #f)])
    (define toml-data (parse-toml-file file-path))
    (parse-tool-from-toml toml-data file-path)))

;; Parse tool from TOML data
(define (parse-tool-from-toml toml-data source-path)
  (define tool-section (hash-ref toml-data 'tool #f))
  (unless tool-section
    (error 'parse-tool "Missing [tool] section in ~a" source-path))
  
  (define name (hash-ref tool-section 'name))
  (define description (hash-ref tool-section 'description ""))
  (define version (hash-ref tool-section 'version "1.0.0"))
  (define tool-type (hash-ref tool-section 'type "shell"))
  (define safe-mode (hash-ref tool-section 'safe_mode #t))
  (define operations (hash-ref toml-data 'tool.operations (hash)))
  
  (custom-tool name description tool-type safe-mode
               (parse-operations-from-toml operations)
               (hash 'version version
                     'source source-path
                     'config (hash-ref toml-data 'tool.config (hash)))))

;; Resolve tool name conflicts (higher priority wins)
(define (resolve-tool-conflicts tools)
  (define tool-map (make-hash))
  
  (for ([tool tools])
    (define tool-name (custom-tool-name tool))
    (define existing (hash-ref tool-map tool-name #f))
    
    (cond
      [(not existing) 
       (hash-set! tool-map tool-name tool)]
      [(tool-has-higher-priority? tool existing)
       (log-warning "Tool '~a' from ~a overrides version from ~a"
                   tool-name 
                   (tool-source tool)
                   (tool-source existing))
       (hash-set! tool-map tool-name tool)]))
  
  (hash-values tool-map))

;; Check tool priority (lower number = higher priority)
(define (tool-has-higher-priority? tool1 tool2)
  (< (tool-priority tool1) (tool-priority tool2)))

(define (tool-priority tool)
  (define source (tool-source tool))
  (cond
    [(string-contains? source "context") 0]    ; Context tools
    [(string-contains? source "./tools") 1]    ; Local project tools  
    [(string-contains? source "~/.llm-md") 2]  ; User tools
    [else 3]))  ; Registry tools

(define (tool-source tool)
  (hash-ref (custom-tool-metadata tool) 'source "unknown"))
```

#### Tool Installation and Management

**Install Tool from Registry:**
```bash
llm-md tool install react-tools
llm-md tool install git-enhanced@2.1.0
llm-md tool install community/typescript-tools
```

**Tool Management Commands:**
```bash
llm-md tool list                    # List installed tools
llm-md tool search "react"          # Search registry for tools
llm-md tool info react-tools        # Show tool information
llm-md tool update react-tools      # Update to latest version
llm-md tool remove old-tool         # Uninstall tool
```

**Tool Version Management:**
```toml
# In project-specific .llm-md/tools.toml
[dependencies]
react-tools = "^2.3.0"
git-enhanced = "~2.1.0"
docs-generator = "1.2.0"

[dev-dependencies]
debug-tools = "latest"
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
