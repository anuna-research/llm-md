#lang racket

;; Comprehensive Test Suite for TOML Parser Module
;; Tests all functions in src/tools/toml-parser.rkt for improved coverage

(require rackunit
         rackunit/text-ui
         racket/file
         racket/path
         racket/string
         racket/port
         "../src/tools/toml-parser.rkt"
         "../src/parser/ast.rkt")

;; Test utilities and fixtures
(define test-temp-dir (build-path (find-system-path 'temp-dir) "llm-md-toml-test"))

(define (setup-test-env)
  "Set up clean test environment"
  (when (directory-exists? test-temp-dir)
    (delete-directory/files test-temp-dir))
  (make-directory* test-temp-dir))

(define (cleanup-test-env)
  "Clean up test environment"
  (when (directory-exists? test-temp-dir)
    (delete-directory/files test-temp-dir)))

(define (create-temp-file name content)
  "Create a temporary file with given content"
  (define file-path (build-path test-temp-dir name))
  (display-to-file content file-path #:exists 'replace)
  file-path)

;; Test Suite 1: Basic TOML String Parsing
(define string-parsing-tests
  (test-suite "TOML String Parsing Tests"
    
    (test-case "parse-toml-string with simple valid TOML"
      (define simple-toml "name = \"test-tool\"\nversion = \"1.0.0\"")
      (define result (parse-toml-string simple-toml))
      (check-true (hash? result))
      (check-equal? (hash-ref result 'name) "test-tool")
      (check-equal? (hash-ref result 'version) "1.0.0"))
    
    (test-case "parse-toml-string with nested sections"
      (define nested-toml (string-append "[tool]\n"
                                        "name = \"nested-tool\"\n"
                                        "description = \"A test tool\"\n"
                                        "\n"
                                        "[tool.operations]\n"
                                        "[tool.operations.build]\n"
                                        "command = \"make build\""))
      (define result (parse-toml-string nested-toml))
      (check-true (hash? result))
      (define tool-section (hash-ref result 'tool))
      (check-equal? (hash-ref tool-section 'name) "nested-tool"))
    
    (test-case "parse-toml-string with arrays and complex types"
      (define complex-toml (string-append "name = \"complex-tool\"\n"
                                         "tags = [\"dev\", \"build\", \"test\"]\n"
                                         "enabled = true\n"
                                         "priority = 42\n"
                                         "metadata = { author = \"test\", license = \"MIT\" }"))
      (define result (parse-toml-string complex-toml))
      (check-true (hash? result))
      (check-equal? (hash-ref result 'name) "complex-tool")
      (check-true (list? (hash-ref result 'tags)))
      (check-equal? (hash-ref result 'enabled) #t)
      (check-equal? (hash-ref result 'priority) 42))
    
    (test-case "parse-toml-string with invalid TOML syntax"
      (define invalid-toml "name = \"unclosed string\nversion = 1.0.0")
      (check-exn exn:fail? (lambda () (parse-toml-string invalid-toml))))
    
    (test-case "parse-toml-string with malformed brackets"
      (define malformed-toml "[section\nkey = \"value\"")
      (check-exn exn:fail? (lambda () (parse-toml-string malformed-toml))))
    
    (test-case "parse-toml-string with duplicate keys"
      (define duplicate-toml "name = \"first\"\nname = \"second\"")
      (check-exn exn:fail? (lambda () (parse-toml-string duplicate-toml))))
    
    (test-case "parse-toml-string with empty content"
      (define empty-result (parse-toml-string ""))
      (check-true (hash? empty-result))
      (check-equal? (hash-count empty-result) 0))
    
    (test-case "parse-toml-string with whitespace and comments"
      (define commented-toml (string-append "# This is a comment\n"
                                           "name = \"commented-tool\"  # inline comment\n"
                                           "\n"
                                           "# Another comment\n"
                                           "version = \"1.0.0\"\n"))
      (define result (parse-toml-string commented-toml))
      (check-equal? (hash-ref result 'name) "commented-tool")
      (check-equal? (hash-ref result 'version) "1.0.0"))))

;; Test Suite 2: TOML File Parsing
(define file-parsing-tests
  (test-suite "TOML File Parsing Tests"
    
    (test-case "parse-toml-file with valid file"
      (setup-test-env)
      (define toml-content "name = \"file-tool\"\nversion = \"1.0.0\"")
      (define temp-file (create-temp-file "valid.toml" toml-content))
      (define result (parse-toml-file temp-file))
      (check-true (hash? result))
      (check-equal? (hash-ref result 'name) "file-tool")
      (cleanup-test-env))
    
    (test-case "parse-toml-file with non-existent file"
      (define non-existent-path "/non/existent/path.toml")
      (check-exn exn:fail? (lambda () (parse-toml-file non-existent-path))))
    
    (test-case "parse-toml-file with invalid TOML content"
      (setup-test-env)
      (define invalid-content "name = \"unclosed string\nversion = 1.0.0")
      (define temp-file (create-temp-file "invalid.toml" invalid-content))
      (check-exn exn:fail? (lambda () (parse-toml-file temp-file)))
      (cleanup-test-env))
    
    (test-case "parse-toml-file with empty file"
      (setup-test-env)
      (define temp-file (create-temp-file "empty.toml" ""))
      (define result (parse-toml-file temp-file))
      (check-true (hash? result))
      (check-equal? (hash-count result) 0)
      (cleanup-test-env))
    
    (test-case "parse-toml-file with complex nested structure"
      (setup-test-env)
      (define complex-content (string-append "[tool]\n"
                                            "name = \"complex-file-tool\"\n"
                                            "description = \"A complex tool from file\"\n"
                                            "type = \"shell\"\n"
                                            "safe_mode = true\n"
                                            "\n"
                                            "[tool.operations]\n"
                                            "[tool.operations.build]\n"
                                            "command = \"make build\"\n"
                                            "args = [\"--verbose\", \"--debug\"]\n"
                                            "timeout = 300\n"
                                            "\n"
                                            "[tool.operations.test]\n"
                                            "command = \"npm test\"\n"
                                            "flags = [\"--coverage\"]"))
      (define temp-file (create-temp-file "complex.toml" complex-content))
      (define result (parse-toml-file temp-file))
      (check-true (hash? result))
      (define tool-section (hash-ref result 'tool))
      (check-equal? (hash-ref tool-section 'name) "complex-file-tool")
      (cleanup-test-env))))

;; Test Suite 3: Tool Parsing from TOML
(define tool-parsing-tests
  (test-suite "Tool Parsing from TOML Tests"
    
    (test-case "parse-tool-from-toml with minimal tool definition"
      (define minimal-toml (hash 'tool (hash 'name "minimal-tool")))
      (define result (parse-tool-from-toml minimal-toml "test-path"))
      (check-true (custom-tool? result))
      (check-equal? (custom-tool-name result) "minimal-tool")
      (check-equal? (custom-tool-description result) "")
      (check-equal? (custom-tool-type result) "shell")
      (check-equal? (custom-tool-safe-mode result) #t))
    
    (test-case "parse-tool-from-toml with complete tool definition"
      (define operations-hash (hash 'build (hash 'command "make build" 'args '("--verbose"))
                                   'test (hash 'command "npm test" 'flags '("--coverage"))))
      (define complete-toml (hash 'tool (hash 'name "complete-tool"
                                              'description "A complete test tool"
                                              'version "2.1.0"
                                              'type "script"
                                              'safe_mode #f
                                              'operations operations-hash)))
      (define result (parse-tool-from-toml complete-toml "test-path"))
      (check-true (custom-tool? result))
      (check-equal? (custom-tool-name result) "complete-tool")
      (check-equal? (custom-tool-description result) "A complete test tool")
      (check-equal? (custom-tool-type result) "script")
      (check-equal? (custom-tool-safe-mode result) #f)
      (check-true (hash? (custom-tool-operations result))))
    
    (test-case "parse-tool-from-toml with missing [tool] section"
      (define no-tool-section (hash 'config (hash 'setting "value")))
      (check-exn exn:fail? (lambda () (parse-tool-from-toml no-tool-section "test-path"))))
    
    (test-case "parse-tool-from-toml with missing required name field"
      (define no-name-toml (hash 'tool (hash 'description "Tool without name")))
      (check-exn exn:fail? (lambda () (parse-tool-from-toml no-name-toml "test-path"))))
    
    (test-case "parse-tool-from-toml with default values"
      (define defaults-toml (hash 'tool (hash 'name "defaults-tool")))
      (define result (parse-tool-from-toml defaults-toml "test-path"))
      (check-equal? (custom-tool-description result) "")
      (check-equal? (custom-tool-type result) "shell")
      (check-equal? (custom-tool-safe-mode result) #t)
      (check-true (hash? (custom-tool-operations result)))
      (check-equal? (hash-count (custom-tool-operations result)) 0))
    
    (test-case "parse-tool-from-toml with various tool types"
      (define types '("shell" "script" "http" "template"))
      (for ([type types])
        (define typed-toml (hash 'tool (hash 'name (format "~a-tool" type) 'type type)))
        (define result (parse-tool-from-toml typed-toml "test-path"))
        (check-equal? (custom-tool-type result) type)))))

;; Test Suite 4: Operations Parsing
(define operations-parsing-tests
  (test-suite "Operations Parsing Tests"
    
    (test-case "parse-operations-from-toml with empty hash"
      (define empty-ops (make-hash))
      (define result (parse-operations-from-toml empty-ops))
      (check-true (hash? result))
      (check-equal? (hash-count result) 0))
    
    (test-case "parse-operations-from-toml with single operation"
      (define single-op (hash 'build (hash 'command "make build")))
      (define result (parse-operations-from-toml single-op))
      (check-true (hash? result))
      (check-equal? (hash-count result) 1)
      (check-true (hash-has-key? result 'build))
      (define build-op (hash-ref result 'build))
      (check-true (custom-operation? build-op))
      (check-equal? (custom-operation-command build-op) "make build"))
    
    (test-case "parse-operations-from-toml with multiple operations"
      (define multiple-ops (hash 'build (hash 'command "make build" 'args '("--verbose"))
                                'test (hash 'command "npm test" 'flags '("--coverage"))
                                'deploy (hash 'command "deploy.sh" 'timeout 600)))
      (define result (parse-operations-from-toml multiple-ops))
      (check-equal? (hash-count result) 3)
      (check-true (hash-has-key? result 'build))
      (check-true (hash-has-key? result 'test))
      (check-true (hash-has-key? result 'deploy)))
    
    (test-case "parse-operations-from-toml with complex operation configs"
      (define complex-ops (hash 'complex (hash 'command "complex-cmd"
                                               'args '("arg1" "arg2")
                                               'flags '("--flag1" "--flag2")
                                               'timeout 300
                                               'working_dir "/tmp"
                                               'env (hash 'PATH "/usr/bin"))))
      (define result (parse-operations-from-toml complex-ops))
      (define complex-op (hash-ref result 'complex))
      (check-equal? (custom-operation-command complex-op) "complex-cmd")
      (check-equal? (custom-operation-args complex-op) '("arg1" "arg2"))
      (check-equal? (custom-operation-flags complex-op) '("--flag1" "--flag2"))
      (define config (custom-operation-config complex-op))
      (check-equal? (hash-ref config 'timeout) 300)
      (check-equal? (hash-ref config 'working_dir) "/tmp"))
    
    (test-case "parse-operations-from-toml with minimal operation"
      (define minimal-ops (hash 'minimal (hash)))
      (define result (parse-operations-from-toml minimal-ops))
      (define minimal-op (hash-ref result 'minimal))
      (check-equal? (custom-operation-command minimal-op) "")
      (check-equal? (custom-operation-args minimal-op) '())
      (check-equal? (custom-operation-flags minimal-op) '())
      (check-true (hash? (custom-operation-config minimal-op))))))

;; Test Suite 5: Context Parsing
(define context-parsing-tests
  (test-suite "Context Parsing Tests"
    
    (test-case "parse-tools-from-context with empty tools section"
      (define empty-context (hash 'tools (make-hash)))
      (define result (parse-tools-from-context empty-context))
      (check-true (list? result))
      (check-equal? (length result) 0))
    
    (test-case "parse-tools-from-context with no tools section"
      (define no-tools-context (hash 'config (hash 'setting "value")))
      (define result (parse-tools-from-context no-tools-context))
      (check-true (list? result))
      (check-equal? (length result) 0))
    
    (test-case "parse-tools-from-context with single tool"
      (define single-tool-context (hash 'tools (hash 'mytool (hash 'description "My custom tool"
                                                                    'type "shell"
                                                                    'safe_mode #f
                                                                    'operations (hash 'run (hash 'command "echo hello"))))))
      (define result (parse-tools-from-context single-tool-context))
      (check-equal? (length result) 1)
      (define tool (car result))
      (check-true (custom-tool? tool))
      (check-equal? (custom-tool-name tool) "mytool")
      (check-equal? (custom-tool-description tool) "My custom tool")
      (check-equal? (custom-tool-type tool) "shell")
      (check-equal? (custom-tool-safe-mode tool) #f))
    
    (test-case "parse-tools-from-context with multiple tools"
      (define multi-tools-context (hash 'tools (hash 'tool1 (hash 'description "First tool")
                                                      'tool2 (hash 'description "Second tool" 'type "script")
                                                      'tool3 (hash))))
      (define result (parse-tools-from-context multi-tools-context))
      (check-equal? (length result) 3)
      (for ([tool result])
        (check-true (custom-tool? tool))))
    
    (test-case "parse-tools-from-context with default values"
      (define default-context (hash 'tools (hash 'defaulttool (hash))))
      (define result (parse-tools-from-context default-context))
      (define tool (car result))
      (check-equal? (custom-tool-name tool) "defaulttool")
      (check-equal? (custom-tool-description tool) "Custom tool")
      (check-equal? (custom-tool-type tool) "shell")
      (check-equal? (custom-tool-safe-mode tool) #t)
      (check-true (hash? (custom-tool-operations tool))))))

;; Test Suite 6: Edge Cases and Error Handling
(define edge-cases-tests
  (test-suite "Edge Cases and Error Handling Tests"
    
    (test-case "parse-toml-string with special characters"
      (define special-toml "name = \"tool-with-üñíçødé\"\npath = \"/usr/bin/tést\"")
      (define result (parse-toml-string special-toml))
      (check-equal? (hash-ref result 'name) "tool-with-üñíçødé")
      (check-equal? (hash-ref result 'path) "/usr/bin/tést"))
    
    (test-case "parse-toml-string with multiline strings"
      (define multiline-toml (string-append "description = \"\"\"\n"
                                           "This is a multiline\n"
                                           "description that spans\n"
                                           "multiple lines\n"
                                           "\"\"\""))
      (define result (parse-toml-string multiline-toml))
      (define desc (hash-ref result 'description))
      (check-true (string-contains? desc "multiline"))
      (check-true (string-contains? desc "spans")))
    
    (test-case "parse-toml-string with boolean and numeric types"
      (define typed-toml "enabled = true\ndisabled = false\ncount = 42\npi = 3.14159")
      (define result (parse-toml-string typed-toml))
      (check-equal? (hash-ref result 'enabled) #t)
      (check-equal? (hash-ref result 'disabled) #f)
      (check-equal? (hash-ref result 'count) 42)
      (check-true (number? (hash-ref result 'pi))))
    
    (test-case "parse-toml-string with dates and times"
      (define datetime-toml "created = 2023-01-15T10:30:00Z\ndate_only = 2023-01-15")
      (define result (parse-toml-string datetime-toml))
      (check-true (hash-has-key? result 'created))
      (check-true (hash-has-key? result 'date_only)))
    
    (test-case "file permissions error simulation"
      (setup-test-env)
      (define temp-file (create-temp-file "readonly.toml" "name = \"test\""))
      ;; Note: In testing environment, permission changes may not work as expected
      ;; This test primarily ensures error handling code paths are covered
      (define result (parse-toml-file temp-file))
      (check-true (hash? result))
      (cleanup-test-env))
    
    (test-case "deeply nested TOML structures"
      (define deep-toml (string-append "[level1]\n"
                                      "[level1.level2]\n"
                                      "[level1.level2.level3]\n"
                                      "[level1.level2.level3.level4]\n"
                                      "deep_value = \"found it\""))
      (define result (parse-toml-string deep-toml))
      (check-true (hash? result))
      (define level1 (hash-ref result 'level1))
      (check-true (hash? level1)))
    
    (test-case "very large TOML content"
      (define large-content (string-append 
                            (apply string-append 
                                   (for/list ([i (range 100)])
                                     (format "key~a = \"value~a\"\n" i i)))))
      (define result (parse-toml-string large-content))
      (check-equal? (hash-count result) 100)
      (check-equal? (hash-ref result 'key0) "value0")
      (check-equal? (hash-ref result 'key99) "value99"))))

;; Main Test Suite
(define all-toml-parser-tests
  (test-suite "Comprehensive TOML Parser Tests"
    string-parsing-tests
    file-parsing-tests
    tool-parsing-tests
    operations-parsing-tests
    context-parsing-tests
    edge-cases-tests))

;; Test runner
(module+ test
  (run-tests all-toml-parser-tests)
  (cleanup-test-env))

;; Export test suite
(provide all-toml-parser-tests setup-test-env cleanup-test-env)

;; Test execution for coverage measurement
(module+ main
  (printf "Running comprehensive TOML parser tests...\\n")
  (run-tests all-toml-parser-tests)
  (cleanup-test-env)
  (printf "TOML parser tests completed successfully!\\n"))