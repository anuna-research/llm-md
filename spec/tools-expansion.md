# Tools Submodule Expansion Specification

## Overview

This specification defines the expansion of the `src/tools/` submodule to include additional agent-facing tools using llm-md-command syntax patterns for consistent tool invocation.

## Current Tools Analysis

### Existing Tools (src/tools/)
- `file-utils.rkt` - File path resolution, image processing
- `web-fetch.rkt` - URL fetching, HTML content extraction  
- `fuzzy-match.rkt` - Fuzzy string matching algorithm
- `patch.rkt` - File patching, modification tracking, backup system
- `fix-diff.rkt` - Diff utilities and patch application
- `sandbox.rkt` - Sandboxing capabilities for safe execution
- `shell-session.rkt` - Shell session management with `@session:` and `@shell:` commands

## LLM-MD Command Syntax Pattern

Following the existing llm-md-command pattern, all new tools will use the `{{@tool:operation $ args}}` syntax:

```
{{@tool:operation $ args}}
```

This creates an `llm-md-command` AST node with `session-command` content that gets handled by `interpret-command` in `commands.rkt`.

### Variable Assignment Integration

Tools integrate with the existing variable assignment system:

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

**Tool Return Type Contracts:**
Tools declare their return types in metadata to enable proper variable assignment and type checking.

## Required New Tools

### 1. codebase-search.rkt

**Command Syntax:**
```
{{@search:text $ "query string" --type=racket --context=3}}
{{@search:pattern $ "regex_pattern" --files="*.rkt"}}
{{@search:function $ "function_name" --exact}}
{{@search:class $ "class_name" --with-methods}}
```

**Interface:**
```racket
(provide (contract-out
  [handle-search-command (-> string? environment? string?)]
  [search-codebase (-> string? hash? (listof hash?))]
  [search-by-pattern (-> string? hash? (listof hash?))]
  [search-functions (-> string? hash? (listof hash?))]))
```

**Command Handler Pattern:**
```racket
(define (handle-search-command command-text env)
  (match command-text
    [(regexp #rx"^@search:text\\s+\\$\\s+\"([^\"]+)\"(?:\\s+(.*))?$" (list _ query args))
     (search-text-with-args query args env)]
    [(regexp #rx"^@search:pattern\\s+\\$\\s+\"([^\"]+)\"(?:\\s+(.*))?$" (list _ pattern args))
     (search-pattern-with-args pattern args env)]
    ;; ...additional patterns
    ))
```

### 2. ripgrep.rkt

**Command Syntax:**
```
{{@rg:search $ "pattern" --type=racket --context=3}}
{{@rg:files $ "pattern" --glob="*.rkt"}}
{{@rg:available $}}
```

**Interface:**
```racket
(provide (contract-out
  [handle-rg-command (-> string? environment? string?)]
  [rg-search-with-options (-> string? hash? (listof hash?))]
  [rg-check-availability (-> boolean?)]))
```

### 3. glob.rkt

**Command Syntax:**
```
{{@glob:match $ "pattern" --base-dir="/path"}}
{{@glob:files $ "pattern1,pattern2" --recursive}}
{{@glob:validate $ "pattern"}}
```

**Interface:**
```racket
(provide (contract-out
  [handle-glob-command (-> string? environment? string?)]
  [glob-match-with-options (-> string? hash? (listof string?))]
  [glob-validate-pattern (-> string? boolean?)]))
```

### 4. file-operations.rkt

**Command Syntax:**
```
{{@file:list $ "path" --details --filter="*.rkt"}}
{{@file:read $ "path" --encoding=utf-8 --lines=1-100}}
{{@file:create $ "path" "content" --backup}}
{{@file:format $ "path" --formatter=racket}}
{{@file:metadata $ "path"}}
```

**Interface:**
```racket
(provide (contract-out
  [handle-file-command (-> string? environment? string?)]
  [list-files-with-options (-> string? hash? (listof hash?))]
  [read-file-with-options (-> string? hash? (or/c string? #f))]
  [create-file-with-options (-> string? string? hash? boolean?)]))
```

