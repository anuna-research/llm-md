#lang racket

(require "../src/tools/fix-diff.rkt")

(define test-diff " # Changelog
+## 0.1.0-alpha.64 - 2025-08-10
+
+### Fixed
+- Restore create subcommand
+- Patch parsing bug
+- Patch application failures
+
 ## 0.1.0-alpha.63 - 2025-08-09")

(displayln "Testing fixdiff with the problematic content:")
(displayln (format "Content: ~s" test-diff))

(with-handlers ([exn:fail? (lambda (e) 
                             (displayln (format "Error: ~a" (exn-message e))))])
  (let ([result (fixdiff test-diff)])
    (displayln (format "Success: ~s" result))))