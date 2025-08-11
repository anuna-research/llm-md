#lang racket

(require "../src/tools/patch.rkt")

;; Test the regex pattern with the actual patch content
(define test-patch-content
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

;; Extract patches
(define patches (extract-patches test-patch-content))
(printf "Number of patches found: ~a\n" (length patches))

;; Parse the first patch
(when (> (length patches) 0)
  (let ([first-patch (first patches)])
    (printf "First patch content:\n~a\n" first-patch)
    (let ([parsed (parse-patch first-patch 1)])
      (printf "Parsed patch contents:\n~a\n" (hash-ref parsed 'contents))
      ;; Look for the specific line with (#41)
      (define lines (string-split (hash-ref parsed 'contents) "\n"))
      (for ([line lines]
            [i (in-naturals 1)])
        (when (string-contains? line "#41")
          (printf "Line ~a containing #41: '~a'\n" i line)
          (printf "Hex dump of line: ")
          (for ([char line])
            (printf "~a " (number->string (char->integer char) 16)))
          (printf "\n"))))))