### 5. diagnostics.rkt

**Command Syntax:**
```
{{@diag:syntax $ "file_path"}}
{{@diag:lint $ "file_path" --linter=raco-review}}
{{@diag:types $ "file_path"}}
{{@diag:all $ "file_path"}}
```

**Interface:**
```racket
(provide (contract-out
  [handle-diag-command (-> string? environment? string?)]
  [get-all-diagnostics (-> string? hash? (listof hash?))]
  [format-diagnostics (-> (listof hash?) string?)]))
```

### 6. mermaid.rkt

**Command Syntax:**
```
{{@mermaid:flowchart $ "data_structure" --direction=TD}}
{{@mermaid:sequence $ "interactions" --theme=default}}
{{@mermaid:validate $ "mermaid_code"}}
{{@mermaid:render $ "mermaid_code" "output_path" --format=png}}
```

**Interface:**
```racket
(provide (contract-out
  [handle-mermaid-command (-> string? environment? string?)]
  [generate-diagram-from-data (-> any/c string? hash? string?)]
  [validate-mermaid-syntax (-> string? boolean?)]))
```

### 7. web-search.rkt

**Command Syntax:**
```
{{@web:search $ "query" --limit=10 --source=google}}
{{@web:github $ "query" --repo="owner/name" --type=code}}
{{@web:stackoverflow $ "query" --tags="racket,programming"}}
{{@web:docs $ "query" "domain" --deep}}
```

**Interface:**
```racket
(provide (contract-out
  [handle-web-command (-> string? environment? string?)]
  [search-web-with-options (-> string? hash? (listof hash?))]
  [search-github-with-options (-> string? hash? (listof hash?))]))
```

### 8. think.rkt

**Command Syntax:**
```
{{@think:reason $ "problem_statement" --steps=5}}
{{@think:chain $ "thought1,thought2,thought3" --context="..."}}
{{@think:reflect $ "previous_reasoning" --critique}}
{{@think:analyze $ "problem" --framework=5w1h}}
```

**Interface:**
```racket
(provide (contract-out
  [handle-think-command (-> string? environment? string?)]
  [reasoning-step-with-context (-> string? hash? string?)]
  [chain-of-thought-with-options (-> (listof string?) hash? (listof string?))]))
```

### 9. planner.rkt

**Command Syntax:**
```
{{@plan:create $ "goal_description" --constraints="..."}}
{{@plan:step $ "plan_id" "step_number" --execute}}
{{@plan:validate $ "plan_data"}}
{{@plan:decompose $ "complex_goal" --depth=3}}
```

**Interface:**
```racket
(provide (contract-out
  [handle-plan-command (-> string? environment? string?)]
  [create-plan-with-options (-> string? hash? hash?)]
  [execute-plan-step-with-context (-> string? string? hash? (or/c hash? #f))]))
```

### 10. edit-operations.rkt

**Command Syntax:**
```
{{@edit:range $ "file_path" "start_line:end_line" "new_content" --backup}}
{{@edit:undo $ "file_path" --steps=1}}
{{@edit:history $ "file_path" --limit=10}}
{{@edit:multi $ "file_path" "edit_list" --atomic}}
{{@edit:preview $ "file_path" "edit_data"}}
```

**Interface:**
```racket
(provide (contract-out
  [handle-edit-command (-> string? environment? string?)]
  [edit-file-range-with-options (-> string? string? string? hash? boolean?)]
  [undo-edits-with-options (-> string? hash? boolean?)]))
```

### 11. tool-discovery.rkt

**Command Syntax:**
```
{{@tools:list $}}
{{@tools:describe $ "tool_name"}}
{{@tools:help $ "tool_name" "operation"}}
{{@tools:available $}}
{{@tools:capabilities $ --format=json}}
```

