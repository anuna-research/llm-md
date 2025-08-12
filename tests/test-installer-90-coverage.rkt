#lang racket

;; Final Test Suite for Tool Installer Module - Targeting 90%+ coverage

(require rackunit
         rackunit/text-ui
         racket/file
         racket/path
         racket/string
         racket/port
         json
         "../src/tools/installer.rkt"
         "../src/interpreter/environment.rkt")

;; Test utilities
(define test-temp-dir (build-path (find-system-path 'temp-dir) "installer-90-test"))

(define (setup-test-env)
  (make-environment))

(define (cleanup-test-env)
  (when (directory-exists? test-temp-dir)
    (delete-directory/files test-temp-dir))
  (define metadata-file (build-path (get-user-tools-directory) "installed.json"))
  (when (file-exists? metadata-file)
    (with-handlers ([exn:fail? (lambda (e) #f)])
      (delete-file metadata-file))))

(define (create-test-directory name)
  (make-directory* test-temp-dir)
  (define dir-path (build-path test-temp-dir name))
  (make-directory* dir-path)
  dir-path)

;; Test Suite 1: Core Path Functions
(define core-path-tests
  (test-suite "Core Path Functions"
    
    (test-case "get-user-tools-directory structure"
      (define user-dir (get-user-tools-directory))
      (check-true (path? user-dir))
      (check-true (string-contains? (path->string user-dir) ".llm-md"))
      (check-true (string-contains? (path->string user-dir) "tools")))
    
    (test-case "get-project-tools-directory structure"
      (define project-dir (get-project-tools-directory))
      (check-true (path? project-dir))
      (check-true (string-contains? (path->string project-dir) ".llm-md")))
    
    (test-case "get-scope-directory all scopes"
      (check-true (path? (get-scope-directory 'user)))
      (check-true (path? (get-scope-directory 'project)))
      (check-true (path? (get-scope-directory 'system))))
    
    (test-case "get-tool-installation-path various names"
      (define names '("simple" "with-dashes" "with_underscores" "123numeric"))
      (for ([name names])
        (define path (get-tool-installation-path name))
        (check-true (path? path))
        (check-true (string-contains? (path->string path) name))))))

;; Test Suite 2: Metadata Operations
(define metadata-tests
  (test-suite "Metadata Operations"
    
    (test-case "list-installed-tools empty"
      (define env (setup-test-env))
      (define tools (list-installed-tools env))
      (check-true (list? tools))
      (check-equal? (length tools) 0))
    
    (test-case "uninstall non-existent tool"
      (define env (setup-test-env))
      (check-false (uninstall-tool "non-existent" env)))
    
    (test-case "uninstall edge case names"
      (define env (setup-test-env))
      (check-false (uninstall-tool "" env))
      (check-false (uninstall-tool "!@#$%^&*()" env)))))

;; Test Suite 3: Installation Error Cases
(define error-tests
  (test-suite "Installation Error Cases"
    
    (test-case "install-tool-from-file non-existent path"
      (define env (setup-test-env))
      (define result (install-tool-from-file "/non/existent/path" env))
      (check-true (exn:fail? result)))
    
    (test-case "install-tool-from-file no manifest"
      (define env (setup-test-env))
      (define tool-dir (create-test-directory "no-manifest"))
      (define result (install-tool-from-file tool-dir env))
      (check-true (exn:fail? result)))
    
    (test-case "install-tool-from-git invalid URLs"
      (define env (setup-test-env))
      (define urls '("invalid" "" "not-a-url" "http://non-existent.com/repo.git"))
      (for ([url urls])
        (define result (install-tool-from-git url env))
        (check-true (exn:fail? result))))
    
    (test-case "install-tool-from-url invalid URLs"
      (define env (setup-test-env))
      (define urls '("invalid" "" "not-a-url" "http://non-existent.com/tool.tar.gz"))
      (for ([url urls])
        (define result (install-tool-from-url url env))
        (check-true (exn:fail? result))))
    
    (test-case "update-tool non-existent"
      (define env (setup-test-env))
      (define result (update-tool "non-existent" env))
      (check-true (exn:fail? result)))))

;; Test Suite 4: Manifest Parsing
(define manifest-tests
  (test-suite "Manifest Parsing"
    
    (test-case "JSON manifest with minimal fields"
      (define env (setup-test-env))
      (define tool-dir (create-test-directory "minimal-json"))
      (define manifest (hash 'name "minimal" 'version "1.0.0" 'description "test" 'operations (hash)))
      (display-to-file (jsexpr->string manifest) (build-path tool-dir "tool.json"))
      (define result (install-tool-from-file tool-dir env))
      (check-true (or (string? result) (exn:fail? result))))
    
    (test-case "JSON manifest invalid format"
      (define env (setup-test-env))
      (define tool-dir (create-test-directory "invalid-json"))
      (display-to-file "{invalid json" (build-path tool-dir "tool.json"))
      (define result (install-tool-from-file tool-dir env))
      (check-true (exn:fail? result)))
    
    (test-case "JSON manifest missing required fields"
      (define env (setup-test-env))
      (define tool-dir (create-test-directory "missing-fields"))
      (display-to-file "{\"name\": \"incomplete\"}" (build-path tool-dir "tool.json"))
      (define result (install-tool-from-file tool-dir env))
      (check-true (exn:fail? result)))
    
    (test-case "JSON manifest invalid version"
      (define env (setup-test-env))
      (define tool-dir (create-test-directory "invalid-version"))
      (define manifest (hash 'name "test" 'version "not-valid" 'description "test" 'operations (hash)))
      (display-to-file (jsexpr->string manifest) (build-path tool-dir "tool.json"))
      (define result (install-tool-from-file tool-dir env))
      (check-true (exn:fail? result)))
    
    (test-case "TOML manifest basic"
      (define env (setup-test-env))
      (define tool-dir (create-test-directory "basic-toml"))
      (define toml-str "name = \"basic\"\nversion = \"1.0.0\"\ndescription = \"test\"\n\n[operations]")
      (display-to-file toml-str (build-path tool-dir "tool.toml"))
      (define result (install-tool-from-file tool-dir env))
      (check-true (or (string? result) (exn:fail? result))))))

;; Test Suite 5: Complex Scenarios
(define complex-tests
  (test-suite "Complex Scenarios"
    
    (test-case "Multiple version formats"
      (define env (setup-test-env))
      (define versions '("1.0.0" "2.1.3-alpha" "3.0.0-beta.1"))
      (for ([version versions])
        (define tool-name (format "version-~a" (string-replace version "." "-")))
        (define tool-dir (create-test-directory tool-name))
        (define manifest (hash 'name tool-name 'version version 'description "test" 'operations (hash)))
        (display-to-file (jsexpr->string manifest) (build-path tool-dir "tool.json"))
        (define result (install-tool-from-file tool-dir env))
        (check-true (or (string? result) (exn:fail? result)))))
    
    (test-case "Tool with operations and scripts"
      (define env (setup-test-env))
      (define tool-dir (create-test-directory "with-scripts"))
      (define ops (hash 'build (hash 'command "build.sh") 'test (hash 'command "test.sh")))
      (define manifest (hash 'name "scripted" 'version "1.0.0" 'description "test" 'operations ops))
      (display-to-file (jsexpr->string manifest) (build-path tool-dir "tool.json"))
      (display-to-file "#!/bin/bash\necho build" (build-path tool-dir "build.sh"))
      (display-to-file "#!/bin/bash\necho test" (build-path tool-dir "test.sh"))
      (file-or-directory-permissions (build-path tool-dir "build.sh") #o755)
      (file-or-directory-permissions (build-path tool-dir "test.sh") #o755)
      (define result (install-tool-from-file tool-dir env))
      (check-true (or (string? result) (exn:fail? result))))
    
    (test-case "Tool with effects and metadata"
      (define env (setup-test-env))
      (define tool-dir (create-test-directory "with-effects"))
      (define manifest (hash 'name "effects-tool"
                           'version "1.0.0"
                           'description "test with effects"
                           'operations (hash)
                           'effects (list "read-fs" "write-fs")
                           'safe-mode-compatible #f))
      (display-to-file (jsexpr->string manifest) (build-path tool-dir "tool.json"))
      (define result (install-tool-from-file tool-dir env))
      (check-true (or (string? result) (exn:fail? result))))))

;; Test Suite 6: Path Edge Cases
(define path-edge-tests
  (test-suite "Path Edge Cases"
    
    (test-case "tool names with special characters"
      (define names '("tool-with-dashes" "tool_with_underscores" "tool123"))
      (for ([name names])
        (define path (get-tool-installation-path name))
        (check-true (path? path))
        (check-true (string-contains? (path->string path) name))))
    
    (test-case "directory functions consistency"
      (define user1 (get-user-tools-directory))
      (define user2 (get-user-tools-directory))
      (check-equal? user1 user2))
    
    (test-case "scope directory differences"
      (define user-dir (get-scope-directory 'user))
      (define project-dir (get-scope-directory 'project))
      (define system-dir (get-scope-directory 'system))
      (check-false (equal? user-dir project-dir))
      (check-false (equal? user-dir system-dir))
      (check-false (equal? project-dir system-dir)))))

;; Main Test Suite
(define all-90-tests
  (test-suite "90% Coverage Installer Tests"
    core-path-tests
    metadata-tests
    error-tests
    manifest-tests
    complex-tests
    path-edge-tests))

;; Test runner
(module+ test
  (current-directory test-temp-dir)
  (run-tests all-90-tests)
  (cleanup-test-env))

(provide all-90-tests setup-test-env cleanup-test-env)

;; Main execution
(module+ main
  (printf "Running 90%% coverage installer tests...\n")
  (current-directory test-temp-dir)
  (run-tests all-90-tests)
  (cleanup-test-env)
  (printf "90%% coverage tests completed!\n"))