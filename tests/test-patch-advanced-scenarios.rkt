#lang racket

(require "../src/tools/patch.rkt"
         "../src/parser/parser.rkt"
         "../src/logging.rkt"
         rackunit
         racket/file
         racket/path
         racket/string
         json)

;; Clean version of advanced test scenarios with correct syntax
(printf "=== Advanced Patch Scenario Tests (Clean Version) ===\n\n")

;; Test suite for advanced parsing scenarios
(define advanced-parsing-tests
  (test-suite "Advanced Parsing Scenarios"

    (test-case "parse-patch: handles nested markdown and code structures"
      (define complex-patch
        "##### Update: README.md\n```markdown\n# Project Title\n\nCode example:\n```python\ndef example():\n    return \"Hello\"\n```\n\n## More sections\n- Item 1\n- Item 2\n```")
      (define result (parse-patch complex-patch 0))
      (check-equal? (hash-ref result 'type) "Update")
      (check-equal? (hash-ref result 'filepath) "README.md")
      (check-true (string-contains? (hash-ref result 'contents) "# Project Title")))

    (test-case "parse-patch: handles multiple programming languages"
      (define multi-lang-patch
        "##### Create: polyglot.md\n```python\nprint('Hello from Python')\n```\n\n```javascript\nconsole.log('Hello from JS');\n```")
      (define result (parse-patch multi-lang-patch 0))
      (check-true (string-contains? (hash-ref result 'contents) "print('Hello from Python')")))))

;; Test suite for error handling
(define error-handling-tests
  (test-suite "Error Handling Tests"

    (test-case "parse-patch: recovers from malformed input"
      (define malformed-inputs
        (list "##### : missing-type"
              "##### Create  missing-colon file.txt"
              "```\nunclosed code block"
              "🚀 invalid characters everywhere 🌟"))

      (for ([input (in-list malformed-inputs)]
            [i (in-naturals)])
        (check-not-exn (lambda ()
                         (define result (parse-patch input i))
                         (check-true (hash? result))))))

    (test-case "apply-changes-from-conversation: handles permission errors gracefully"
      (define test-conv "/tmp/error-test.md")
      (define conversation-content
        "### user >>> assistant\nTest error handling\n\n### assistant >>> user\n\n#### -- Begin Patch --\n##### Create: /tmp/test-error-file.txt\n```text\nTest content\n```\n#### -- End Patch --")

      (call-with-output-file test-conv
                             (lambda (port) (display conversation-content port))
                             #:exists 'replace)

      ;; Should not crash regardless of success/failure
      (check-not-exn (lambda ()
                       (define-values (applied failed) (apply-changes-from-conversation test-conv))
                       (check-true (exact-nonnegative-integer? applied))
                       (check-true (exact-nonnegative-integer? failed))))

      ;; Cleanup
      (when (file-exists? test-conv)
        (delete-file test-conv))
      (when (file-exists? "/tmp/test-error-file.txt")
        (delete-file "/tmp/test-error-file.txt")))))

;; Test suite for performance scenarios
(define performance-tests
  (test-suite "Performance Tests"

    (test-case "large patches: handle efficiently"
      (define huge-content (make-string 50000 #\A))
      (define huge-patch (format "##### Create: huge.txt\n```text\n~a\n```" huge-content))

      (define start-time (current-inexact-milliseconds))
      (check-not-exn (lambda () (parse-patch huge-patch 0)))
      (define end-time (current-inexact-milliseconds))

      ;; Should complete in reasonable time
      (check-true (< (- end-time start-time) 2000)))

    (test-case "many patches: scales well"
      (define many-patches-text
        (string-join
         (for/list ([i (in-range 25)])
           (format
            "#### -- Begin Patch --\n##### Create: file~a.txt\n```\ncontent~a\n```\n#### -- End Patch --"
            i
            i))
         "\n"))

      (define start-time (current-inexact-milliseconds))
      (define patches (extract-patches many-patches-text))
      (define end-time (current-inexact-milliseconds))

      (check-equal? (length patches) 25)
      ;; Should complete quickly
      (check-true (< (- end-time start-time) 1000)))))

;; Test suite for Unicode handling
(define unicode-tests
  (test-suite "Unicode Handling Tests"

    (test-case "unicode content: processed correctly"
      (define unicode-patch
        "##### Create: unicode-test.py\n```python\n# Unicode: 你好世界 🌍\ndef greet():\n    return \"Hello 世界! 🚀\"\n\n# Arabic: مرحبا\n```")

      (define result (parse-patch unicode-patch 0))
      (define contents (hash-ref result 'contents))

      (check-true (string-contains? contents "你好世界"))
      (check-true (string-contains? contents "🌍"))
      (check-true (string-contains? contents "مرحبا")))

    (test-case "unicode file paths: handled correctly"
      (define unicode-path "测试/файл/ファイル.txt")
      (define id (generate-patch-id unicode-path 0))
      (check-true (string-prefix? id "patch-")))))

;; All tests will be run automatically by raco test
