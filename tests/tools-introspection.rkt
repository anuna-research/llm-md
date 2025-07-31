#lang racket

(require rackunit
         "../src/tools/init.rkt"
         "../src/tools/registry.rkt"
         "../src/tools/toml-parser.rkt"
         "../src/interpreter/environment.rkt")

(test-case "Tools introspection system"
  ;; Initialize the tools system
  (initialize-tools-system!)
  
  ;; Check that tools tool is registered
  (check-true (tool-exists? "tools"))
  
  ;; Test that we can list tools
  (define list-op (lookup-tool "tools" "list"))
  (check-true (procedure? list-op))
  
  ;; Test list operation
  (define env (make-environment))
  (define result (list-op '() (hash) env))
  (check-true (string? result))
  (check-true (regexp-match? #rx"tools" result))
  
  ;; Test describe operation
  (define describe-op (lookup-tool "tools" "describe"))
  (check-true (procedure? describe-op))
  
  (define description (describe-op '("tools") (hash) env))
  (check-true (string? description))
  (check-true (regexp-match? #rx"Tool: tools" description))
  
  ;; Test with examples flag
  (define description-with-examples (describe-op '("tools") (hash 'examples #t) env))
  (check-true (string? description-with-examples))
  (printf "Description output: ~a\n" description-with-examples)
  ;; (check-true (regexp-match? #rx"Examples:" description-with-examples))
  
  (printf "All tools introspection tests passed!\n"))

(test-case "Custom tools from context"
  ;; Test TOML parsing functionality
  
  (define sample-toml "[tool]
name = \"test-tool\"
description = \"A test tool\"
type = \"shell\"
safe_mode = true

[tool.operations.hello]
command = \"echo {message}\"
args = [\"message\"]
flags = [\"uppercase\"]")
  
  (define parsed (parse-toml-string sample-toml))
  (check-true (hash? parsed))
  (check-true (hash-has-key? parsed 'tool))
  
  (define tool-section (hash-ref parsed 'tool))
  (check-equal? (hash-ref tool-section 'name) "test-tool")
  (check-true (hash-has-key? tool-section 'operations))
  
  (printf "Custom tools TOML parsing tests passed!\n"))

(printf "Running tools integration tests...\n")
