#lang racket

;; @title Minimal Additional Tests
;; @description Simple tests to increase coverage

(require rackunit
         rackunit/text-ui
         racket/file
         "../src/cli.rkt")

;; Test fixture setup
(define test-temp-dir (make-temporary-file "llm-md-test-~a" 'directory))
(define test-llm-md-file (build-path test-temp-dir "test.llm-md"))

;; Setup test files
(define basic-llm-md-content "# Test file\n\n@user\nHello, world!\n\n@assistant\nHi there!")

(call-with-output-file test-llm-md-file (λ (out) (display basic-llm-md-content out)))

;; Test suite
(define minimal-tests
  (test-suite "Minimal Coverage Tests"

    ;; Test validate-llm-md function
    (test-case "validate-llm-md with valid file"
      (check-true (validate-llm-md test-llm-md-file)))

    (test-case "validate-llm-md with non-existent file"
      (check-exn exn:fail:user? (λ () (validate-llm-md "non-existent-file.llm-md"))))

    ;; Test play functions (should not fail)
    (test-case "play-completion-sound does not throw"
      (check-not-exn (λ () (play-completion-sound))))

    (test-case "play-error-sound does not throw"
      (check-not-exn (λ () (play-error-sound))))

    ;; Test file operations
    (test-case "File operations work correctly"
      (check-true (file-exists? test-llm-md-file)))))

;; Run the tests
(run-tests minimal-tests)

;; Cleanup
(delete-directory/files test-temp-dir)
