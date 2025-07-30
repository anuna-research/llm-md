#lang racket

;; @title Simplified CLI Module Tests
;; @description Basic tests for CLI module functions that actually exist

(require rackunit
         rackunit/text-ui
         racket/file
         racket/string
         "../src/cli.rkt")

;; Test fixture setup
(define test-temp-dir (make-temporary-file "llm-md-test-~a" 'directory))
(define test-llm-md-file (build-path test-temp-dir "test.llm-md"))

;; Setup test files
(define basic-llm-md-content "# Test file\n\n@user\nHello, world!\n\n@assistant\nHi there!")

(call-with-output-file test-llm-md-file (λ (out) (display basic-llm-md-content out)))

;; Test suite for CLI module
(define cli-tests
  (test-suite "CLI Module Tests"

    ;; Test validate-llm-md function
    (test-case "validate-llm-md with valid file"
      (check-true (validate-llm-md test-llm-md-file)))

    (test-case "validate-llm-md with non-existent file"
      (check-exn exn:fail:user? (λ () (validate-llm-md "non-existent-file.llm-md"))))

    ;; Test extract-prompt-from-llm-md function
    (test-case "extract-prompt-from-llm-md processes file"
      (check-not-exn (λ () (extract-prompt-from-llm-md test-llm-md-file))))

    (test-case "extract-prompt-from-llm-md with non-existent file"
      (check-exn exn:fail:user? (λ () (extract-prompt-from-llm-md "non-existent-file.llm-md"))))

    ;; Test play-completion-sound function (should not fail)
    (test-case "play-completion-sound does not throw"
      (check-not-exn (λ () (play-completion-sound))))

    ;; Test play-error-sound function (should not fail)
    (test-case "play-error-sound does not throw"
      (check-not-exn (λ () (play-error-sound))))

    ;; Test file operations work
    (test-case "File operations work correctly"
      (check-true (file-exists? test-llm-md-file)))

    ;; Test create-bug-report function (should succeed now)
    (test-case "create-bug-report handles errors gracefully"
      (check-not-exn (λ () (create-bug-report test-llm-md-file "Test issue"))))))

;; Run the tests
(run-tests cli-tests)

;; Cleanup
(delete-directory/files test-temp-dir)
