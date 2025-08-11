#lang racket

(require "../src/parser/parser.rkt"
         "../src/parser/ast.rkt"
         "../src/tools/patch.rkt")

;; Parse the exact patch message that's causing issues
(define patch-message 
  "### assistant >>>

#### -- Begin Patch --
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

(printf "=== PARSING PATCH MESSAGE ===\n")

;; Parse the message
(define-values (ast remaining errors) (call-with-input-string patch-message parse-llm-md))
(printf "Successfully parsed AST\n")

;; Check what the AST looks like
(printf "AST type: ~a\n" (if (llm-md-file? ast) "llm-md-file" "other"))

;; Extract the message content and see how it reconstructs
(when (llm-md-file? ast)
  (define messages (llm-md-file-messages ast))
  (printf "Number of messages: ~a\n" (length messages))
  
  (when (> (length messages) 0)
    (define first-msg (car messages))
    (printf "First message type: ~a\n" 
            (cond
              [(agent-message? first-msg) "agent-message"]
              [else "other"]))
    
    ;; Use the same reconstruction function from patch.rkt
    (define reconstructed (extract-text-from-message first-msg))
    
    (printf "\n=== RECONSTRUCTED CONTENT ===\n")
    (printf "Length: ~a chars\n" (string-length reconstructed))
    
    ;; Look specifically at the "### Fixed" part
    (define lines (string-split reconstructed "\n"))
    (for ([line lines]
          [i (in-naturals 1)])
      (when (string-contains? line "Fixed")
        (printf "Line ~a with 'Fixed': '~a'\n" i line)
        (printf "  Hex: ")
        (for ([char line])
          (printf "~x " (char->integer char)))
        (printf "\n")))
    
    ;; Look specifically at the "(#41)" part
    (for ([line lines]
          [i (in-naturals 1)])
      (when (string-contains? line "#41")
        (printf "Line ~a with '#41': '~a'\n" i line)
        (printf "  Hex: ")
        (for ([char line])
          (printf "~x " (char->integer char)))
        (printf "\n")))))