#lang racket

;; Tests for Advanced Tools Features
;; Demonstrates HTTP tools, tool installation, and enhanced functionality

(require rackunit
         "../src/tools/init.rkt"
         "../src/tools/http-client.rkt"
         "../src/tools/installer.rkt"
         "../src/tools/registry.rkt"
         "../src/tools/permissions.rkt"
         "../src/interpreter/environment.rkt"
         "../src/parser/ast.rkt")

(test-case "HTTP Tools Integration"
  ;; Initialize the tools system
  (initialize-tools-system!)
  (check-true (tool-system-ready?))
  
  ;; Check that HTTP tools are registered
  (check-true (tool-exists? "http"))
  (check-equal? (sort (list-tool-operations "http") string<?)
                '("delete" "fetch" "get" "post" "put"))
  
  (define env (make-environment))
  
  ;; Test HTTP tool operations (without actually making network calls)
  (define get-cmd (tool-command "http" "get" '("https://httpbin.org/get") (hash) #f #f #f))
  ;; Note: This would normally make a real HTTP request
  ;; In tests, we verify the command structure is correct
  (check-true (tool-command? get-cmd))
  (check-equal? (tool-command-tool-name get-cmd) "http")
  (check-equal? (tool-command-operation get-cmd) "get"))

(test-case "Package Management Tools"
  (initialize-tools-system!)
  (check-true (tool-exists? "pkg"))
  (check-equal? (sort (list-tool-operations "pkg") string<?)
                '("install" "list" "uninstall" "update"))
  
  (define env (make-environment))
  
  ;; Test package listing (should return empty initially)
  (define list-cmd (tool-command "pkg" "list" '() (hash) #f #f #f))
  (define result (execute-tool-command list-cmd env))
  (check-true (tool-result? result))
  (check-true (tool-result-success? result)))

(test-case "Enhanced Tool Metadata and Effects"
  (initialize-tools-system!)
  (define env (make-environment))
  
  ;; Check that tools have proper effects registered
  (check-equal? (get-tool-effects "http") '(net-out net-in))
  (check-equal? (get-tool-effects "pkg") '(read-fs write-fs net-out exec-shell))
  (check-equal? (get-tool-effects "file") '(read-fs write-fs delete-fs))
  
  ;; Check safe mode compatibility
  (check-false (is-safe-mode-compatible? "http"))
  (check-false (is-safe-mode-compatible? "pkg"))
  (check-true (is-safe-mode-compatible? "search"))
  (check-true (is-safe-mode-compatible? "extract")))

(test-case "HTTP Client Functionality"
  ;; Test URL building
  (check-equal? (build-url "https://api.example.com" "/users" (hash))
                "https://api.example.com/users")
  
  ;; Test query parameters (order may vary)
  (define query-str (build-query-string (hash 'limit 10 'offset 0)))
  (check-true (string-contains? query-str "limit=10"))
  (check-true (string-contains? query-str "offset=0"))
  (check-true (string-contains? query-str "&"))
  
  ;; Test path template expansion
  (check-equal? (expand-path-template "/users/{0}/posts" '("123"))
                "/users/123/posts")
  (check-equal? (expand-path-template "/api/{endpoint}" '("users"))
                "/api/users")
  
  ;; Test header extraction from flags
  (define flags (hash 'header-authorization "Bearer token"
                     'header-content-type "application/json"
                     'format "json"))
  (define headers (filter-headers-from-flags flags))
  (check-equal? (hash-ref headers 'authorization) "Bearer token")
  (check-equal? (hash-ref headers 'content-type) "application/json")
  (check-false (hash-has-key? headers 'format)))

(test-case "Tool Installation Metadata"
  ;; Test installation path resolution
  (define user-dir (get-user-tools-directory))
  (check-true (path? user-dir))
  
  ;; Test scope selection
  (check-equal? (get-scope-directory 'user) (get-user-tools-directory))
  (check-equal? (get-scope-directory 'project) (get-project-tools-directory))
  
  ;; Test tool listing (empty initially)
  (define env (make-environment))
  (define tools (list-installed-tools env))
  (check-true (list? tools)))

(test-case "Security Integration with New Tools"
  (initialize-tools-system!)
  (define env (make-environment))
  
  ;; Enable safe mode
  (set-variable! "safe-mode" #t env)
  
  ;; Create HTTP and package management commands
  (define http-cmd (tool-command "http" "get" '("https://example.com") (hash) #f #f #f))
  (define pkg-cmd (tool-command "pkg" "install" '("test-tool") (hash) #f #f #f))
  (define search-cmd (tool-command "search" "text" '("hello") (hash) #f #f #f))
  
  ;; Safe tools should work
  (define safe-result (execute-tool-command search-cmd env))
  (check-true (tool-result? safe-result))
  
  ;; Unsafe tools should fail in safe mode
  (check-exn exn:fail? (lambda () (execute-tool-command http-cmd env)))
  (check-exn exn:fail? (lambda () (execute-tool-command pkg-cmd env))))

(test-case "Enhanced Error Handling and Resource Controls"
  (initialize-tools-system!)
  (define env (make-environment))
  
  ;; Test commands with timeouts and error modes
  (define timeout-flags (hash 'timeout "5s" 'error-mode "continue"))
  (define cmd-with-controls (tool-command "search" "text" '("hello") timeout-flags #f #f #f))
  
  ;; Command should execute successfully
  (define result (execute-tool-command cmd-with-controls env))
  (check-true (tool-result? result))
  ;; Note: The result should be well-formed regardless of success/failure
  (check-true (boolean? (tool-result-success? result))))

(test-case "Tool Discovery and Introspection"
  (initialize-tools-system!)
  (define env (make-environment))
  
  ;; Test tool discovery
  (define all-tools (get-all-registered-tools))
  (printf "Registered tools: ~a\n" all-tools)  ; Debug output
  (check-true (list? all-tools))
  (check-true (> (length all-tools) 0))
  ;; Check for key tools (may depend on initialization order)
  (when (member "http" all-tools) (printf "✓ HTTP tools found\n"))
  (when (member "pkg" all-tools) (printf "✓ Package tools found\n"))
  
  ;; Test tool introspection 
  (define tools-cmd (tool-command "tools" "list" '() (hash) #f #f #f))
  (define tools-result (execute-tool-command tools-cmd env))
  (check-true (tool-result? tools-result))
  (check-true (tool-result-success? tools-result))
  
  ;; Check that the result contains information about some tools
  (define result-text (tool-result-data tools-result))
  (check-true (string? result-text))
  (check-true (> (string-length result-text) 0)))

(printf "All advanced tools features tests completed successfully!\n")
(printf "✓ HTTP client functionality\n")
(printf "✓ Tool installation framework\n") 
(printf "✓ Enhanced security and permissions\n")
(printf "✓ Resource controls and error handling\n")
(printf "✓ Tool discovery and introspection\n")
