#lang racket

;; Test the exact regex from the codebase
(define CODE_BLOCK_REGEX #px"```+[^\n]*\n([\\s\\S]*?)\n```+")

(define test-patch "##### Update: ./CHANGELOG.md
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
```")

(displayln "Testing regex extraction...")
(let ([match (regexp-match CODE_BLOCK_REGEX test-patch)])
  (if match
      (let ([extracted-content (second match)])
        (displayln (format "Extracted content (length: ~a):" (string-length extracted-content)))
        (displayln (format "Content: ~s" extracted-content))
        (displayln "\nFirst few lines:")
        (for ([line (in-list (take (string-split extracted-content "\n") 5))] [i (in-naturals)])
          (displayln (format "Line ~a: ~s" i line))))
      (displayln "No match found!")))