**Interface:**
```racket
(provide (contract-out
  [handle-tools-command (-> string? environment? string?)]
  [list-available-tools (-> (listof hash?))]
  [describe-tool (-> string? (or/c hash? #f))]
  [get-tool-help (-> string? string? (or/c string? #f))]
  [check-tool-availability (-> string? boolean?)]))
```

**Purpose:** Tool discovery and introspection for agents

**Key Functions:**
- List all available tools and their operations
- Get detailed descriptions of specific tools
- Provide usage help for tool operations
- Check external tool availability (ripgrep, formatters, etc.)
- Export tool capabilities in structured formats

**Metadata Format:**
```racket
(define TOOL-METADATA
  (hash 'name "search"
        'description "Codebase search functionality"
        'operations (list
          (hash 'name "text" 
                'description "Search for text in codebase"
                'syntax "{{@search:text $ \"query\" --type=racket --context=3}}"
                'args (list
                  (hash 'name "query" 'type "string" 'required #t)
                  (hash 'name "type" 'type "string" 'required #f)
                  (hash 'name "context" 'type "integer" 'required #f)))
          ;; ... more operations
          )
        'requires-external #f
        'safe-mode-compatible #t
        'category "search"))
```

## Implementation Pattern

### Use-Tool Interface

All tools implement a standardized `use-tool` interface for consistent CLI integration:

```racket
;; Core tool interface - implemented by every tool module
(provide (contract-out
  [use-tool (-> string? string? (listof string?) environment? tool-result?)]
  [tool-available? (-> boolean?)]
  [tool-metadata (-> hash?)]))

;; Standardized tool result structure
(struct tool-result ([success?] [data] [message] [format]) #:transparent)

;; Tool result constructors
(define (tool-success data [message ""] [format 'text])
  (tool-result #t data message format))

(define (tool-error message [data #f] [format 'text])
  (tool-result #f data message format))

;; Universal tool dispatcher
(define (use-tool tool-name operation args env)
  (with-handlers ([exn:fail? (λ (e) (tool-error (exn-message e)))])
    (case tool-name
      ["search"] (require "../tools/codebase-search.rkt")
                 (use-tool "search" operation args env)]
      ["rg"] (require "../tools/ripgrep.rkt")
             (use-tool "rg" operation args env)]
      ["glob"] (require "../tools/glob.rkt")
               (use-tool "glob" operation args env)]
      ;; ... other tools
      [else (tool-error (format "Unknown tool: ~a" tool-name))])))
```

### Command Registration

Tools are registered through a unified dispatcher in `commands.rkt`:

```racket
;; Unified tool command handler
[(? session-command? sc)
 (let* ([session-name (session-command-session-name sc)]
        [command-text (session-command-command sc)])
   (cond
     ;; Tool command pattern: @tool:operation
     [(regexp-match #rx"^@([^:]+):(.+)$" command-text)
      => (lambda (matches)
           (define tool-name (cadr matches))
           (define operation-and-args (caddr matches))
           (handle-tool-command tool-name operation-and-args env))]
     ;; Fall through to existing session/shell handlers
     [else (handle-existing-session-commands sc env)]))]

;; Generic tool command handler
(define (handle-tool-command tool-name operation-and-args env)
  (define-values (operation args) (parse-tool-command operation-and-args))
  (define result (use-tool tool-name operation args env))
  (format-tool-result result))
```

### Tool Return Type Contracts

Tools declare their return types in metadata for proper variable assignment:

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

### Tool Implementation Pattern

Tools implement structured return types with validation:

```racket
;; Example: codebase-search.rkt
#lang racket

(require racket/contract
         "../interpreter/environment.rkt"
         "../logging.rkt")

(provide (contract-out
  [use-tool (-> string? string? (listof any/c) environment? tool-result?)]
  [tool-available? (-> boolean?)]
  [tool-metadata (-> hash?)]))

;; Tool metadata with return type contracts (defined above)
(define (tool-metadata) SEARCH-METADATA)

;; Main tool interface
(define (use-tool tool-name operation args env)
  (unless (equal? tool-name "search")
    (error 'use-tool "Tool mismatch: expected 'search', got '~a'" tool-name))
  
  (define operation-metadata (hash-ref (hash-ref SEARCH-METADATA 'operations) operation #f))
  (unless operation-metadata
    (error 'use-tool "Unknown operation: ~a" operation))
  
  (define result-data
    (case operation
      ["text"] (search-text-implementation (car args) (get-options args) env)]
      ["function"] (search-function-implementation (car args) (get-options args) env)]
      ["available"] (search-available-implementation)]
      [else (error 'use-tool "Unimplemented operation: ~a" operation)]))
  
  ;; Validate return type matches contract
  (define expected-type (hash-ref operation-metadata 'return-type))
  (define expected-schema (hash-ref operation-metadata 'return-schema))
  
  (unless (validate-tool-return-type result-data expected-type expected-schema)
    (log-warning "Tool ~a:~a returned data that doesn't match contract" tool-name operation))
  
  (tool-success result-data))

;; Implementation functions with proper return types
(define (search-text-implementation query options env)
  ;; Returns list-of-matches as per contract
  (define results (perform-text-search query options))
  (map (lambda (match)
         (hash 'file (match-file match)
               'line (match-line match)
               'column (match-column match)
               'text (match-text match)
               'context (match-context match)))
       results))

(define (search-available-implementation)
  ;; Returns boolean as per contract
  #t)

(define (get-options args)
  (if (and (> (length args) 1) (hash? (last args)))
      (last args)
      (hash)))
```

### Argument Parsing

Standardized argument parsing across all tools:

```racket
(define (parse-tool-command operation-and-args)
  ;; Parse: "operation $ arg1 arg2 --flag --key=value"
  (match operation-and-args
    [(regexp #rx"^([^$]+)\\$\\s*(.*)$" (list _ operation args-str))
     (values (string-trim operation)
             (if (string=? (string-trim args-str) "")
                 '()
                 (parse-args-list args-str)))]
    [_
     (values operation-and-args '())]))

(define (parse-args-list args-str)
  (define args '())
  (define options (make-hash))
  
  (for ([token (string-split args-str)])
    (match token
      ;; --key=value
      [(regexp #rx"^--([^=]+)=(.+)$" (list _ key value))
       (hash-set! options (string->symbol key) value)]
      ;; --flag
      [(regexp #rx"^--([^=]+)$" (list _ flag))
       (hash-set! options (string->symbol flag) #t)]
      ;; Regular argument
      [_
       (set! args (append args (list token)))]))
  
  (append args (list options)))
```

### Result Formatting

Standardized result formatting for different output types:

```racket
(define (format-tool-result result)
  (match result
    [(tool-result success? data message format)
     (if success?
         (case format
           ['text (format "~a~a~a" 
                         (if (string=? message "") "" (format "~a\n" message))
                         data
                         "")]
           ['json (format "~a~a" 
                         (if (string=? message "") "" (format "~a\n" message))
                         (jsexpr->string data))]
           ['table (format "~a~a" 
                          (if (string=? message "") "" (format "~a\n" message))
                          (format-table data))]
           [else (format "~a" data)])
         (format "Error: ~a" message))]))

(define (format-table data)
  ;; Format list of hashes as a table
  (if (and (list? data) (not (null? data)) (hash? (car data)))
      (let* ([headers (hash-keys (car data))]
             [rows (map (lambda (row) (map (lambda (h) (hash-ref row h "")) headers)) data)])
        (string-join
         (cons (string-join headers "\t")
               (map (lambda (row) (string-join row "\t")) rows))
         "\n"))
      (format "~a" data)))
```

### Tool Registry Integration

Central tool registry for discovery and dispatch:

