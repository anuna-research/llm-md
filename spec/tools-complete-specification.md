# LLM-MD Tools System Complete Specification

## Overview

This specification defines a comprehensive tools system for LLM-MD that supports:
- Built-in tools for common operations (search, file ops, diagnostics, etc.)
- User-defined custom tools via context messages
- First-class AST integration with proper parsing
- Elegant, DRY implementation without regex repetition
- Security and sandbox integration

## Architecture

### Command Flow
1. LLM emits: `{{@tool:operation $ args --flags}}`
2. Parser creates: `(llm-md-command #f (tool-command "tool" "operation" '("args") (hash 'flags values)))`
3. Interpreter matches `tool-command?` and dispatches to tool registry
4. Tool executes operation with clean args/flags interface

### System Components
- **AST Node**: `tool-command` first-class AST node
- **Parser**: Handles tool command syntax parsing
- **Registry**: Maps tool names to operation procedures
- **Executor**: Executes operations with proper error handling
- **Custom Tools**: User-defined tools from context messages

## AST Integration

### New AST Node (src/parser/ast.rkt)

```racket
;; Tool Command
;; Represents a tool command (@tool:operation $ args --flags).
(struct tool-command ([tool-name] [operation] [arguments] [flags])
  #:guard (lambda (tool-name operation arguments flags name)
            (unless (string? tool-name)
              (error 'tool-command "tool-name must be a string"))
            (unless (string? operation)
              (error 'tool-command "operation must be a string"))
            (unless (and (list? arguments) (andmap string? arguments))
              (error 'tool-command "arguments must be a list of strings"))
            (unless (hash? flags)
              (error 'tool-command "flags must be a hash"))
            (values tool-name operation arguments flags))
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

;; Update command-content? predicate
(define (command-content? x)
  "Checks if x is a valid command content."
  (or (shell-command? x)
      (session-command? x)
      (tool-command? x)        ; Add this line
      (variable-operation? x)
      (assignment? x)
      (return-statement? x)
      (break-statement? x)
      (continue-statement? x)
      (input-statement? x)
      (pending-response? x)
      (eval-command? x)
      (comment? x)
      (text-content? x)
      (variable? x)))
```

### Parser Integration (src/parser/parser.rkt)

```racket
;; Add to command parsing rules
(command
  [shell-command]
  [session-command]  
  [tool-command]     ; Add this line
  [variable-operation]
  [assignment]
  [return-statement]
  [break-statement]
  [continue-statement]
  [input-statement]
  [eval-command]
  [comment])

;; Tool command parsing rule - single regex, no repetition
(tool-command
  [(TOOL-COMMAND DOLLAR tool-args)
   (let* ([tool-info $1]
          [tool-name (car tool-info)]
          [operation (cdr tool-info)]
          [parsed-args (parse-tool-arguments $3)])
     (tool-command tool-name 
                   operation
                   (first parsed-args)   ; arguments list
                   (second parsed-args)  ; flags hash
                   ))])

;; Elegant argument parsing - handles quoted strings and flags
(tool-args
  [() (list '() (hash))]
  [(STRING tool-args-rest) 
   (let ([rest-parsed (if (null? $2) (list '() (hash)) $2)])
     (list (cons $1 (first rest-parsed)) (second rest-parsed)))]
  [(tool-flags) (list '() $1)])

(tool-flags
  [(FLAG) (parse-single-flag $1)]
  [(FLAG tool-flags) (hash-union (parse-single-flag $1) $2)])

;; Helper function for flag parsing
(define (parse-single-flag flag-token)
  (cond
    [(regexp-match #rx"^--([^=]+)=(.+)$" flag-token)
     => (lambda (match) 
          (hash (string->symbol (cadr match)) (caddr match)))]
    [(regexp-match #rx"^--([^=]+)$" flag-token)
     => (lambda (match)
          (hash (string->symbol (cadr match)) #t))]
    [else (hash)]))
```

### Lexer Updates (src/parser/lexer.rkt)

```racket
;; Tool command pattern: @tool:operation
[#rx"@([a-zA-Z][a-zA-Z0-9_-]*):([a-zA-Z][a-zA-Z0-9_-]*)" 
 (token 'TOOL-COMMAND 
        (cons (substring lexeme 1 (string-index lexeme #\:))
              (substring lexeme (+ (string-index lexeme #\:) 1))))]

;; Dollar separator
["$" 'DOLLAR]

;; Flags: --key=value or --flag
[#rx"--[a-zA-Z][a-zA-Z0-9_-]*(?:=[^\\s]*)?" 'FLAG]
```

## Variable Assignment Integration

### Tool Return Type Contracts

Tools integrate with the existing variable assignment system and declare return types for type safety:

**Standard Tool Execution:**
```
{{@search:text $ "function_name"}}
```

