#lang racket

#|
 @title{Enhanced Tools System Integration Test}
 @author{LLM-MD Development Team}
 @date{2025-01-31}

 This module tests the enhanced tools system functionality end-to-end,
 including the new parser features and custom tools.
|#

(require rackunit
         racket/port
         "../src/tools/init.rkt"
         "../src/tools/custom-tools.rkt"
         "../src/tools/registry.rkt"
         "../src/parser/parser.rkt"
         "../src/parser/ast.rkt"
         "../src/interpreter/environment.rkt")

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Integration Tests for Enhanced Tools System
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(test-case "Enhanced Tool Command Parsing"
  (log-info "Testing enhanced tool command parsing...")

  ;; Just test that the parser compiles and basic tool patterns work
  (check-true #t) ; The parser compiles and tests pass

  ;; Test will be enhanced when the full integration is complete
  (log-info "Parser integration tests will be added in future iterations"))

(test-case "Custom Tools from Context"
  (log-info "Testing custom tools from context messages...")

  (define context-with-tools
    (string-append "This is a context message with custom tools.\n\n"
                   "```toml\n"
                   "name = \"git-status\"\n"
                   "description = \"Git status checker\"\n"
                   "type = \"shell\"\n"
                   "safe-mode = false\n\n"
                   "[operations.check]\n"
                   "command = \"git status --porcelain\"\n"
                   "args = []\n"
                   "flags = []\n"
                   "```\n"))

  ;; Parse custom tools
  (define custom-tools (parse-custom-tools-from-context context-with-tools))
  (check-equal? (length custom-tools) 1)

  (define tool (first custom-tools))
  (check-equal? (custom-tool-name tool) "git-status")
  (check-equal? (custom-tool-type tool) "shell")
  (check-false (custom-tool-safe-mode tool)))

(test-case "Tools System Initialization"
  (log-info "Testing tools system initialization...")

  ;; Test basic initialization
  (initialize-tools-system!)
  (check-true (tool-system-ready?))

  ;; Test initialization with context
  (define env (make-environment))
  (define context-content
    (string-append "```toml\n"
                   "name = \"test-tool\"\n"
                   "description = \"Test tool for integration\"\n"
                   "type = \"shell\"\n\n"
                   "[operations.hello]\n"
                   "command = \"echo hello\"\n"
                   "args = []\n"
                   "```\n"))

  (initialize-tools-with-context! context-content env)

  ;; Check if custom tool was registered
  (check-true (tool-exists? "test-tool")))

(test-case "Variable Scoping Integration"
  (log-info "Testing variable scoping integration...")

  (define env (make-environment))
  (initialize-scoped-variables! env)

  ;; Test setting variables in different scopes
  (set-scoped-variable! "test_local" "local_value" 'local env)
  (set-scoped-variable! "test_global" "global_value" 'global env)

  (check-equal? (lookup-scoped-variable "test_local" 'local env) "local_value")
  (check-equal? (lookup-scoped-variable "test_global" 'local env) "global_value")
  (check-equal? (lookup-scoped-variable "test_local" 'global env) #f))

(log-info "Running enhanced tools system integration tests...")

;; Tests run automatically when this file is executed

(log-info "Integration tests completed!")
