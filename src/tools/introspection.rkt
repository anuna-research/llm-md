#lang racket

(require racket/contract
         racket/string
         json
         "../logging.rkt"
         "../parser/ast.rkt"
         "../interpreter/environment.rkt")

(provide (contract-out
  [register-introspection-tool! (-> void?)]
  [get-introspection-tool-metadata (-> string? hash?)]
  [get-available-tools (-> (listof string?))]
  [format-introspection-tool-with-version (-> string? string?)]))

(require "registry.rkt"
         "permissions.rkt")

;; Tool metadata storage
(define TOOL-METADATA (make-hash))

;; Register metadata for a tool
(define (register-tool-metadata! tool-name metadata)
  "Register metadata for a tool"
  (hash-set! TOOL-METADATA tool-name metadata)
  (log-debug "Registered metadata for tool: ~a" tool-name))

;; Introspection operations
(define (list-operation args flags env)
  "List all available tools"
  (define include-versions? (hash-ref flags 'versions #f))
  (define filter-category (hash-ref flags 'category ""))
  
  (define tools (get-all-registered-tools))
  
  (define filtered-tools
    (if (string=? filter-category "")
        tools
        (filter-tools-by-category filter-category)))
  
  (if include-versions?
      (string-join (map format-tool-with-version filtered-tools) "\n")
      (string-join filtered-tools "\n")))

(define (describe-operation args flags env)
  "Describe a specific tool"
  (unless (>= (length args) 1)
    (error 'tools-describe "Missing tool name"))
  
  (define tool-name (first args))
  (define include-examples? (hash-ref flags 'examples #f))
  
  (define metadata (get-tool-metadata tool-name #f))
  (format-tool-description metadata include-examples?))

(define (usage-operation args flags env)
  "Get usage examples for a tool operation"
  (unless (>= (length args) 1)
    (error 'tools-usage "Missing tool:operation specification"))
  
  (define tool-op (first args))
  (define parts (string-split tool-op ":"))
  (unless (= (length parts) 2)
    (error 'tools-usage "Invalid format. Use tool:operation"))
  
  (define tool-name (first parts))
  (define operation-name (second parts))
  
  (get-usage-example tool-name operation-name))

(define (compatible-operation args flags env)
  "Check compatibility between two tools"
  (unless (>= (length args) 2)
    (error 'tools-compatible "Missing tool specifications"))
  
  (define tool1 (first args))
  (define tool2 (second args))
  
  (check-tool-compatibility tool1 tool2))

(define (by-category-operation args flags env)
  "List tools by category"
  (unless (>= (length args) 1)
    (error 'tools-by-category "Missing category name"))
  
  (define category (first args))
  (define tools (get-all-registered-tools))
  (define filtered (filter-tools-by-category-local tools category))
  
  (string-join filtered "\n"))

(define (by-effect-operation args flags env)
  "List tools by required permission/effect"
  (unless (>= (length args) 1)
    (error 'tools-by-effect "Missing effect name"))
  
  (define effect (first args))
  (define tools (get-all-registered-tools))
  (define filtered (filter-tools-by-effect tools effect))
  
  (string-join filtered "\n"))

(define (help-operation args flags env)
  "Show general help for the tools system"
  (string-append
    "LLM-MD Tools System\n"
    "===================\n\n"
    "Available commands:\n"
    "  @tools:list $ [--versions] [--category=<cat>] - List available tools\n"
    "  @tools:describe $ <tool-name> [--examples] - Describe a specific tool\n"
    "  @tools:usage $ <tool:operation> - Get usage examples\n"
    "  @tools:compatible $ <tool1> <tool2> - Check compatibility\n"
    "  @tools:by-category $ <category> - List tools by category\n"
    "  @tools:by-effect $ <effect> - List tools by permission/effect\n"
    "  @tools:help $ - Show this help message\n\n"
    "For more information about a specific tool, use: @tools:describe $ <tool-name>\n"))

;; Register the introspection tool
(define (register-introspection-tool!)
  "Register the tools introspection tool"
  (register-tool! "tools"
    (hash 'list list-operation
          'describe describe-operation
          'usage usage-operation
          'compatible compatible-operation
          'by-category by-category-operation
          'by-effect by-effect-operation
          'help help-operation))
  
  ;; Register metadata for the tools tool itself
  (register-tool-metadata! "tools"
    (hash 'name "tools"
          'description "Tool introspection and discovery"
          'category "meta"
          'version "1.0.0"
          'operations (hash
            'list (hash 'description "List available tools"
                       'args '()
                       'flags '("versions" "category")
                       'examples '("@tools:list $" "@tools:list $ --versions" "@tools:list $ --category=file-system"))
            'describe (hash 'description "Describe a specific tool"
                           'args '("tool-name")
                           'flags '("examples")
                           'examples '("@tools:describe $ \"file\"" "@tools:describe $ \"search\" --examples"))
            'usage (hash 'description "Get usage examples for tool operation"
                        'args '("tool:operation")
                        'flags '()
                        'examples '("@tools:usage $ \"file:read\"" "@tools:usage $ \"search:text\""))
            'compatible (hash 'description "Check compatibility between tools"
                             'args '("tool1" "tool2")
                             'flags '()
                             'examples '("@tools:compatible $ \"file:read\" \"extract:field\""))
            'by-category (hash 'description "List tools by category"
                              'args '("category")
                              'flags '()
                              'examples '("@tools:by-category $ \"file-system\"" "@tools:by-category $ \"development\""))
            'by-effect (hash 'description "List tools by required effect"
                            'args '("effect")
                            'flags '()
                            'examples '("@tools:by-effect $ \"read-fs\"" "@tools:by-effect $ \"net-out\"")))))
  
  ;; Register introspection tool effects
  (set-tool-effects! "tools" '())  ; No harmful effects - pure introspection
  (mark-tool-safe-mode-compatible! "tools" #t)  ; Safe in all modes
  
  (log-info "Registered tools introspection tool"))

;; Helper functions
(define (get-introspection-tool-metadata tool-name)
  "Get metadata for a tool"
  (hash-ref TOOL-METADATA tool-name
            (hash 'name tool-name
                  'description "No description available"
                  'category "unknown"
                  'version "unknown")))

(define (get-available-tools)
  "Get list of all registered tools"
  (get-all-registered-tools))

(define (format-introspection-tool-with-version tool-name)
  "Format tool name with version"
  (define metadata (get-introspection-tool-metadata tool-name))
  (define version (hash-ref metadata 'version "unknown"))
  (format "~a@~a" tool-name version))

(define (filter-tools-by-category-local tools category)
  "Filter tools by category"
  (filter (lambda (tool-name)
            (define metadata (get-tool-metadata tool-name #f))
            (string=? (hash-ref metadata 'category "unknown") category))
          tools))

(define (filter-tools-by-effect tools effect)
  "Filter tools by required effect/permission"
  (filter (lambda (tool-name)
            (define metadata (get-tool-metadata tool-name #f))
            (define effects (hash-ref metadata 'effects '()))
            (member effect effects))
          tools))

(define (format-tool-description metadata include-examples?)
  "Format tool description for display"
  (define name (hash-ref metadata 'name))
  (define description (hash-ref metadata 'description))
  (define category (hash-ref metadata 'category "unknown"))
  (define version (hash-ref metadata 'version "unknown"))
  (define operations-data (hash-ref metadata 'operations (hash)))
  
  (define lines (list
    (format "Tool: ~a@~a" name version)
    (format "Description: ~a" description)
    (format "Category: ~a" category)
    ""
    "Operations:"))
  
  (define operation-lines
    (cond
      [(hash? operations-data)
       ;; Hash format (introspection metadata)
       (for/list ([(op-name op-info) (in-hash operations-data)])
         (define op-desc (hash-ref op-info 'description "No description"))
         (define args (hash-ref op-info 'args '()))
         (define flags (hash-ref op-info 'flags '()))
         
         (define usage-line (format "  ~a:~a" name op-name))
         (define args-line (if (null? args) "" (format " $ ~a" (string-join args " "))))
         (define flags-line (if (null? flags) "" (format " [~a]" (string-join flags " "))))
         
         (string-append usage-line args-line flags-line " - " op-desc))]
      [(list? operations-data)
       ;; List format (registry metadata)
       (for/list ([op-name operations-data])
         (format "  ~a:~a - No description available" name op-name))]
      [else
       (list "  No operations available")]))
  
  (define all-lines (append lines operation-lines))
  
  (if include-examples?
      (let ([example-lines (get-tool-examples metadata)])
        (if (null? example-lines)
            (string-join all-lines "\n")
            (string-join (append all-lines '("" "Examples:") example-lines) "\n")))
      (string-join all-lines "\n")))

(define (get-tool-examples metadata)
  "Get examples for a tool"
  (define operations-data (hash-ref metadata 'operations (hash)))
  (define example-lines '())
  
  (when (hash? operations-data)
    (for ([(op-name op-info) (in-hash operations-data)])
      (define examples (hash-ref op-info 'examples '()))
      (for ([example examples])
        (set! example-lines (cons (format "  ~a" example) example-lines)))))
  
  (reverse example-lines))

(define (get-usage-example tool-name operation-name)
  "Get usage example for specific tool operation"
  (define metadata (get-tool-metadata tool-name #f))
  (define operations-data (hash-ref metadata 'operations (hash)))
  (define op-symbol (string->symbol operation-name))
  
  (if (and (hash? operations-data) (hash-has-key? operations-data op-symbol))
      (let ([op-info (hash-ref operations-data op-symbol)])
        (define examples (hash-ref op-info 'examples '()))
        (if (null? examples)
            (format "No examples available for ~a:~a" tool-name operation-name)
            (string-join examples "\n")))
      (format "Operation ~a not found in tool ~a" operation-name tool-name)))

(define (check-tool-compatibility tool1 tool2)
  "Check if two tools are compatible for piping"
  (define parts1 (string-split tool1 ":"))
  (define parts2 (string-split tool2 ":"))
  
  (if (and (= (length parts1) 2) (= (length parts2) 2))
      (let ([tool1-name (first parts1)]
            [op1-name (second parts1)]
            [tool2-name (first parts2)]
            [op2-name (second parts2)])
        
        (define meta1 (get-tool-metadata tool1-name #f))
        (define meta2 (get-tool-metadata tool2-name #f))
        
        ;; Simple compatibility check - in real implementation would check types
        (format "Compatibility check: ~a -> ~a\nStatus: Compatible (basic check)\nNote: Full type checking not yet implemented" 
                tool1 tool2))
      (format "Invalid tool specification format. Use tool:operation")))

;; Initialize metadata for built-in tools
(define (initialize-builtin-metadata!)
  "Initialize metadata for built-in tools"
  
  ;; Search tool metadata
  (register-tool-metadata! "search"
    (hash 'name "search"
          'description "Codebase search functionality"
          'category "development"
          'version "1.0.0"
          'effects '("read-fs")
          'operations (hash
            'text (hash 'description "Search for text in codebase"
                       'args '("query")
                       'flags '("type" "context")
                       'examples '("@search:text $ \"TODO\"" "@search:text $ \"function\" --type=racket --context=3"))
            'pattern (hash 'description "Search using regex patterns"
                          'args '("pattern")
                          'flags '("files")
                          'examples '("@search:pattern $ \"def.*main\"" "@search:pattern $ \"\\w+Error\" --files=\"*.rkt\""))
            'function (hash 'description "Search for function definitions"
                           'args '("function-name")
                           'flags '("exact")
                           'examples '("@search:function $ \"main\"" "@search:function $ \"parse-command\" --exact"))
            'symbols (hash 'description "Search for symbol definitions"
                          'args '("symbol-name")
                          'flags '("scope")
                          'examples '("@search:symbols $ \"variable\" --scope=local")))))
  
  ;; File tool metadata
  (register-tool-metadata! "file"
    (hash 'name "file"
          'description "File system operations"
          'category "file-system"
          'version "1.0.0"
          'effects '("read-fs" "write-fs")
          'operations (hash
            'list (hash 'description "List directory contents"
                       'args '("path")
                       'flags '("details" "filter")
                       'examples '("@file:list $ \"src/\"" "@file:list $ \"src/\" --details --filter=\"*.rkt\""))
            'read (hash 'description "Read file contents"
                       'args '("path")
                       'flags '("encoding" "lines")
                       'examples '("@file:read $ \"README.md\"" "@file:read $ \"main.rkt\" --lines=1-50"))
            'create (hash 'description "Create new file"
                         'args '("path" "content")
                         'flags '("backup")
                         'examples '("@file:create $ \"test.txt\" \"Hello world\"" "@file:create $ \"config.json\" \"{...}\" --backup"))
            'metadata (hash 'description "Get file metadata"
                           'args '("path")
                           'flags '()
                           'examples '("@file:metadata $ \"large-file.dat\"")))))
  
  ;; Diagnostics tool metadata
  (register-tool-metadata! "diag"
    (hash 'name "diag"
          'description "Code diagnostics and checking"
          'category "development"
          'version "1.0.0"
          'effects '("read-fs" "exec-shell")
          'operations (hash
            'syntax (hash 'description "Check syntax"
                         'args '("file-path")
                         'flags '()
                         'examples '("@diag:syntax $ \"main.rkt\""))
            'check (hash 'description "Run diagnostic checks"
                        'args '("file-path")
                        'flags '("tool")
                        'examples '("@diag:check $ \"main.rkt\"" "@diag:check $ \"main.rkt\" --tool=raco"))
            'lint (hash 'description "Run linting"
                       'args '("file-path")
                       'flags '("rules")
                       'examples '("@diag:lint $ \"main.rkt\" --rules=all"))
            'all (hash 'description "Run all diagnostics"
                      'args '("file-path")
                      'flags '()
                      'examples '("@diag:all $ \"main.rkt\"")))))
  
  (log-info "Initialized built-in tool metadata"))

;; Call initialization
(initialize-builtin-metadata!)