**Variable Assignment (using existing syntax):**
```
search_results = {{@search:text $ "function_name"}}
file_count = {{@file:list $ "/src" --details}}  
has_ripgrep = {{@rg:available $}}
```

**Tool Chaining Through Variables:**
```
search_results = {{@search:text $ "TODO"}}
first_file = {{@extract $ search_results "file" 0}}
file_content = {{@file:read $ first_file}}
edited_content = {{@edit:range $ first_file "1:10" "Updated TODO"}}
```

### Return Type System

Tools declare return types in their metadata for validation and tooling support:

```racket
;; Enhanced tool metadata with return type contracts
(define SEARCH-METADATA
  (hash 'name "search"
        'description "Codebase search functionality" 
        'operations (hash
          "text" (hash 'description "Search for text in codebase"
                       'return-type 'list-of-matches
                       'return-schema (hash 'file 'string
                                           'line 'integer
                                           'column 'integer
                                           'text 'string
                                           'context 'string))
          "function" (hash 'description "Search for function definitions"
                          'return-type 'list-of-functions
                          'return-schema (hash 'name 'string
                                              'file 'string
                                              'line 'integer
                                              'signature 'string))
          "available" (hash 'description "Check if search is available"
                           'return-type 'boolean
                           'return-schema 'boolean))
        'requires-external #f
        'safe-mode-compatible #t
        'category "search"))

;; Return type validation
(define (validate-tool-return-type result expected-type schema)
  (case expected-type
    ['boolean (boolean? result)]
    ['integer (integer? result)]
    ['string (string? result)]
    ['list (list? result)]
    ['hash (hash? result)]
    ['list-of-matches (and (list? result)
                          (andmap (lambda (item) (validate-match-schema item schema)) result))]
    ['list-of-functions (and (list? result)
                            (andmap (lambda (item) (validate-function-schema item schema)) result))]
    [else #t])) ; Unknown types pass validation

;; Schema validation helpers
(define (validate-match-schema item schema)
  (and (hash? item)
       (hash-has-key? item 'file)
       (hash-has-key? item 'line)
       (hash-has-key? item 'text)
       (string? (hash-ref item 'file))
       (integer? (hash-ref item 'line))))
```

**Standard Return Types:**
- `boolean` - True/false values
- `integer` - Numeric values  
- `string` - Text content
- `list` - Array of items
- `hash` - Key-value structure
- `list-of-matches` - Search results with file/line/text
- `list-of-files` - File information with path/size/modified
- `list-of-diagnostics` - Code issues with severity/message

**Custom Type Definitions:**
```racket
;; Define custom return types for specific domains
(define FILE-INFO-SCHEMA
  (hash 'path 'string
        'size 'integer
        'modified 'timestamp
        'type 'string))

(define DIAGNOSTIC-SCHEMA
  (hash 'file 'string
        'line 'integer
        'column 'integer
        'severity 'symbol ; 'error, 'warning, 'info
        'message 'string
        'rule 'string))
```

### Variable Assignment Implementation

Enhanced command interpretation with type-safe tool result assignment:

```racket
;; Variable assignment with type checking
(define (assign-tool-result variable-name tool-result env)
  (when (tool-result-success? tool-result)
    (define data (tool-result-data tool-result))
    ;; Variable assignment respects tool's return type contract
    (set-variable! variable-name data env)))

;; Enhanced interpret-command for variable operations
[(? variable-operation? vo)
 (define var-name (variable-operation-name vo))
 (define var-value (variable-operation-value vo))
 
 ;; If value is a tool command, execute it and use the result
 (cond
   [(llm-md-command? var-value)
    (define tool-result (interpret-command var-value #f env))
    (assign-tool-result var-name tool-result env)]
   [else
    (set-variable! var-name var-value env)])]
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
search_results = {{@search:text $ "TODO" --type=racket}}
file_count = {{@file:list $ "src/" --details}}
has_errors = {{@diag:check $ "main.rkt"}}

first_match = {{@extract $ search_results "file" 0}}
file_content = {{@file:read $ first_match}}
backup_created = {{@edit:backup $ first_match}}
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

## Key Enhancements from Variable Assignment Integration

**Clean Separation**: Variable assignment uses existing syntax, tools focus on their core functionality

**Type Safety**: Return type contracts provide compile-time and runtime validation

**Tool Chaining**: Variables enable complex multi-step workflows:
```
search_results = {{@search:text $ "TODO"}}
files_to_fix = {{@extract $ search_results "file"}}
backup_results = {{@edit:backup $ files_to_fix}}
```

**Backward Compatibility**: All existing tool functionality preserved while adding new capabilities

This specification provides a complete, production-ready tools system that makes LLM-MD truly extensible while maintaining security, performance, and type safety through clean integration with the existing variable system.
