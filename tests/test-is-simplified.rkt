#lang racket

;; Let's replicate the is-simplified-diff? logic
(define (test-is-simplified-diff? content)
  (let* ([lines (string-split content "\n")]
         [all-lines-formatted (for/and ([line (in-list lines)])
                                (or (string=? line "")
                                    (string=? line "```diff")
                                    (string=? line "```")
                                    (string-prefix? line " ")
                                    (string-prefix? line "+")
                                    (string-prefix? line "-")))])
    (displayln (format "Lines: ~s" lines))
    (for ([line (in-list lines)] [i (in-naturals)])
      (let ([valid? (or (string=? line "")
                        (string=? line "```diff")
                        (string=? line "```")
                        (string-prefix? line " ")
                        (string-prefix? line "+")
                        (string-prefix? line "-"))])
        (displayln (format "Line ~a: ~s -> ~a" i line valid?))))
    (displayln (format "Overall result: ~a" all-lines-formatted))
    all-lines-formatted))

(define test-diff " # Changelog
+## 0.1.0-alpha.64 - 2025-08-10
+
+### Fixed
+- Restore create subcommand
+- Patch parsing bug
+- Patch application failures
+
 ## 0.1.0-alpha.63 - 2025-08-09")

(displayln "Testing is-simplified-diff? logic:")
(test-is-simplified-diff? test-diff)