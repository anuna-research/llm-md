#lang racket/base

(require racket/string
         racket/file
         "../src/tools/patch.rkt"
         "../src/tools/sandbox.rkt")

;; Disable sandbox for testing
(set-sandbox-enabled! #f)

(define test-conversation-content
  (string-join
   '("### user >>>"
     "Create a test file"
     ""
     "### assistant >>>"
     ""
     "#### -- Begin Patch --"
     "##### Create: ./test-file.txt"
     "```markdown"
     "This is a test file."
     "Hello world!"
     "```"
     "#### -- End Patch --")
   "\n"))

(define test-file-path "/tmp/test-markdown-patch.md")

;; Create test conversation file
(with-output-to-file test-file-path
  (lambda () (display test-conversation-content))
  #:exists 'replace)

(printf "Testing patch application with markdown format specification...~n")
(printf "Test file path: ~a~n" test-file-path)
(printf "Working directory: ~a~n" (current-directory))

;; Test applying patches from conversation
(let-values ([(applied failed) (apply-changes-from-conversation test-file-path)])
  (printf "Applied: ~a patches~n" applied)
  (printf "Failed: ~a patches~n" failed)
  
  ;; Check if file was created with different path forms
  (let ([paths-to-check '("./test-file.txt" "test-file.txt")])
    (for ([path paths-to-check])
      (if (file-exists? path)
          (printf "✓ File found at ~a: ~a~n" path (file->string path))
          (printf "✗ File not found at ~a~n" path)))))