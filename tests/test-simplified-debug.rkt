#lang racket

(require "../src/tools/patch.rkt")

;; The actual content that was logged in the debug output
(define actual-content "# Changelog
+## 0.1.0-alpha.64 - 2025-08-10
+
+###Fixed
+- Restore create subcommand
+- Patch parsing bug
+- Patch application failures
+
 ## 0.1.0-alpha.63 - 2025-08-09

 ### Added
 - Complete LLM-MD tools system: registry, permissions, versioning (semver), soft pipe operator, data flow, installation, custom tools, and multiple built-ins (planner, explanations, agent-knowledge, advanced reasoning, non-monotonic reasoning, repo map)
 - Interactive Shell Session Management (#63)
 - Safe mode for sandboxed operations (--safe-mode) (#41)
 - Support for GPT-5 family (gpt-5, gpt-5-mini, gpt-5-nano)")

;; Replicate the NEW is-simplified-diff? logic
(define (test-is-simplified-diff? content)
  (let* ([lines (string-split content "\n")]
         ;; Count lines that have proper diff prefixes
         [diff-prefixed-lines (count (lambda (line)
                                       (or (string-prefix? line "+")
                                           (string-prefix? line "-")))
                                     lines)]
         ;; Count lines that look like context (start with space) or are empty/delimiters
         [context-like-lines (count (lambda (line)
                                      (or (string=? line "")
                                          (string=? line "```diff")
                                          (string=? line "```")
                                          (string-prefix? line " ")))
                                    lines)]
         ;; Count lines that might be context but missing space prefix (heuristic)
         [possible-context-lines (count (lambda (line)
                                          (and (not (string=? line ""))
                                               (not (string=? line "```diff"))
                                               (not (string=? line "```"))
                                               (not (string-prefix? line " "))
                                               (not (string-prefix? line "+"))
                                               (not (string-prefix? line "-"))
                                               ;; Heuristic: looks like markdown content
                                               (or (string-prefix? line "#")
                                                   (string-prefix? line "*")
                                                   (string-prefix? line "- ")
                                                   (< (string-length line) 100))))  ; Short lines likely context
                                        lines)]
         [total-lines (length lines)]
         [properly-formatted-lines (+ diff-prefixed-lines context-like-lines)]
         [total-acceptable-lines (+ properly-formatted-lines possible-context-lines)])
    
    (displayln (format "Debug: diff-prefixed: ~a, context-like: ~a, possible-context: ~a" 
                       diff-prefixed-lines context-like-lines possible-context-lines))
    (displayln (format "Debug: total: ~a, acceptable: ~a, ratio: ~a"
                       total-lines total-acceptable-lines (/ total-acceptable-lines total-lines)))
    
    ;; Consider it a simplified diff if:
    ;; 1. It has some diff-prefixed lines (+ or -)
    ;; 2. Most lines are properly formatted or could reasonably be context lines
    (and (> diff-prefixed-lines 0)
         (> total-acceptable-lines 0)
         (>= (/ total-acceptable-lines total-lines) 0.8))))

(displayln "Testing actual content from debug output...")
(displayln (format "is-simplified-diff? result: ~a" (test-is-simplified-diff? actual-content)))

;; Test each line individually
(displayln "\nTesting each line:")
(for ([line (in-list (string-split actual-content "\n"))] [i (in-naturals)])
  (let ([valid? (or (string=? line "")
                    (string=? line "```diff")
                    (string=? line "```")
                    (string-prefix? line " ")
                    (string-prefix? line "+")
                    (string-prefix? line "-"))])
    (displayln (format "Line ~a: ~s -> ~a" i line valid?))))