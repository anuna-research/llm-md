#lang racket

(require "../src/tools/patch.rkt"
         "../src/parser/parser.rkt"
         "../src/logging.rkt"
         rackunit
         racket/file
         racket/path
         json)

;; Improved unit tests for patch functionality focusing on uncovered areas
(printf "=== Improved Patch Coverage Tests ===\n\n")

;; Test exported functions with edge cases
(test-case "extract-patches: handles malformed patch blocks"
  (define malformed-text
    "#### -- Begin Patch --
No proper header here
Some random content
#### -- End Patch --

#### -- Begin Patch --
##### Update: test.txt
```
content without proper closing
")
  (define patches (extract-patches malformed-text))
  (check-true (>= (length patches) 1)) ; At least 1 patch should be found
  ;; Should extract at least one patch
  (check-true (string? (first patches)))
  (when (> (length patches) 1)
    (check-true (string? (second patches)))))

(test-case "parse-patch: handles empty and whitespace content"
  (define empty-patch "##### Create: empty.txt\n```\n```")
  (define whitespace-patch "##### Update: spaces.txt\n```\n   \n  \t  \n```")

  (define empty-result (parse-patch empty-patch 0))
  (define space-result (parse-patch whitespace-patch 0))

  (check-equal? (hash-ref empty-result 'type) "Create")
  (check-equal? (hash-ref space-result 'type) "Update")
  ;; Content should be processed/cleaned
  (check-true (string? (hash-ref empty-result 'contents)))
  (check-true (string? (hash-ref space-result 'contents))))

(test-case "parse-patch: handles complex filepath scenarios"
  (define test-cases
    (list "##### Create: simple.txt"
          "##### Update: path/to/nested/file.py"
          "##### Delete: file-with-dashes.js"
          "##### Create: file_with_underscores.cpp"
          "##### Update: file.with.many.dots.txt"))

  (for ([patch-text test-cases]
        [i (in-naturals)])
    (define result (parse-patch patch-text i))
    (check-true (hash? result))
    (check-true (string? (hash-ref result 'filepath)))))

(test-case "generate-patch-id: creates unique IDs consistently"
  (define ids (make-hash))

  ;; Generate many IDs and check for uniqueness
  (for ([i (in-range 100)])
    (define id (generate-patch-id "test.md" i))
    (check-false (hash-has-key? ids id) "IDs should be unique")
    (check-true (string-prefix? id "patch-"))
    (hash-set! ids id #t))

  (check-equal? (hash-count ids) 100))

(test-case "backup-file-before-modification: handles various scenarios"
  ;; Test with existing file
  (define test-file "/tmp/backup-test.txt")
  (call-with-output-file test-file (lambda (port) (display "test content" port)) #:exists 'replace)

  (define backup-path (backup-file-before-modification test-file))
  (check-true (string? backup-path))
  (check-true (string-contains? backup-path "backup"))

  ;; Test with non-existent file
  (define non-existent "/tmp/does-not-exist.txt")
  (when (file-exists? non-existent)
    (delete-file non-existent))
  (define backup-path2 (backup-file-before-modification non-existent))
  (check-true (string? backup-path2))

  ;; Cleanup
  (when (file-exists? test-file)
    (delete-file test-file))
  (when (file-exists? backup-path)
    (delete-file backup-path)))

(test-case "extract-text-from-message: handles various input types"
  ;; Test with string
  (define string-result (extract-text-from-message "plain string"))
  (check-true (string? string-result)) ; Should return a string

  ;; Test with number
  (define number-result (extract-text-from-message 42))
  (check-true (string? number-result)) ; Should return a string

  ;; Test with hash
  (define hash-result (extract-text-from-message (hash 'content "hash content")))
  (check-true (string? hash-result)) ; Should return a string

  ;; Test with list
  (define list-result (extract-text-from-message '("a" "b" "c")))
  (check-true (string? list-result)))

(test-case "patch cache management: basic operations work"
  ;; Clear cache to start fresh
  (clear-patches-cache!)

  ;; Check empty state
  (define empty-patches (get-applied-patches-for-conversation "test.md"))
  (check-true (hash-empty? empty-patches))

  ;; Test cache setting and retrieval
  (define test-cache (hash "conv1.md" (hash 'patches (make-hash))))
  (set-patches-cache! test-cache)

  (define retrieved (get-applied-patches-for-conversation "conv1.md"))
  (check-true (hash? retrieved)))

(test-case "ensure-cache-dir: creates directories without errors"
  ;; Should not crash even if called multiple times
  (check-not-exn (lambda () (ensure-cache-dir)))
  (check-not-exn (lambda () (ensure-cache-dir)))
  (check-not-exn (lambda () (ensure-cache-dir))))

(test-case "cleanup-old-backups: handles various scenarios"
  ;; Test with different parameters
  (check-not-exn (lambda () (cleanup-old-backups)))
  (check-not-exn (lambda () (cleanup-old-backups 0)))
  (check-not-exn (lambda () (cleanup-old-backups 365))))

(test-case "fuzzy-patch parameter: affects behavior appropriately"
  ;; Test parameter changes
  (check-false (fuzzy-patch?))
  (fuzzy-patch? #t)
  (check-true (fuzzy-patch?))
  (fuzzy-patch? #f)
  (check-false (fuzzy-patch?)))

(test-case "patch-mode parameter: affects behavior appropriately"
  ;; Test parameter changes
  (check-false (patch-mode?))
  (patch-mode? #t)
  (check-true (patch-mode?))
  (patch-mode? #f)
  (check-false (patch-mode?)))

(test-case "apply-changes-from-conversation: handles conversation files"
  (define test-conv "/tmp/simple-conv-test.md")
  (define conversation-content
    "### user >>> assistant
Create a simple file.

### assistant >>> user

#### -- Begin Patch --
##### Create: /tmp/simple-test-output.txt
```text
Hello, World!
This is a test file.
```
#### -- End Patch --")

  (call-with-output-file test-conv
                         (lambda (port) (display conversation-content port))
                         #:exists 'replace)

  ;; Should not crash, regardless of whether patches apply successfully
  (check-not-exn (lambda ()
                   (define-values (applied failed) (apply-changes-from-conversation test-conv))
                   (check-true (exact-nonnegative-integer? applied))
                   (check-true (exact-nonnegative-integer? failed))))

  ;; Cleanup
  (when (file-exists? test-conv)
    (delete-file test-conv))
  (when (file-exists? "/tmp/simple-test-output.txt")
    (delete-file "/tmp/simple-test-output.txt")))

(test-case "revert-changes-from-conversation: basic functionality test"
  ;; Create a simple conversation and apply it first
  (define test-conv "/tmp/revert-test.md")
  (define conversation-content
    "### user >>> assistant
Create file for revert test.

### assistant >>> user

#### -- Begin Patch --
##### Create: /tmp/revert-test-file.txt
```text
Content to be reverted
```
#### -- End Patch --")

  (call-with-output-file test-conv
                         (lambda (port) (display conversation-content port))
                         #:exists 'replace)

  ;; Should not crash, regardless of success
  (check-not-exn (lambda ()
                   ;; Apply changes first
                   (apply-changes-from-conversation test-conv)

                   ;; Then test revert
                   (define-values (reverted failed) (revert-changes-from-conversation test-conv))
                   (check-true (exact-nonnegative-integer? reverted))
                   (check-true (exact-nonnegative-integer? failed))))

  ;; Cleanup
  (when (file-exists? test-conv)
    (delete-file test-conv))
  (when (file-exists? "/tmp/revert-test-file.txt")
    (delete-file "/tmp/revert-test-file.txt")))

(test-case "unicode and special characters: handled correctly"
  (define unicode-patch
    "##### Create: unicode-test.py
```python
# Testing Unicode: 你好世界 🌍
def greet():
    return \"Hello 世界! 🚀\"

# Arabic: مرحبا
# Russian: Привет
```")

  (define result (parse-patch unicode-patch 0))
  (define contents (hash-ref result 'contents))

  (check-equal? (hash-ref result 'type) "Create")
  (check-true (string-contains? contents "你好世界"))
  (check-true (string-contains? contents "🌍"))
  (check-true (string-contains? contents "مرحبا"))
  (check-true (string-contains? contents "Привет")))

(test-case "large content handling: processes efficiently"
  (define large-content (make-string 10000 #\A))
  (define large-patch (format "##### Create: large.txt\n```text\n~a\n```" large-content))

  (define start-time (current-inexact-milliseconds))
  (define result (parse-patch large-patch 0))
  (define end-time (current-inexact-milliseconds))

  (check-equal? (hash-ref result 'type) "Create")
  (check-equal? (string-length (hash-ref result 'contents)) 10000)
  ;; Should complete in reasonable time
  (check-true (< (- end-time start-time) 1000)))

;; Performance test with many patches
(test-case "multiple patches: scales well"
  (define many-patches-text
    (string-join
     (for/list ([i (in-range 50)])
       (format
        "#### -- Begin Patch --
##### Create: file~a.txt
```text
Content for file ~a
```
#### -- End Patch --"
        i
        i))
     "\n"))

  (define start-time (current-inexact-milliseconds))
  (define patches (extract-patches many-patches-text))
  (define end-time (current-inexact-milliseconds))

  (check-equal? (length patches) 50)
  ;; Should complete quickly
  (check-true (< (- end-time start-time) 1000)))

(printf "\n✅ All improved patch coverage tests completed!\n")
(printf "🎯 Enhanced test coverage for patch system functionality.\n")
