#lang racket

#|
 @title{Tool Introspection System}
 @author{LLM-MD Development Team}
 @date{2025-01-31}

 This module provides tool introspection and discovery capabilities,
 including help systems, tool listing, and compatibility checking.
|#

(provide (contract-out [register-introspection-tool! (-> void?)]))

(require racket/contract
         racket/string
         racket/logging
         json
         "registry.rkt"
         "../parser/ast.rkt")

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tool Introspection Operations
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{list-operation}
;; @description{List all available tools, optionally with version information}
;; @param[versions?]{boolean?} Whether to include version information
;; @param[category]{string?} Filter by category (empty string for all)
;; @returns{(listof string?)} List of tool names or tool@version strings
;; @example{(list-operation #:versions #t #:category "file-system")}
(define (list-operation #:versions [versions? #f] #:category [category ""])
  (define tools
    (if (string=? category "")
        (get-all-registered-tools)
        (filter-tools-by-category category)))

  (if versions?
      (map format-tool-with-version tools)
      tools))

(define (describe-operation tool-name #:examples [examples? #f])
  "Describe a specific tool and its operations."
  (unless (tool-exists? tool-name)
    (error 'tools-describe "Unknown tool: ~a" tool-name))

  (get-tool-metadata tool-name examples?))

(define (usage-operation tool-name operation)
  "Get usage examples for a specific tool operation."
  (unless (tool-exists? tool-name)
    (error 'tools-usage "Unknown tool: ~a" tool-name))

  (define operations (list-tool-operations tool-name))
  (unless (member operation operations)
    (error 'tools-usage "Unknown operation ~a for tool ~a" operation tool-name))

  (format "@~a:~a $ arg1 arg2 --flag=value" tool-name operation))

(define (compatible-operation tool1-op tool2-op)
  "Check if two tool operations are compatible for piping."
  (define parts1 (string-split tool1-op ":"))
  (define parts2 (string-split tool2-op ":"))

  (unless (= (length parts1) 2)
    (error 'tools-compatible "Invalid tool operation format: ~a" tool1-op))
  (unless (= (length parts2) 2)
    (error 'tools-compatible "Invalid tool operation format: ~a" tool2-op))

  ;; For now, return basic compatibility info
  ;; In a full implementation, this would check actual type compatibility
  (hash 'compatible
        #t
        'output-type
        'unknown
        'input-types
        '(any)
        'note
        "Type checking not fully implemented"))

(define (by-category-operation category)
  "List tools by category."
  (filter-tools-by-category category))

(define (by-effect-operation effect)
  "List tools by required effect/permission."
  ;; For now, return all tools since we haven't implemented the permission system yet
  (get-all-registered-tools))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Help and Documentation
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (help-operation #:topic [topic ""])
  "Get help on tools system."
  (cond
    [(string=? topic "") (general-help)]
    [(string=? topic "syntax") (syntax-help)]
    [(string=? topic "pipes") (pipes-help)]
    [(string=? topic "variables") (variables-help)]
    [else (format "Unknown help topic: ~a" topic)]))

(define (general-help)
  "General help text."
  (string-append "LLM-MD Tools System\n"
                 "==================\n\n"
                 "Basic syntax: {{@tool:operation $ args --flags}}\n"
                 "With pipes:   {{@tool1:op $ args |> @tool2:op $ --flags}}\n"
                 "Variables:    {{var = @tool:op $ args}}\n"
                 "Reference:    {{@var}}\n\n"
                 "Available commands:\n"
                 "  @tools:list $           - List all tools\n"
                 "  @tools:describe $ tool  - Describe a tool\n"
                 "  @tools:help $ topic     - Get help on topic\n"))

(define (syntax-help)
  "Help on tool command syntax."
  (string-append "Tool Command Syntax\n"
                 "==================\n\n"
                 "Basic form: {{@tool:operation $ arguments --flags}}\n\n"
                 "Examples:\n"
                 "  {{@file:read $ \"config.json\"}}\n"
                 "  {{@search:text $ \"TODO\" --type=racket}}\n"
                 "  {{@shell:exec $ \"ls -la\"}}\n\n"
                 "Variable assignment:\n"
                 "  {{files = @file:list $ \"src/\"}}\n"
                 "  {{content = @file:read $ \"@{first_file}\"}}\n"))

(define (pipes-help)
  "Help on pipe operations."
  (string-append "Pipe Operations\n"
                 "==============\n\n"
                 "Regular pipe: |>   (fail-fast on errors)\n"
                 "Soft pipe:    ||>  (continue on errors)\n\n"
                 "Examples:\n"
                 "  {{@search:text $ \"TODO\" |> @extract:field $ \"file\" |> @file:read $}}\n"
                 "  {{@file:list $ \"src/\" |> @extract:item $ 0}}\n\n"
                 "Input positioning:\n"
                 "  Use _ placeholder: {{@search:text $ \"TODO\" |> @grep:filter $ _ \"high\"}}\n"
                 "  Default: input prepended as first argument\n"))

(define (variables-help)
  "Help on variable system."
  (string-append "Variable System\n"
                 "==============\n\n"
                 "Scopes: local (default), agent, session, global\n\n"
                 "Assignment:\n"
                 "  {{var = @tool:op $ args}}         (local scope)\n"
                 "  {{global result = @tool:op $}}    (global scope)\n\n"
                 "Reference:\n"
                 "  {{@var}}                          (display variable)\n"
                 "  {{@tool:op $ \"@{var}\"}}}          (substitute in argument)\n"))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tool Registration
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{register-introspection-tool!}
;; @description{Register the tools introspection tool with the registry}
;; @returns{void?} Registers the "tools" tool with introspection operations
;; @example{(register-introspection-tool!)}
;; @note{Provides list, describe, usage, help, and compatibility checking operations}
(define (register-introspection-tool!)
  (register-tool! "tools"
                  (hash 'list
                        list-operation
                        'describe
                        describe-operation
                        'usage
                        usage-operation
                        'compatible
                        compatible-operation
                        'by-category
                        by-category-operation
                        'by-effect
                        by-effect-operation
                        'help
                        help-operation)
                  #:version "1.0.0")

  (log-info "Registered introspection tool: tools"))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit
           "builtin.rkt") ; To get some tools to test with

  (test-case "Tool listing"
    (register-builtin-tools!)
    (register-introspection-tool!)

    (define tools (list-operation))
    (check-true (and (member "file" tools) #t))
    (check-true (and (member "tools" tools) #t)))

  (test-case "Tool description"
    (register-builtin-tools!)
    (register-introspection-tool!)

    (define meta (describe-operation "file"))
    (check-true (hash? meta))
    (check-equal? (hash-ref meta 'name) "file"))

  (test-case "Usage examples"
    (register-builtin-tools!)
    (register-introspection-tool!)

    (define usage (usage-operation "file" "read"))
    (check-true (string-contains? usage "@file:read")))

  (test-case "Help system"
    (register-introspection-tool!)

    (define help-text (help-operation))
    (check-true (string-contains? help-text "LLM-MD Tools System"))

    (define syntax-help-text (help-operation #:topic "syntax"))
    (check-true (string-contains? syntax-help-text "Tool Command Syntax"))))
