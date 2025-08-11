#lang racket

(require "../src/parser/lexer.rkt"
         "../src/parser/parser.rkt"
         "../src/parser/ast.rkt")

;; Test the exact problematic content
(define test-content "+### Fixed")

(printf "=== Testing: '~a' ===\n" test-content)

;; Test lexer
(printf "\n=== LEXER OUTPUT ===\n")
(define lexer (llm-md-lexer))
(define tokens 
  (let loop ([acc '()])
    (define token (call-with-input-string test-content lexer))
    (if (eof-object? token)
        (reverse acc)
        (cons token acc))))
(for ([token tokens]
      [i (in-naturals 1)])
  (printf "Token ~a: ~a\n" i token))

;; Test full parsing
(printf "\n=== PARSER OUTPUT ===\n")
(define-values (ast start-pos end-pos) (call-with-input-string test-content parse-llm-md))
(printf "AST: ~a\n" ast)

;; Test the actual patch message from the conversation
(define patch-message 
  "#### -- Begin Patch --
##### Update: ./CHANGELOG.md
```diff
 # Changelog
+## 0.1.0-alpha.64 - 2025-08-10
+
+### Fixed
+- Restore create subcommand
+- Patch parsing bug
+- Patch application failures
+
 ## 0.1.0-alpha.63 - 2025-08-09
 
 ### Added
 - Complete LLM-MD tools system: registry, permissions, versioning (semver), soft pipe operator, data flow, installation, custom tools, and multiple built-ins (planner, explanations, agent-knowledge, advanced reasoning, non-monotonic reasoning, repo map)
 - Interactive Shell Session Management (#63)
 - Safe mode for sandboxed operations (--safe-mode) (#41)
 - Support for GPT-5 family (gpt-5, gpt-5-mini, gpt-5-nano)
```
#### -- End Patch --")

(printf "\n=== PARSING FULL PATCH MESSAGE ===\n")
(define lexer2 (llm-md-lexer))
(define tokens2 
  (let loop ([acc '()])
    (define token (call-with-input-string patch-message lexer2))
    (if (eof-object? token)
        (reverse acc)
        (cons token acc))))

(printf "Found ~a tokens\n" (length tokens2))

;; Focus on tokens around "### Fixed" 
(printf "\nTokens containing 'Fixed':\n")
(for ([token tokens2]
      [i (in-naturals 1)])
  (let ([token-text (format "~a" token)])
    (when (string-contains? token-text "Fixed")
      (printf "Token ~a: ~a\n" i token))))

;; Focus on tokens around "(#41)"
(printf "\nTokens containing '#41':\n")
(for ([token tokens2]
      [i (in-naturals 1)])
  (let ([token-text (format "~a" token)])
    (when (string-contains? token-text "#41")
      (printf "Token ~a: ~a\n" i token))))

;; Test the reconstruction
(printf "\n=== RECONSTRUCTION TEST ===\n")
(define reconstructed (un-lex tokens2))
(printf "Reconstructed patch message (first 300 chars):\n~a\n" (substring reconstructed 0 (min 300 (string-length reconstructed))))