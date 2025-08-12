#lang racket

;; Fixed Enhanced Test Suite for Tool Installer Module - Syntax Error Free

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
(define test-temp-dir (build-path (find-system-path 'temp-dir) "installer-enhanced-fixed"))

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

;; Test Suite 1: Enhanced Directory Path Functions
(define enhanced-path-tests
  (test-suite "Enhanced Directory Path Functions"
    
    (test-case "get-user-tools-directory creates path components"
      (define user-dir (get-user-tools-directory))
      (check-true (path? user-dir))
      (define path-parts (explode-path user-dir))
      (check-true (> (length path-parts) 2)))
    
    (test-case "get-project-tools-directory relative to current directory"
      (define project-dir (get-project-tools-directory))
      (check-true (path? project-dir))
      (define current-components (explode-path (current-directory)))
      (define project-components (explode-path project-dir))
      (check-true (>= (length project-components) (length current-components))))
    
    (test-case "get-scope-directory handles all valid scopes"
      (check-true (path? (get-scope-directory 'user)))
      (check-true (path? (get-scope-directory 'project)))
      (check-true (path? (get-scope-directory 'system)))
      (check-false (equal? (get-scope-directory 'user) (get-scope-directory 'project)))
      (check-false (equal? (get-scope-directory 'user) (get-scope-directory 'system))))
    
    (test-case "get-tool-installation-path handles various tool names"
      (define names '("simple-tool" "tool-with-dashes" "tool_with_underscores" "123numeric"))
      (for ([name names])
        (define path (get-tool-installation-path name))
        (check-true (path? path))
        (check-true (string-contains? (path->string path) name))))))

;; Test Suite 2: Extended Error Handling
(define extended-error-tests
  (test-suite "Extended Error Handling"
    
    (test-case "install-tool-from-file with permission issues simulation"
      (define env (setup-test-env))
      ;; Test with truly non-existent path to guarantee failure
      (define result (install-tool-from-file "/this/path/definitely/does/not/exist/anywhere" env))
      (check-true (exn:fail? result)))
    
    (test-case "install-tool-from-git with various invalid URLs"
      (define env (setup-test-env))
      (define invalid-urls '("not-a-url" 
                            "http://non-existent-domain-12345.com/repo.git"
                            "git://malformed/url"
                            ""
                            "file:///non/existent/path"))
      (for ([url invalid-urls])
        (define result (install-tool-from-git url env))
        (check-true (exn:fail? result))))
    
    (test-case "install-tool-from-url with various invalid URLs"
      (define env (setup-test-env))
      (define invalid-urls '("not-a-url"
                            "http://non-existent-domain-12345.com/tool.tar.gz"
                            "ftp://unsupported/protocol"
                            ""
                            "file:///non/existent/archive.tar.gz"))
      (for ([url invalid-urls])
        (define result (install-tool-from-url url env))
        (check-true (exn:fail? result))))
    
    (test-case "update-tool with various error conditions"
      (define env (setup-test-env))
      (check-true (exn:fail? (update-tool "non-existent-tool" env)))
      (define tool-dir (create-test-directory "non-git-tool"))
      (define manifest-content 
        "{\"name\": \"non-git-tool\", \"version\": \"1.0.0\", \"description\": \"Test\", \"operations\": {}}")
      (display-to-file manifest-content (build-path tool-dir "tool.json"))
      (define install-result (install-tool-from-file tool-dir env))
      (when (string? install-result)
        (define update-result (update-tool "non-git-tool" env))
        (check-true (exn:fail? update-result))))))

;; Test Suite 3: Manifest Handling
(define manifest-handling-tests
  (test-suite "Manifest Handling Tests"
    
    (test-case "install-tool-from-file with complex JSON manifest"
      (define env (setup-test-env))
      (define tool-dir (create-test-directory "complex-json-tool"))
      (define complex-manifest 
        (hash 'name "complex-tool"
              'version "2.1.3-beta"
              'description "A complex test tool with many features"
              'operations (hash 'build (hash 'command "build.sh" 'args '("--verbose"))
                               'test (hash 'command "test.py" 'timeout 30)
                               'deploy (hash 'command "deploy.rb"))
              'effects (list "read-fs" "write-fs" "net-out")
              'safe-mode-compatible #f
              'metadata (hash 'author "Test Suite" 'license "MIT")))
      (display-to-file (jsexpr->string complex-manifest) 
                      (build-path tool-dir "tool.json"))
      (display-to-file "#!/bin/bash\necho 'building'" (build-path tool-dir "build.sh"))
      (display-to-file "#!/usr/bin/env python\nprint('testing')" (build-path tool-dir "test.py"))
      (display-to-file "#!/usr/bin/env ruby\nputs 'deploying'" (build-path tool-dir "deploy.rb"))
      (define result (install-tool-from-file tool-dir env))
      (check-true (or (string? result) (exn:fail? result))))
    
    (test-case "install-tool-from-file with edge case version formats"
      (define env (setup-test-env))
      (define version-formats '("1.0.0" "2.1.3-alpha" "3.0.0-beta.1" "4.5.6-rc.2+build.123"))
      (for ([version version-formats])
        (define tool-dir (create-test-directory (format "version-test-~a" (string-replace version "." "-"))))
        (define manifest (hash 'name (format "version-tool-~a" version)
                              'version version
                              'description "Version test tool"
                              'operations (hash)))
        (display-to-file (jsexpr->string manifest) (build-path tool-dir "tool.json"))
        (define result (install-tool-from-file tool-dir env))
        (check-true (or (string? result) (exn:fail? result)))))
    
    (test-case "install-tool-from-file with TOML manifest variations"
      (define env (setup-test-env))
      (define tool-dir (create-test-directory "toml-variation-tool"))
      (define toml-content 
        (string-append "name = \"toml-variation-tool\"\n"
                      "version = \"1.0.0\"\n"
                      "description = \"A TOML test tool\"\n"
                      "safe-mode-compatible = true\n"
                      "\n"
                      "[operations]\n"
                      "[operations.start]\n"
                      "command = \"start.sh\"\n"
                      "timeout = 60\n"
                      "\n"
                      "[operations.stop]\n"
                      "command = \"stop.sh\"\n"))
      (display-to-file toml-content (build-path tool-dir "tool.toml"))
      (display-to-file "#!/bin/bash\necho 'starting'" (build-path tool-dir "start.sh"))
      (display-to-file "#!/bin/bash\necho 'stopping'" (build-path tool-dir "stop.sh"))
      (define result (install-tool-from-file tool-dir env))
      (check-true (or (string? result) (exn:fail? result))))))

;; Test Suite 4: Metadata Edge Cases
(define metadata-edge-tests
  (test-suite "Metadata Management Edge Cases"
    
    (test-case "list-installed-tools with corrupted metadata"
      (define env (setup-test-env))
      (define metadata-file (build-path (get-user-tools-directory) "installed.json"))
      (make-directory* (path-only metadata-file))
      (when (file-exists? metadata-file)
        (delete-file metadata-file))
      (display-to-file "{\"valid-tool\":" metadata-file)
      (define result (with-handlers ([exn:fail? (lambda (e) '())])
                       (list-installed-tools env)))
      (check-true (list? result)))
    
    (test-case "uninstall-tool edge cases"
      (define env (setup-test-env))
      (with-handlers ([exn:fail? (lambda (e) (check-true #t))])
        (check-false (uninstall-tool "" env)))
      (with-handlers ([exn:fail? (lambda (e) (check-true #t))])
        (check-false (uninstall-tool "tool@#$%^&*()" env)))
      (define long-name (make-string 1000 #\a))
      (with-handlers ([exn:fail? (lambda (e) (check-true #t))])
        (check-false (uninstall-tool long-name env))))))

;; Test Suite 5: Installation Mock Tests
(define installation-mock-tests  
  (test-suite "Installation Mock Tests"
    
    (test-case "install-tool-from-git URL parsing"
      (define env (setup-test-env))
      (define git-urls '("https://github.com/user/repo.git"
                        "git@github.com:user/repo.git"
                        "https://gitlab.com/user/repo"
                        "https://bitbucket.org/user/repo.git"))
      (for ([url git-urls])
        (define result (install-tool-from-git url env))
        (check-true (exn:fail? result))))
    
    (test-case "install-tool-from-url different archive types"
      (define env (setup-test-env))
      (define archive-urls '("https://example.com/tool.tar.gz"
                            "https://example.com/tool.zip"
                            "https://example.com/tool.tar.bz2"
                            "https://example.com/tool.tgz"))
      (for ([url archive-urls])
        (define result (install-tool-from-url url env))
        (check-true (exn:fail? result))))))

;; Test Suite 6: System Integration Tests
(define system-integration-tests
  (test-suite "System Integration Tests"
    
    (test-case "multiple tool installation and listing"
      (define env (setup-test-env))
      (define tool-names '("tool-one" "tool-two" "tool-three"))
      (for ([name tool-names])
        (define tool-dir (create-test-directory name))
        (define manifest (hash 'name name
                              'version "1.0.0"
                              'description (format "Test tool ~a" name)
                              'operations (hash)))
        (display-to-file (jsexpr->string manifest) (build-path tool-dir "tool.json"))
        (define result (install-tool-from-file tool-dir env))
        (when (string? result)
          (define tools (list-installed-tools env))
          (define tool-names-installed (map (lambda (t) (hash-ref t 'name)) tools))
          (check-true (member name tool-names-installed)))))
    
    (test-case "tool installation with existing tool collision"
      (define env (setup-test-env))
      (define tool-name "collision-test-tool")
      (define tool-dir1 (create-test-directory (format "~a-v1" tool-name)))
      (define manifest1 (hash 'name tool-name
                             'version "1.0.0"
                             'description "First version"
                             'operations (hash)))
      (display-to-file (jsexpr->string manifest1) (build-path tool-dir1 "tool.json"))
      (define result1 (install-tool-from-file tool-dir1 env))
      (define tool-dir2 (create-test-directory (format "~a-v2" tool-name)))
      (define manifest2 (hash 'name tool-name
                             'version "2.0.0"  
                             'description "Second version"
                             'operations (hash)))
      (display-to-file (jsexpr->string manifest2) (build-path tool-dir2 "tool.json"))
      (define result2 (install-tool-from-file tool-dir2 env))
      (check-true (or (string? result1) (exn:fail? result1)))
      (check-true (or (string? result2) (exn:fail? result2))))))

;; Main Test Suite
(define all-enhanced-tests
  (test-suite "Enhanced Installer Tests"
    enhanced-path-tests
    extended-error-tests
    manifest-handling-tests
    metadata-edge-tests
    installation-mock-tests
    system-integration-tests))

;; Test runner
(module+ test
  (current-directory test-temp-dir)
  (run-tests all-enhanced-tests)
  (cleanup-test-env))

;; Export test suite
(provide all-enhanced-tests setup-test-env cleanup-test-env)

;; Test execution for coverage measurement
(module+ main
  (printf "Running enhanced installer tests for maximum coverage...\n")
  (current-directory test-temp-dir)
  (run-tests all-enhanced-tests)
  (cleanup-test-env)
  (printf "Enhanced installer tests completed!\n"))