```racket
;; src/tools/registry.rkt
#lang racket

(provide (contract-out
  [register-tool! (-> string? module-path? void?)]
  [get-tool-module (-> string? (or/c module-path? #f))]
  [list-registered-tools (-> (listof string?))]
  [tool-registered? (-> string? boolean?)]))

;; Global tool registry
(define TOOL-MODULES (make-hash))

;; Register a tool module
(define (register-tool! tool-name module-path)
  (hash-set! TOOL-MODULES tool-name module-path))

;; Get tool module path
(define (get-tool-module tool-name)
  (hash-ref TOOL-MODULES tool-name #f))

;; List all registered tools
(define (list-registered-tools)
  (hash-keys TOOL-MODULES))

;; Check if tool is registered
(define (tool-registered? tool-name)
  (hash-has-key? TOOL-MODULES tool-name))

;; Register built-in tools
(register-tool! "search" "../tools/codebase-search.rkt")
(register-tool! "rg" "../tools/ripgrep.rkt")
(register-tool! "glob" "../tools/glob.rkt")
(register-tool! "file" "../tools/file-operations.rkt")
(register-tool! "diag" "../tools/diagnostics.rkt")
(register-tool! "mermaid" "../tools/mermaid.rkt")
(register-tool! "web" "../tools/web-search.rkt")
(register-tool! "think" "../tools/think.rkt")
(register-tool! "plan" "../tools/planner.rkt")
(register-tool! "edit" "../tools/edit-operations.rkt")
(register-tool! "tools" "../tools/tool-discovery.rkt")
```

### Enhanced Tool Dispatcher

Updated dispatcher using the registry:

```racket
;; Enhanced universal tool dispatcher
(define (use-tool tool-name operation args env)
  (with-handlers ([exn:fail? (λ (e) (tool-error (exn-message e)))])
    (define module-path (get-tool-module tool-name))
    (unless module-path
      (error 'use-tool "Unknown tool: ~a" tool-name))
    
    ;; Dynamically require and call the tool
    (define tool-module (dynamic-require module-path #f))
    (define tool-use-proc (dynamic-require module-path 'use-tool))
    (define tool-available-proc (dynamic-require module-path 'tool-available?))
    
    ;; Check availability
    (unless (tool-available-proc)
      (error 'use-tool "Tool '~a' is not available" tool-name))
    
    ;; Call the tool
    (tool-use-proc tool-name operation args env)))
```

### Output Format

Standardized output format for agent consumption:

```racket
(define (format-tool-result result-data operation-type)
  (match operation-type
    ['search (format-search-results result-data)]
    ['file-op (format-file-operation-result result-data)]
    ['diagnostic (format-diagnostic-results result-data)]
    [_ (format "~a" result-data)]))
```

## Integration Points

### Parser Integration

The existing parser in `parser.rkt` already handles the `@tool:operation` syntax through the session-command parsing logic. No changes needed.

### AST Integration

Uses existing `session-command` AST node structure. The `session-name` field will be `#f` for tool commands, and `command` field contains the full `@tool:operation args` string.

### Environment Integration

All tools have access to:
- Current environment variables via `lookup-variable`
- File system context via `current-root-directory`
- Sandbox settings via `sandbox.rkt` integration
- Logging via `../logging.rkt`

### Agent System Integration

Tools integrate with the agent system through:
- Agent-specific access controls
- Environment variable scoping
- Context preservation across calls
- Result caching where appropriate

## Security and Safety

### Sandbox Integration

All file operations must check sandbox mode:

```racket
(define (safe-file-operation operation args env)
  (if (sandbox-enabled?)
      (sandboxed-file-operation operation args)
      (direct-file-operation operation args)))
```

### Access Control

Tools respect agent access controls:

```racket
(define (check-tool-access agent-id tool-name operation env)
  (and (check-variable-access agent-id '__tool_access env)
       (allowed-tool-operation? tool-name operation)))
```

### Input Validation

All user inputs are validated:

```racket
(define (validate-tool-input input expected-type)
  (unless (expected-type input)
    (error 'tool-validation "Invalid input type")))
```

