#lang racket

(require racket/sandbox
         racket/path
         racket/contract
         "../logging.rkt")

(provide (contract-out
          [sandbox-enabled? (-> boolean?)]
          [set-sandbox-enabled! (-> boolean? void?)]
          [current-sandbox-root (-> (or/c path-string? #f))]
          [set-sandbox-root! (-> (or/c path-string? #f) void?)]
          [sandboxed-file-exists? (-> path-string? boolean?)]
          [sandboxed-directory-exists? (-> path-string? boolean?)]
          [sandboxed-call-with-input-file (-> path-string? procedure? any)]
          [sandboxed-call-with-output-file (-> path-string? procedure? any)]
          [sandboxed-with-output-to-file (-> path-string? procedure? any)]
          [sandboxed-delete-file (-> path-string? void?)]
          [sandboxed-make-directory (-> path-string? void?)]
          [sandboxed-exec-shell (-> string? string?)]
          [path-within-sandbox? (-> path-string? boolean?)]
          [resolve-sandbox-path (-> path-string? (or/c path? #f))]
          [init-sandbox! (-> (or/c path-string? #f) void?)]))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Sandbox Configuration
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Global sandbox state
(define sandbox-enabled? (make-parameter #f))
(define current-sandbox-root (make-parameter #f))

;; Set sandbox enabled status
(define (set-sandbox-enabled! enabled?)
  (sandbox-enabled? enabled?)
  (log-info "Sandbox ~a" (if enabled? "enabled" "disabled")))

;; Set sandbox root directory
(define (set-sandbox-root! root-path)
  (current-sandbox-root (and root-path (path->complete-path root-path)))
  (when root-path
    (log-info "Sandbox root set to: ~a" (current-sandbox-root))))

;; Initialize sandbox with optional root path
(define (init-sandbox! [root-path #f])
  (when root-path
    (set-sandbox-root! root-path))
  (set-sandbox-enabled! #t))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Path Validation
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Check if a path is within the sandbox
(define (path-within-sandbox? path-str)
  (if (not (sandbox-enabled?))
      #t  ; Allow all paths when sandbox is disabled
      (let ([root (current-sandbox-root)])
        (if (not root)
            #f  ; Deny all paths when sandbox is enabled but no root is set
            (with-handlers ([exn:fail? (λ (e) #f)])
              (let ([resolved-path (resolve-sandbox-path path-str)])
                (if resolved-path
                    (let ([canonical-path (path->complete-path resolved-path)]
                          [canonical-root (path->complete-path root)])
                      (let ([rel-path (find-relative-path canonical-root canonical-path)])
                        (and (path? rel-path)
                             (relative-path? rel-path)
                             (not (string-prefix? (path->string rel-path) "..")))))
                    #f)))))))

;; Resolve a path relative to sandbox root, returning #f if invalid
(define (resolve-sandbox-path path-str)
  (with-handlers ([exn:fail? (λ (e) 
                               (log-warning "Invalid path: ~a (~a)" path-str (exn-message e))
                               #f)])
    (let ([path (string->path path-str)])
      (if (absolute-path? path)
          path
          (let ([root (current-sandbox-root)])
            (if root
                (build-path root path)
                path))))))

;; Validate path and raise error if outside sandbox
(define (validate-sandbox-path path-str operation)
  (unless (path-within-sandbox? path-str)
    (let ([root (current-sandbox-root)])
      (log-error "Sandbox violation: ~a attempted on path outside sandbox: ~a (root: ~a)" 
                 operation path-str (or root "not set"))
      (raise (exn:fail:filesystem
              (format "Access denied: ~a is outside sandbox root ~a" path-str (or root "not set"))
              (current-continuation-marks))))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Sandboxed Filesystem Operations
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Sandboxed file-exists?
(define (sandboxed-file-exists? path-str)
  (if (sandbox-enabled?)
      (begin
        (validate-sandbox-path path-str "file-exists?")
        (let ([resolved (resolve-sandbox-path path-str)])
          (and resolved (file-exists? resolved))))
      (file-exists? path-str)))

;; Sandboxed directory-exists?
(define (sandboxed-directory-exists? path-str)
  (if (sandbox-enabled?)
      (begin
        (validate-sandbox-path path-str "directory-exists?")
        (let ([resolved (resolve-sandbox-path path-str)])
          (and resolved (directory-exists? resolved))))
      (directory-exists? path-str)))

;; Sandboxed call-with-input-file
(define (sandboxed-call-with-input-file path-str proc)
  (if (sandbox-enabled?)
      (begin
        (validate-sandbox-path path-str "call-with-input-file")
        (let ([resolved (resolve-sandbox-path path-str)])
          (if resolved
              (call-with-input-file resolved proc)
              (raise (exn:fail:filesystem 
                      (format "Cannot resolve path: ~a" path-str)
                      (current-continuation-marks))))))
      (call-with-input-file path-str proc)))

;; Sandboxed call-with-output-file  
(define (sandboxed-call-with-output-file path-str proc)
  (if (sandbox-enabled?)
      (begin
        (validate-sandbox-path path-str "call-with-output-file")
        (let ([resolved (resolve-sandbox-path path-str)])
          (if resolved
              (call-with-output-file resolved proc #:exists 'replace)
              (raise (exn:fail:filesystem 
                      (format "Cannot resolve path: ~a" path-str)
                      (current-continuation-marks))))))
      (call-with-output-file path-str proc)))

;; Sandboxed with-output-to-file
(define (sandboxed-with-output-to-file path-str proc)
  (if (sandbox-enabled?)
      (begin
        (validate-sandbox-path path-str "with-output-to-file")
        (let ([resolved (resolve-sandbox-path path-str)])
          (if resolved
              (with-output-to-file resolved proc #:exists 'replace)
              (raise (exn:fail:filesystem 
                      (format "Cannot resolve path: ~a" path-str)
                      (current-continuation-marks))))))
      (with-output-to-file path-str proc #:exists 'replace)))

;; Sandboxed delete-file
(define (sandboxed-delete-file path-str)
  (if (sandbox-enabled?)
      (begin
        (validate-sandbox-path path-str "delete-file")
        (let ([resolved (resolve-sandbox-path path-str)])
          (when resolved
            (delete-file resolved))))
      (delete-file path-str)))

;; Sandboxed make-directory
(define (sandboxed-make-directory path-str)
  (if (sandbox-enabled?)
      (begin
        (validate-sandbox-path path-str "make-directory")
        (let ([resolved (resolve-sandbox-path path-str)])
          (when resolved
            (make-directory resolved))))
      (make-directory path-str)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Sandboxed Shell Command Execution
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; List of dangerous shell commands to block
(define dangerous-commands 
  '("rm" "rmdir" "mv" "cp" "chmod" "chown" "sudo" "su" "passwd" "usermod" 
    "systemctl" "service" "mount" "umount" "fdisk" "mkfs" "dd" "find" "/" 
    "wget" "curl" "nc" "netcat" "ssh" "scp" "rsync" "crontab"))

;; Check if a shell command contains dangerous operations
(define (shell-command-safe? cmd-str)
  (define words (string-split cmd-str))
  (define first-word (if (null? words) "" (car words)))
  (define base-command (last (string-split first-word "/")))
  
  (not (member base-command dangerous-commands)))

;; Sandboxed shell execution
(define (sandboxed-exec-shell cmd-str)
  (if (sandbox-enabled?)
      (begin
        (log-debug "Checking shell command safety: ~a" cmd-str)
        (unless (shell-command-safe? cmd-str)
          (log-error "Dangerous shell command blocked: ~a" cmd-str)
          (raise (exn:fail:filesystem
                  (format "Shell command blocked for security: ~a" cmd-str)
                  (current-continuation-marks))))
        
        ;; For now, just use system directly but log it
        (log-info "Executing sandboxed shell command: ~a" cmd-str)
        (with-output-to-string (λ () (system cmd-str))))
      
      ;; Not sandboxed - use system directly but still check for basic safety
      (begin
        (unless (shell-command-safe? cmd-str)
          (log-warning "Potentially dangerous command executed (sandbox disabled): ~a" cmd-str))
        (with-output-to-string (λ () (system cmd-str))))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Test Module
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit)
  
  (test-case "Sandbox path validation"
    ;; Test with sandbox disabled
    (set-sandbox-enabled! #f)
    (check-true (path-within-sandbox? "/any/path"))
    
    ;; Test with sandbox enabled
    (set-sandbox-enabled! #t)
    (set-sandbox-root! "/tmp/test-sandbox")
    
    (check-true (path-within-sandbox? "safe-file.txt"))
    (check-true (path-within-sandbox? "subdir/file.txt"))
    (check-false (path-within-sandbox? "../outside.txt"))
    (check-false (path-within-sandbox? "/etc/passwd")))
  
  (test-case "Shell command safety"
    (check-true (shell-command-safe? "echo hello"))
    (check-true (shell-command-safe? "ls -la"))
    (check-false (shell-command-safe? "rm -rf /"))
    (check-false (shell-command-safe? "sudo something"))
    (check-false (shell-command-safe? "/usr/bin/rm file.txt"))))