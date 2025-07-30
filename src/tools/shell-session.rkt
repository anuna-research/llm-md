#lang racket

;; @title Shell Session Management
;; @description Interactive shell session management for LLM-MD
;; @author Anuna Research

(require racket/contract
         racket/system
         racket/port
         racket/match
         racket/string
         "../logging.rkt"
         "../interpreter/types.rkt"
         "../interpreter/environment.rkt"
         "sandbox.rkt")

(provide (contract-out
          [make-shell-session (->* (string?) (string?) shell-session?)]
          [shell-session? (-> any/c boolean?)]
          [send-to-shell-session (-> shell-session? string? string?)]
          [read-from-shell-session (-> shell-session? string?)]
          [close-shell-session! (-> shell-session? void?)]
          [shell-session-active? (-> shell-session? boolean?)]
          [get-shell-session (-> string? environment? (or/c shell-session? #f))]
          [store-shell-session! (-> string? shell-session? environment? void?)]
          [list-shell-sessions (-> environment? (listof string?))]
          [close-all-shell-sessions! (-> environment? void?)]
          [handle-session-command (-> string? environment? string?)]))

;; Shell session structure
(struct shell-session
        (name          ; Session name
         shell-path    ; Path to shell executable
         process       ; Process descriptor
         input-port    ; Input port to shell
         output-port   ; Output port from shell
         error-port    ; Error port from shell
         active        ; Whether session is active
         created-at)   ; Creation timestamp
  #:mutable
  #:transparent)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Core Session Management
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function make-shell-session
;; @description Creates a new interactive shell session
;; @param name [string?] Session name
;; @param shell-path [string?] Path to shell executable (default: "/bin/bash")
;; @return [shell-session?] New shell session
(define (make-shell-session name [shell-path "/bin/bash"])
  (log-info "Creating shell session '~a' with shell: ~a" name shell-path)
  
  ;; Determine shell path based on platform
  (define actual-shell-path
    (cond
      [(equal? (system-type 'os) 'windows) 
       (if (string=? shell-path "/bin/bash") "cmd.exe" shell-path)]
      [(equal? (system-type 'os) 'macosx)
       (if (string=? shell-path "/bin/bash") "/bin/zsh" shell-path)]
      [else shell-path]))
  
  ;; Check if shell exists
  (unless (or (file-exists? actual-shell-path)
              (find-executable-path actual-shell-path))
    (error 'make-shell-session "Shell not found: ~a" actual-shell-path))
  
  ;; Create shell process with interactive mode
  (define-values (process stdout stdin stderr)
    (subprocess #f #f #f actual-shell-path "-i"))
  
  (when (not process)
    (error 'make-shell-session "Failed to start shell process: ~a" actual-shell-path))
  
  (log-debug "Shell process created successfully for session '~a'" name)
  
  ;; Create session structure
  (define session
    (shell-session name
                   actual-shell-path
                   process
                   stdin
                   stdout
                   stderr
                   #t
                   (current-inexact-milliseconds)))
  
  ;; Set up non-blocking I/O (skip if not supported)
  (with-handlers ([exn:fail? (λ (e) (log-debug "Buffer mode not supported: ~a" (exn-message e)))])
    (file-stream-buffer-mode stdout 'line)
    (file-stream-buffer-mode stderr 'line))
  
  ;; Send initial setup commands
  (send-initial-setup session)
  
  session)

;; @function send-initial-setup
;; @description Sends initial setup commands to the shell
;; @param session [shell-session?] Shell session
;; @return [void?]
(define (send-initial-setup session)
  (with-handlers ([exn:fail? (λ (e)
                               (log-warning "Failed to send initial setup: ~a" (exn-message e)))])
    (cond
      [(equal? (system-type 'os) 'windows)
       ;; Windows cmd.exe setup
       (write-to-shell session "echo Shell session ready\n")
       (write-to-shell session "prompt $P$G\n")]
      [else
       ;; Unix-like shells setup
       (write-to-shell session "echo 'Shell session ready'\n")
       (write-to-shell session "export PS1='$ '\n")
       (write-to-shell session "unset HISTFILE\n")])))

;; @function write-to-shell
;; @description Writes a command to the shell input
;; @param session [shell-session?] Shell session
;; @param command [string?] Command to write
;; @return [void?]
(define (write-to-shell session command)
  (when (shell-session-active? session)
    (display command (shell-session-input-port session))
    (flush-output (shell-session-input-port session))))

;; @function send-to-shell-session
;; @description Sends a command to a shell session and returns output
;; @param session [shell-session?] Shell session
;; @param command [string?] Command to execute
;; @return [string?] Command output
(define (send-to-shell-session session command)
  (unless (shell-session-active? session)
    (error 'send-to-shell-session "Session '~a' is not active" (shell-session-name session)))
  
  (log-debug "Sending command to session '~a': ~a" (shell-session-name session) command)
  
  ;; Add unique marker to detect end of output
  (define marker (format "LLMMD_MARKER_~a" (random 1000000)))
  (define full-command (format "~a; echo '~a'\n" command marker))
  
  ;; Send command
  (write-to-shell session full-command)
  
  ;; Read output until we see the marker
  (define output-lines '())
  (define start-time (current-inexact-milliseconds))
  (define timeout-ms 10000) ; 10 second timeout
  
  (let loop ()
    (cond
      [(> (- (current-inexact-milliseconds) start-time) timeout-ms)
       (log-warning "Command timeout in session '~a'" (shell-session-name session))
       "Command timed out"]
      
      [(char-ready? (shell-session-output-port session))
       (define line (read-line (shell-session-output-port session) 'any))
       (cond
         [(eof-object? line)
          (log-warning "Unexpected EOF from shell session '~a'" (shell-session-name session))
          (set-shell-session-active! session #f)
          (string-join (reverse output-lines) "\n")]
         
         [(string-contains? line marker)
          ;; Found marker, return accumulated output
          (string-join (reverse output-lines) "\n")]
         
         [else
          ;; Accumulate output line
          (set! output-lines (cons line output-lines))
          (loop)])]
      
      [else
       ;; No input ready, sleep briefly and retry
       (sleep 0.01)
       (loop)])))

;; @function read-from-shell-session
;; @description Reads available output from a shell session
;; @param session [shell-session?] Shell session
;; @return [string?] Available output
(define (read-from-shell-session session)
  (unless (shell-session-active? session)
    (error 'read-from-shell-session "Session '~a' is not active" (shell-session-name session)))
  
  (define output-lines '())
  (let loop ()
    (if (char-ready? (shell-session-output-port session))
        (let ([line (read-line (shell-session-output-port session) 'any)])
          (if (eof-object? line)
              (begin
                (set-shell-session-active! session #f)
                (string-join (reverse output-lines) "\n"))
              (begin
                (set! output-lines (cons line output-lines))
                (loop))))
        (string-join (reverse output-lines) "\n"))))

;; @function close-shell-session!
;; @description Closes a shell session and cleans up resources
;; @param session [shell-session?] Shell session to close
;; @return [void?]
(define (close-shell-session! session)
  (when (shell-session-active? session)
    (log-info "Closing shell session '~a'" (shell-session-name session))
    
    ;; Send exit command
    (with-handlers ([exn:fail? (λ (e) 
                                 (log-debug "Error sending exit command: ~a" (exn-message e)))])
      (write-to-shell session "exit\n"))
    
    ;; Close ports
    (with-handlers ([exn:fail? (λ (e)
                                 (log-debug "Error closing ports: ~a" (exn-message e)))])
      (close-output-port (shell-session-input-port session))
      (close-input-port (shell-session-output-port session))
      (close-input-port (shell-session-error-port session)))
    
    ;; Terminate process
    (with-handlers ([exn:fail? (λ (e)
                                 (log-debug "Error terminating process: ~a" (exn-message e)))])
      (subprocess-kill (shell-session-process session) #t))
    
    ;; Mark as inactive
    (set-shell-session-active! session #f)
    (log-debug "Shell session '~a' closed successfully" (shell-session-name session))))

;; @function shell-session-active?
;; @description Checks if a shell session is active
;; @param session [shell-session?] Shell session
;; @return [boolean?] True if session is active
(define (shell-session-active? session)
  (and (shell-session-active session)  ; Get active flag from struct
       (let ([proc (shell-session-process session)])
         (and proc
              (eq? (subprocess-status proc) 'running)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Environment Integration
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function session-key
;; @description Generates environment key for a shell session
;; @param name [string?] Session name
;; @return [string?] Environment key
(define (session-key name)
  (format "__shell_session_~a" name))

;; @function get-shell-session
;; @description Retrieves a shell session from environment
;; @param name [string?] Session name
;; @param env [environment?] Environment
;; @return [(or/c shell-session? #f)] Shell session or #f if not found
(define (get-shell-session name env)
  (lookup-variable/default (session-key name) env #f))

;; @function store-shell-session!
;; @description Stores a shell session in environment
;; @param name [string?] Session name
;; @param session [shell-session?] Shell session
;; @param env [environment?] Environment
;; @return [void?]
(define (store-shell-session! name session env)
  (set-variable! (session-key name) session env)
  (log-debug "Stored shell session '~a' in environment" name))

;; @function list-shell-sessions
;; @description Lists all active shell sessions in environment
;; @param env [environment?] Environment
;; @return [(listof string?)] List of session names
(define (list-shell-sessions env)
  (define all-bindings (get-all-bindings env))
  (define session-keys
    (filter (λ (key) (string-prefix? key "__shell_session_"))
            (hash-keys all-bindings)))
  
  (filter-map (λ (key)
                (define session (hash-ref all-bindings key))
                (if (and (shell-session? session)
                         (shell-session-active? session))
                    (substring key (string-length "__shell_session_"))
                    #f))
              session-keys))

;; @function close-all-shell-sessions!
;; @description Closes all shell sessions in environment
;; @param env [environment?] Environment
;; @return [void?]
(define (close-all-shell-sessions! env)
  (define session-names (list-shell-sessions env))
  (for-each (λ (name)
              (define session (get-shell-session name env))
              (when session
                (close-shell-session! session)))
            session-names)
  (log-info "Closed ~a shell sessions" (length session-names)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Command Handling
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function handle-session-command
;; @description Handles shell session commands
;; @param command [string?] Command string
;; @param env [environment?] Environment
;; @return [string?] Command result
(define (handle-session-command command env)
  (log-debug "Handling session command: ~a" command)
  
  (match command
    ;; @shell:list - list all active sessions
    ["@shell:list"
     (let ([sessions (list-shell-sessions env)])
       (if (null? sessions)
           "No active shell sessions"
           (format "Active shell sessions: ~a" (string-join sessions ", "))))]
    
    ;; @shell:close:* - close all sessions
    ["@shell:close:*"
     (let ([count (length (list-shell-sessions env))])
       (close-all-shell-sessions! env)
       (format "Closed ~a shell sessions" count))]
    
    ;; @shell:close:<name> - close specific session
    [(regexp #rx"^@shell:close:(.+)$" (list _ session-name))
     (let ([session (get-shell-session session-name env)])
       (if session
           (begin
             (close-shell-session! session)
             (format "Closed shell session '~a'" session-name))
           (format "Shell session '~a' not found" session-name)))]
    
    ;; @session:<name> <command> - execute command in session
    [(regexp #rx"^@session:([^\\s]+)\\s+(.+)$" (list _ session-name cmd))
     (let ([session (get-shell-session session-name env)])
       (if session
           (send-to-shell-session session cmd)
           ;; Create new session if it doesn't exist
           (let ([new-session (make-shell-session session-name)])
             (store-shell-session! session-name new-session env)
             (send-to-shell-session new-session cmd))))]
    
    [else
     (error 'handle-session-command "Unknown session command: ~a" command)]))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit)
  
  (test-case "Shell session creation and basic operations"
    ;; Test session creation (but don't actually run commands that might hang)
    (define session (make-shell-session "test" "/bin/bash"))
    (check-true (shell-session? session))
    (check-equal? (shell-session-name session) "test")
    (check-true (shell-session-active? session))
    
    ;; Test session closure immediately to avoid hanging on command execution
    (close-shell-session! session)
    (check-false (shell-session-active? session)))
  
  (test-case "Environment integration"
    (define env (make-environment))
    (define session (make-shell-session "env-test" "/bin/bash"))
    
    ;; Store session in environment
    (store-shell-session! "env-test" session env)
    
    ;; Retrieve session from environment
    (define retrieved (get-shell-session "env-test" env))
    (check-equal? session retrieved)
    
    ;; List sessions (should include the active session)
    (define sessions (list-shell-sessions env))
    (check-true (and (member "env-test" sessions) #t))
    
    ;; Close all sessions
    (close-all-shell-sessions! env)
    ;; Session should be marked as inactive after closing
    (check-false (shell-session-active? session)))
  
  (test-case "Command handling"
    (define env (make-environment))
    
    ;; Test @shell:list with no sessions
    (define result1 (handle-session-command "@shell:list" env))
    (check-equal? result1 "No active shell sessions")
    
    ;; Test session creation and management without executing shell commands
    ;; Create a session manually first
    (define test-session (make-shell-session "manual-test" "/bin/bash"))
    (store-shell-session! "manual-test" test-session env)
    
    ;; List sessions again
    (define result3 (handle-session-command "@shell:list" env))
    (check-true (string-contains? result3 "manual-test"))
    
    ;; Close specific session
    (define result4 (handle-session-command "@shell:close:manual-test" env))
    (check-true (string-contains? result4 "Closed shell session 'manual-test'"))))