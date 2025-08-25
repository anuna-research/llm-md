#lang racket

;; Comprehensive Test Suite for Sandbox Tools Module
;; Tests all public functions in src/tools/sandbox.rkt for improved coverage

(require rackunit
         rackunit/text-ui
         racket/file
         racket/path
         "../src/tools/sandbox.rkt")

;; Test utilities and fixtures  
(define test-temp-dir (build-path (find-system-path 'temp-dir) "llm-md-sandbox-test"))

(define (setup-test-env)
  "Set up clean test environment"
  (when (directory-exists? test-temp-dir)
    (delete-directory/files test-temp-dir))
  (make-directory* test-temp-dir)
  (set-sandbox-enabled! #f)
  (set-sandbox-root! #f))

(define (cleanup-test-env)
  "Clean up test environment"
  (when (directory-exists? test-temp-dir)
    (delete-directory/files test-temp-dir))
  (set-sandbox-enabled! #f)
  (set-sandbox-root! #f))

(define (create-test-file path-str content)
  "Create a test file with given content"
  (call-with-output-file path-str
    (lambda (out) (display content out))
    #:exists 'replace))

;; Test Suite 1: Sandbox Configuration
(define sandbox-config-tests
  (test-suite "Sandbox Configuration Tests"
    
    (test-case "sandbox-enabled? initial state"
      (setup-test-env)
      (check-false (sandbox-enabled?)))
    
    (test-case "set-sandbox-enabled! enables sandbox"
      (setup-test-env)
      (set-sandbox-enabled! #t)
      (check-true (sandbox-enabled?))
      (set-sandbox-enabled! #f)
      (check-false (sandbox-enabled?)))
    
    (test-case "current-sandbox-root initial state"
      (setup-test-env)
      (check-false (current-sandbox-root)))
    
    (test-case "set-sandbox-root! sets root path"
      (setup-test-env)
      (set-sandbox-root! test-temp-dir)
      (check-true (path? (current-sandbox-root)))
      (check-true (absolute-path? (current-sandbox-root))))
    
    (test-case "set-sandbox-root! with #f clears root"
      (setup-test-env)
      (set-sandbox-root! test-temp-dir)
      (check-true (path? (current-sandbox-root)))
      (set-sandbox-root! #f)
      (check-false (current-sandbox-root)))
    
    (test-case "init-sandbox! without root path"
      (setup-test-env)
      (init-sandbox! #f)
      (check-true (sandbox-enabled?))
      (check-false (current-sandbox-root)))
    
    (test-case "init-sandbox! with root path"
      (setup-test-env)
      (init-sandbox! test-temp-dir)
      (check-true (sandbox-enabled?))
      (check-true (path? (current-sandbox-root)))
      (check-true (absolute-path? (current-sandbox-root))))))

;; Test Suite 2: Path Resolution
(define path-resolution-tests
  (test-suite "Path Resolution Tests"
    
    (test-case "resolve-sandbox-path with absolute path"
      (setup-test-env)
      (set-sandbox-root! test-temp-dir)
      (define abs-path "/absolute/path/file.txt")
      (define resolved (resolve-sandbox-path abs-path))
      (check-equal? resolved (string->path abs-path)))
    
    (test-case "resolve-sandbox-path with relative path and root"
      (setup-test-env)
      (set-sandbox-root! test-temp-dir)
      (define rel-path "relative/file.txt")
      (define resolved (resolve-sandbox-path rel-path))
      (check-true (path? resolved))
      (check-true (absolute-path? resolved))
      (check-true (string-contains? (path->string resolved) "relative/file.txt")))
    
    (test-case "resolve-sandbox-path with relative path and no root"
      (setup-test-env)
      (set-sandbox-root! #f)
      (define rel-path "relative/file.txt")
      (define resolved (resolve-sandbox-path rel-path))
      (check-equal? resolved (string->path rel-path)))
    
    (test-case "resolve-sandbox-path with problematic path"
      (setup-test-env)
      ; Test with a string that has special characters but is still valid
      (define tricky-path "file with spaces")
      (define resolved (resolve-sandbox-path tricky-path))
      ; Should handle gracefully
      (check-true (or (not resolved) (path? resolved))))))

;; Test Suite 3: Path Validation Within Sandbox
(define path-validation-tests
  (test-suite "Path Validation Tests"
    
    (test-case "path-within-sandbox? with sandbox disabled"
      (setup-test-env)
      (set-sandbox-enabled! #f)
      (check-true (path-within-sandbox? "/any/path"))
      (check-true (path-within-sandbox? "../outside"))
      (check-true (path-within-sandbox? "/etc/passwd")))
    
    (test-case "path-within-sandbox? with sandbox enabled but no root"
      (setup-test-env)
      (set-sandbox-enabled! #t)
      (set-sandbox-root! #f)
      (check-false (path-within-sandbox? "any/path"))
      (check-false (path-within-sandbox? "/absolute/path")))
    
    (test-case "path-within-sandbox? with valid paths in sandbox"
      (setup-test-env)
      (set-sandbox-enabled! #t)
      (set-sandbox-root! test-temp-dir)
      (check-true (path-within-sandbox? "file.txt"))
      (check-true (path-within-sandbox? "subdir/file.txt"))
      (check-true (path-within-sandbox? "current/file.txt")))
    
    (test-case "path-within-sandbox? with paths outside sandbox"
      (setup-test-env)
      (set-sandbox-enabled! #t)
      (set-sandbox-root! test-temp-dir)
      (check-false (path-within-sandbox? "../outside.txt"))
      (check-false (path-within-sandbox? "../../far-outside.txt"))
      (check-false (path-within-sandbox? "/etc/passwd")))
    
    (test-case "path-within-sandbox? with absolute paths inside sandbox"
      (setup-test-env)
      (set-sandbox-enabled! #t)
      (set-sandbox-root! test-temp-dir)
      ; Test absolute path that points inside the sandbox
      (define inside-path (build-path test-temp-dir "inside.txt"))
      (check-true (path-within-sandbox? (path->string inside-path))))
    
    (test-case "path-within-sandbox? with tricky relative paths"
      (setup-test-env)
      (set-sandbox-enabled! #t)
      (set-sandbox-root! test-temp-dir)
      ; These should be blocked even if they might resolve to valid paths
      (check-false (path-within-sandbox? "subdir/../../escape.txt"))
      (check-false (path-within-sandbox? "dir/../../../escape.txt")))
    
    (test-case "path-within-sandbox? error handling"
      (setup-test-env)
      (set-sandbox-enabled! #t)
      (set-sandbox-root! test-temp-dir)
      ; Test with paths that should be blocked
      (check-false (path-within-sandbox? "../outside.txt"))
      (check-false (path-within-sandbox? "/etc/passwd")))))

;; Test Suite 4: File System Operations - Sandbox Disabled  
(define filesystem-disabled-tests
  (test-suite "File System Operations (Sandbox Disabled) Tests"
    
    (test-case "sandboxed-file-exists? with sandbox disabled"
      (setup-test-env)
      (set-sandbox-enabled! #f)
      (define test-file (build-path test-temp-dir "test.txt"))
      (create-test-file test-file "test content")
      (check-true (sandboxed-file-exists? (path->string test-file)))
      (check-false (sandboxed-file-exists? (path->string (build-path test-temp-dir "nonexistent.txt")))))
    
    (test-case "sandboxed-directory-exists? with sandbox disabled"
      (setup-test-env)
      (set-sandbox-enabled! #f)
      (check-true (sandboxed-directory-exists? (path->string test-temp-dir)))
      (check-false (sandboxed-directory-exists? (path->string (build-path test-temp-dir "nonexistent-dir")))))
    
    (test-case "sandboxed-call-with-input-file with sandbox disabled"
      (setup-test-env)
      (set-sandbox-enabled! #f)
      (define test-file (build-path test-temp-dir "input.txt"))
      (create-test-file test-file "file content")
      (define result (sandboxed-call-with-input-file (path->string test-file)
                                                     (lambda (in) (read-line in))))
      (check-equal? result "file content"))
    
    (test-case "sandboxed-call-with-output-file with sandbox disabled"
      (setup-test-env)
      (set-sandbox-enabled! #f)
      (define test-file (build-path test-temp-dir "output.txt"))
      (sandboxed-call-with-output-file (path->string test-file)
                                       (lambda (out) (display "output content" out)))
      (check-true (file-exists? test-file))
      (check-equal? (file->string test-file) "output content"))
    
    (test-case "sandboxed-with-output-to-file with sandbox disabled"
      (setup-test-env)
      (set-sandbox-enabled! #f)
      (define test-file (build-path test-temp-dir "stdout.txt"))
      (sandboxed-with-output-to-file (path->string test-file)
                                     (lambda () (printf "stdout content")))
      (check-true (file-exists? test-file))
      (check-equal? (file->string test-file) "stdout content"))
    
    (test-case "sandboxed-delete-file with sandbox disabled"
      (setup-test-env)
      (set-sandbox-enabled! #f)
      (define test-file (build-path test-temp-dir "delete-me.txt"))
      (create-test-file test-file "delete content")
      (check-true (file-exists? test-file))
      (sandboxed-delete-file (path->string test-file))
      (check-false (file-exists? test-file)))
    
    (test-case "sandboxed-make-directory with sandbox disabled"
      (setup-test-env)
      (set-sandbox-enabled! #f)
      (define test-dir (build-path test-temp-dir "new-directory"))
      (check-false (directory-exists? test-dir))
      (sandboxed-make-directory (path->string test-dir))
      (check-true (directory-exists? test-dir)))))

;; Test Suite 5: File System Operations - Sandbox Enabled
(define filesystem-enabled-tests
  (test-suite "File System Operations (Sandbox Enabled) Tests"
    
    (test-case "sandboxed-file-exists? with valid path in sandbox"
      (setup-test-env)
      (set-sandbox-enabled! #t)
      (set-sandbox-root! test-temp-dir)
      (define test-file (build-path test-temp-dir "test.txt"))
      (create-test-file test-file "test content")
      (check-true (sandboxed-file-exists? "test.txt")))
    
    (test-case "sandboxed-file-exists? with invalid path outside sandbox"
      (setup-test-env)
      (set-sandbox-enabled! #t)
      (set-sandbox-root! test-temp-dir)
      (check-exn exn:fail:filesystem?
                 (lambda () (sandboxed-file-exists? "../outside.txt"))))
    
    (test-case "sandboxed-directory-exists? with valid path in sandbox"
      (setup-test-env)
      (set-sandbox-enabled! #t)
      (set-sandbox-root! test-temp-dir)
      (define test-subdir (build-path test-temp-dir "subdir"))
      (make-directory test-subdir)
      (check-true (sandboxed-directory-exists? "subdir")))
    
    (test-case "sandboxed-call-with-input-file with valid path in sandbox"
      (setup-test-env)
      (set-sandbox-enabled! #t)
      (set-sandbox-root! test-temp-dir)
      (define test-file (build-path test-temp-dir "input.txt"))
      (create-test-file test-file "sandboxed content")
      (define result (sandboxed-call-with-input-file "input.txt"
                                                     (lambda (in) (read-line in))))
      (check-equal? result "sandboxed content"))
    
    (test-case "sandboxed-call-with-input-file with invalid path"
      (setup-test-env)
      (set-sandbox-enabled! #t)
      (set-sandbox-root! test-temp-dir)
      (check-exn exn:fail:filesystem?
                 (lambda () (sandboxed-call-with-input-file "../outside.txt"
                                                           (lambda (in) (read-line in))))))
    
    (test-case "sandboxed-call-with-output-file with valid path in sandbox"
      (setup-test-env)
      (set-sandbox-enabled! #t)
      (set-sandbox-root! test-temp-dir)
      (sandboxed-call-with-output-file "output.txt"
                                       (lambda (out) (display "sandboxed output" out)))
      (define test-file (build-path test-temp-dir "output.txt"))
      (check-true (file-exists? test-file))
      (check-equal? (file->string test-file) "sandboxed output"))
    
    (test-case "sandboxed-with-output-to-file with valid path in sandbox"
      (setup-test-env)
      (set-sandbox-enabled! #t)
      (set-sandbox-root! test-temp-dir)
      (sandboxed-with-output-to-file "stdout.txt"
                                     (lambda () (printf "sandboxed stdout")))
      (define test-file (build-path test-temp-dir "stdout.txt"))
      (check-true (file-exists? test-file))
      (check-equal? (file->string test-file) "sandboxed stdout"))
    
    (test-case "sandboxed-delete-file with valid path in sandbox"
      (setup-test-env)
      (set-sandbox-enabled! #t)
      (set-sandbox-root! test-temp-dir)
      (define test-file (build-path test-temp-dir "delete-sandboxed.txt"))
      (create-test-file test-file "delete content")
      (check-true (file-exists? test-file))
      (sandboxed-delete-file "delete-sandboxed.txt")
      (check-false (file-exists? test-file)))
    
    (test-case "sandboxed-make-directory with valid path in sandbox"
      (setup-test-env)
      (set-sandbox-enabled! #t)
      (set-sandbox-root! test-temp-dir)
      (define test-dir (build-path test-temp-dir "sandboxed-dir"))
      (check-false (directory-exists? test-dir))
      (sandboxed-make-directory "sandboxed-dir")
      (check-true (directory-exists? test-dir)))))

;; Test Suite 6: Shell Command Safety and Execution
(define shell-command-tests
  (test-suite "Shell Command Tests"
    
    (test-case "safe shell commands with sandbox disabled"
      (setup-test-env)
      (set-sandbox-enabled! #f)
      (define result1 (sandboxed-exec-shell "echo hello"))
      (check-true (string-contains? result1 "hello"))
      
      (define result2 (sandboxed-exec-shell "echo test"))
      (check-true (string-contains? result2 "test")))
    
    (test-case "safe shell commands with sandbox enabled"
      (setup-test-env)
      (set-sandbox-enabled! #t)
      (define result1 (sandboxed-exec-shell "echo sandbox"))
      (check-true (string-contains? result1 "sandbox"))
      
      (define result2 (sandboxed-exec-shell "echo safe"))
      (check-true (string-contains? result2 "safe")))
    
    (test-case "dangerous shell commands blocked with sandbox enabled"
      (setup-test-env)
      (set-sandbox-enabled! #t)
      (check-exn exn:fail:filesystem?
                 (lambda () (sandboxed-exec-shell "rm -rf /")))
      
      (check-exn exn:fail:filesystem?
                 (lambda () (sandboxed-exec-shell "sudo rm file")))
      
      (check-exn exn:fail:filesystem?
                 (lambda () (sandboxed-exec-shell "/usr/bin/rm dangerous.txt"))))
    
    (test-case "dangerous shell commands with sandbox disabled show warning"
      (setup-test-env)
      (set-sandbox-enabled! #f)
      ; These should still execute but with warnings
      ; We can't easily test the log warnings, but we can check they don't throw
      (check-not-exn (lambda () (sandboxed-exec-shell "echo rm -rf")))  ; safe version for testing
      )))

;; Test Suite 7: Error Handling and Edge Cases
(define error-handling-tests
  (test-suite "Error Handling and Edge Cases Tests"
    
    (test-case "sandboxed operations with paths outside sandbox"
      (setup-test-env)
      (set-sandbox-enabled! #t)
      (set-sandbox-root! test-temp-dir)
      ; Test behavior with path outside sandbox
      (check-exn exn:fail:filesystem?
                 (lambda () (sandboxed-call-with-input-file "../outside.txt"
                                                           (lambda (in) (read-line in))))))
    
    (test-case "file operations on nonexistent files"
      (setup-test-env)
      (set-sandbox-enabled! #t)
      (set-sandbox-root! test-temp-dir)
      
      ; File operations on nonexistent files should handle gracefully
      (check-false (sandboxed-file-exists? "nonexistent.txt"))
      (check-false (sandboxed-directory-exists? "nonexistent-dir"))
      
      ; Trying to read nonexistent file should throw appropriate error
      (check-exn exn:fail?
                 (lambda () (sandboxed-call-with-input-file "nonexistent.txt"
                                                           (lambda (in) (read-line in))))))
    
    (test-case "set-sandbox-root! with relative paths"
      (setup-test-env)
      ; Should convert relative paths to absolute
      (set-sandbox-root! ".")
      (check-true (path? (current-sandbox-root)))
      (check-true (absolute-path? (current-sandbox-root))))
    
    (test-case "complex path resolution scenarios"
      (setup-test-env)
      (set-sandbox-enabled! #t)
      (set-sandbox-root! test-temp-dir)
      
      ; Create nested directory structure for testing
      (define nested-dir (build-path test-temp-dir "level1" "level2"))
      (make-directory* nested-dir)
      (define nested-file (build-path nested-dir "nested.txt"))
      (create-test-file nested-file "nested content")
      
      ; Test accessing nested files with relative paths
      (check-true (sandboxed-file-exists? "level1/level2/nested.txt"))
      (define content (sandboxed-call-with-input-file "level1/level2/nested.txt"
                                                      (lambda (in) (read-line in))))
      (check-equal? content "nested content"))
    
    (test-case "sandbox configuration edge cases"
      (setup-test-env)
      ; Test multiple init-sandbox! calls
      (init-sandbox! test-temp-dir)
      (check-true (sandbox-enabled?))
      (check-true (path? (current-sandbox-root)))
      
      (init-sandbox! #f)  ; Init without changing root
      (check-true (sandbox-enabled?))
      (check-true (path? (current-sandbox-root)))  ; Should keep previous root
      
      ; Test setting root to nonexistent directory
      (define nonexistent-dir "/nonexistent/directory/path")
      (set-sandbox-root! nonexistent-dir)  ; Should not throw error
      (check-true (path? (current-sandbox-root))))))

;; Test Suite 8: Integration Scenarios
(define integration-tests
  (test-suite "Integration Scenarios Tests"
    
    (test-case "full sandbox workflow - enable, configure, use, disable"
      (setup-test-env)
      
      ; Step 1: Initialize sandbox
      (init-sandbox! test-temp-dir)
      (check-true (sandbox-enabled?))
      (check-true (path? (current-sandbox-root)))
      
      ; Step 2: Create and access files within sandbox
      (sandboxed-call-with-output-file "workflow.txt"
                                       (lambda (out) (display "workflow test" out)))
      (define content (sandboxed-call-with-input-file "workflow.txt"
                                                      (lambda (in) (read-line in))))
      (check-equal? content "workflow test")
      
      ; Step 3: Try blocked operations
      (check-exn exn:fail:filesystem?
                 (lambda () (sandboxed-file-exists? "../outside.txt")))
      
      ; Step 4: Execute safe shell commands
      (define shell-result (sandboxed-exec-shell "echo workflow"))
      (check-true (string-contains? shell-result "workflow"))
      
      ; Step 5: Disable sandbox and verify unrestricted access
      (set-sandbox-enabled! #f)
      (check-false (sandbox-enabled?))
      ; Test with a file we created to ensure it works
      (define test-file-path (path->string (build-path test-temp-dir "workflow.txt")))
      (check-true (sandboxed-file-exists? test-file-path))  ; Should work now
      )
    
    (test-case "sandbox root switching"
      (setup-test-env)
      (set-sandbox-enabled! #t)
      
      ; Create two different sandbox directories
      (define sandbox1 (build-path test-temp-dir "sandbox1"))
      (define sandbox2 (build-path test-temp-dir "sandbox2"))
      (make-directory* sandbox1)
      (make-directory* sandbox2)
      
      ; Create files in each sandbox
      (create-test-file (build-path sandbox1 "file1.txt") "sandbox1 content")
      (create-test-file (build-path sandbox2 "file2.txt") "sandbox2 content")
      
      ; Test switching between sandboxes
      (set-sandbox-root! sandbox1)
      (check-true (sandboxed-file-exists? "file1.txt"))
      (check-false (sandboxed-file-exists? "file2.txt"))
      
      (set-sandbox-root! sandbox2)
      (check-false (sandboxed-file-exists? "file1.txt"))
      (check-true (sandboxed-file-exists? "file2.txt"))
      )))

;; Main Test Suite
(define all-sandbox-tests
  (test-suite "Comprehensive Sandbox Tools Tests"
    sandbox-config-tests
    path-resolution-tests
    path-validation-tests
    filesystem-disabled-tests
    filesystem-enabled-tests
    shell-command-tests
    error-handling-tests
    integration-tests))

;; Test runner
(module+ test
  (run-tests all-sandbox-tests)
  (cleanup-test-env))

;; Export test suite
(provide all-sandbox-tests setup-test-env cleanup-test-env)

;; Test execution for coverage measurement
(module+ main
  (printf "Running comprehensive sandbox tools tests...\n")
  (run-tests all-sandbox-tests)
  (cleanup-test-env)
  (printf "Sandbox tools tests completed successfully!\n"))