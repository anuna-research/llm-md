#lang racket

;; Tests for the tools security and permission system

(require rackunit
         "../src/tools/init.rkt"
         "../src/tools/permissions.rkt"
         "../src/tools/registry.rkt"
         "../src/interpreter/environment.rkt"
         "../src/parser/ast.rkt")

(test-case "Security system initialization"
  ;; Initialize the tools system
  (initialize-tools-system!)
  (check-true (tool-system-ready?))
  
  ;; Check that built-in tools have effects registered
  (check-equal? (get-tool-effects "file") '(read-fs write-fs delete-fs))
  (check-equal? (get-tool-effects "shell") '(exec-shell process-spawn env-read))
  (check-equal? (get-tool-effects "search") '(read-fs))
  (check-equal? (get-tool-effects "extract") '())
  (check-equal? (get-tool-effects "diagnostics") '(env-read))
  
  ;; Check safe mode compatibility
  (check-false (is-safe-mode-compatible? "file"))
  (check-false (is-safe-mode-compatible? "shell"))
  (check-true (is-safe-mode-compatible? "search"))
  (check-true (is-safe-mode-compatible? "extract"))
  (check-true (is-safe-mode-compatible? "diagnostics")))

(test-case "Safe mode enforcement"
  (initialize-tools-system!)
  (define env (make-environment))
  
  ;; Enable safe mode
  (set-variable! "safe-mode" #t env)
  
  ;; Create basic file read command
  (define safe-cmd (tool-command "search" "text" '("hello") (hash) #f #f #f))
  (define unsafe-cmd (tool-command "file" "read" '("test.txt") (hash) #f #f #f))
  
  ;; Safe command should work
  (define safe-result (execute-tool-command safe-cmd env))
  (check-true (tool-result? safe-result))
  
  ;; Unsafe command should fail
  (check-exn exn:fail? (lambda () (execute-tool-command unsafe-cmd env))))

(test-case "Session policy enforcement"
  (initialize-tools-system!)
  (define env (make-environment))
  
  ;; Register a restrictive session policy
  (register-session-policy! "default" '(read-fs) '(write-fs delete-fs) env)
  
  ;; Create commands with different effects
  (define read-cmd (tool-command "search" "text" '("hello") (hash) #f #f #f))
  (define write-cmd (tool-command "file" "write" '("test.txt" "content") (hash) #f #f #f))
  
  ;; Read should be allowed
  (define read-result (execute-tool-command read-cmd env))
  (check-true (tool-result? read-result))
  
  ;; Write should be denied
  (check-exn exn:fail? (lambda () (execute-tool-command write-cmd env))))

(test-case "Agent contract enforcement"
  (initialize-tools-system!)
  (define env (make-environment))
  
  ;; Set current agent
  (set-variable! "current-agent-id" "restricted-agent" env)
  
  ;; Create agent contract with limited tool access
  (define contracts (hash "restricted-agent" 
                          (hash 'tools '("search") 
                                'effects '(read-fs))))
  (set-variable! "agent-contracts" contracts env)
  
  ;; Create commands
  (define allowed-cmd (tool-command "search" "text" '("hello") (hash) #f #f #f))
  (define forbidden-cmd (tool-command "file" "write" '("test.txt" "content") (hash) #f #f #f))
  
  ;; Allowed tool should work
  (define allowed-result (execute-tool-command allowed-cmd env))
  (check-true (tool-result? allowed-result))
  
  ;; Forbidden tool should fail
  (check-exn exn:fail? (lambda () (execute-tool-command forbidden-cmd env))))

(test-case "Effect-based access control"
  (initialize-tools-system!)
  (define env (make-environment))
  
  ;; Set current agent
  (set-variable! "current-agent-id" "readonly-agent" env)
  
  ;; Create agent contract that only allows read effects
  (define contracts (hash "readonly-agent" 
                          (hash 'tools '("*")  ; Allow all tools
                                'effects '(read-fs env-read))))  ; But only read effects
  (set-variable! "agent-contracts" contracts env)
  
  ;; Create commands with different effects
  (define read-cmd (tool-command "search" "text" '("hello") (hash) #f #f #f))
  (define write-cmd (tool-command "file" "write" '("test.txt" "content") (hash) #f #f #f))
  (define diag-cmd (tool-command "diagnostics" "info" '() (hash) #f #f #f))
  
  ;; Read and diagnostics should be allowed
  (define read-result (execute-tool-command read-cmd env))
  (check-true (tool-result? read-result))
  
  (define diag-result (execute-tool-command diag-cmd env))
  (check-true (tool-result? diag-result))
  
  ;; Write should be denied due to effect restriction
  (check-exn exn:fail? (lambda () (execute-tool-command write-cmd env))))

(test-case "Multi-layered security"
  (initialize-tools-system!)
  (define env (make-environment))
  
  ;; Enable safe mode
  (set-variable! "safe-mode" #t env)
  
  ;; Set restrictive session policy
  (register-session-policy! "default" '(read-fs) '(exec-shell) env)
  
  ;; Set current agent with specific contract
  (set-variable! "current-agent-id" "secure-agent" env)
  (define contracts (hash "secure-agent" 
                          (hash 'tools '("search" "extract" "diagnostics")
                                'effects '(read-fs env-read))))
  (set-variable! "agent-contracts" contracts env)
  
  ;; Test a command that should pass all security layers
  (define safe-cmd (tool-command "search" "text" '("hello") (hash) #f #f #f))
  (define safe-result (execute-tool-command safe-cmd env))
  (check-true (tool-result? safe-result))
  
  ;; Test commands that should fail at different layers
  
  ;; Fail at safe mode (unsafe tool)
  (define unsafe-tool-cmd (tool-command "shell" "exec" '("echo hello") (hash) #f #f #f))
  (check-exn exn:fail? (lambda () (execute-tool-command unsafe-tool-cmd env)))
  
  ;; Fail at session policy (denied effect - but shell is already blocked by safe mode)
  ;; So let's create a hypothetical "network" tool for this test
  (register-tool! "network" (hash 'ping (lambda (args flags env) "pong")) #:version "1.0.0")
  (set-tool-effects! "network" '(net-out))
  (mark-tool-safe-mode-compatible! "network" #t)  ; Make it safe mode compatible
  
  (register-session-policy! "default" '(read-fs) '(net-out) env)  ; Deny network
  (define net-cmd (tool-command "network" "ping" '("example.com") (hash) #f #f #f))
  (check-exn exn:fail? (lambda () (execute-tool-command net-cmd env))))

(printf "All security tests completed successfully!\n")