## Testing Strategy

### Unit Tests

Each tool includes comprehensive unit tests:

```racket
(module+ test
  (require rackunit)
  
  (test-case "Tool command parsing"
    (define env (make-environment))
    (define result (handle-tool-command "@tool:operation args" env))
    (check-string? result)))
```

### Integration Tests

Test tool integration with command system:

```racket
(test-case "Command system integration"
  (define cmd (session-command #f "@tool:operation"))
  (define result (interpret-command cmd #f env))
  (check-not-false result))
```

### Variable Assignment Integration

Tools work with the existing variable assignment system:

**Basic Usage:**
```racket
;; Direct tool execution (displays result)
{{@search:text $ "TODO"}}

;; Variable assignment (saves result to variable)
search_results = {{@search:text $ "TODO"}}
file_count = {{@file:list $ "/src" --details}}
has_ripgrep = {{@rg:available $}}
```

**Type-Safe Variable Assignment:**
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

**Tool Chaining Through Variables:**
```racket
;; Multi-step workflow using variables
search_results = {{@search:text $ "TODO"}}
first_file = {{@extract $ search_results "file" 0}}
file_content = {{@file:read $ first_file}}
edited_content = {{@edit:range $ first_file "1:10" "Updated TODO"}}
```

### Return Type System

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

## Agent Integration

### Tool Discovery System
The `tool-discovery.rkt` module provides a centralized registry for all tools:

```racket
;; Tool registry - maps tool names to metadata
(define TOOL-REGISTRY
  (hash "search" SEARCH-TOOL-METADATA
        "rg" RG-TOOL-METADATA
        "glob" GLOB-TOOL-METADATA
        "file" FILE-TOOL-METADATA
        "diag" DIAG-TOOL-METADATA
        "mermaid" MERMAID-TOOL-METADATA
        "web" WEB-TOOL-METADATA
        "think" THINK-TOOL-METADATA
        "plan" PLAN-TOOL-METADATA
        "edit" EDIT-TOOL-METADATA
        "tools" TOOLS-TOOL-METADATA))

;; Auto-discovery of available tools
(define (discover-available-tools)
  (filter (lambda (tool-name)
            (and (tool-module-available? tool-name)
                 (or (not (tool-requires-external? tool-name))
                     (check-external-dependencies tool-name))))
          (hash-keys TOOL-REGISTRY)))
```

**Usage Examples:**
```
{{@tools:list $}}
Available tools: search, file, diag, edit, tools
External tools (may be unavailable): rg, mermaid, web

{{@tools:describe $ "search"}}
Tool: search
Description: Codebase search functionality
Operations: text, pattern, function, class
Safe-mode compatible: yes

{{@tools:help $ "search" "text"}}
@search:text - Search for text in codebase
Syntax: {{@search:text $ "query" --type=racket --context=3}}
Arguments:
  query (string, required): Text to search for
  type (string, optional): File type filter (racket, markdown, etc.)
  context (integer, optional): Number of context lines to show
```

## Documentation Requirements

### Command Reference

Each tool must provide command reference documentation:

```markdown
## @search: Commands

### @search:text
Search for text in codebase
Usage: `{{@search:text $ "query" --type=filetype --context=lines}}`

### @search:pattern  
Search using regex patterns
Usage: `{{@search:pattern $ "regex" --files="glob"}}`
```

### API Documentation

Comprehensive API documentation using Scribble:

```racket
@defproc[(handle-search-command [command string?] [env environment?]) string?]{
  Handles search commands and returns formatted results.
}
```

## Migration Path

1. **Phase 1:** Implement core file and search tools
2. **Phase 2:** Add diagnostic and analysis tools  
3. **Phase 3:** Implement planning and thinking tools
4. **Phase 4:** Add web search and mermaid tools
5. **Phase 5:** Integration testing and documentation

Each phase maintains backward compatibility and can be deployed independently.