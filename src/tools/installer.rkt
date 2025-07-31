#lang racket

;; Tool Installation and Package Management
;; Implements downloading and installing tools from Git repositories and URLs

(require racket/contract
         racket/system
         racket/file
         racket/path
         racket/string
         racket/port
         json
         "toml-parser.rkt"
         "registry.rkt"
         "permissions.rkt"
         "../logging.rkt"
         "../interpreter/environment.rkt"
         "../interpreter/types.rkt")

(provide (contract-out
  [install-tool-from-url (-> string? environment? (or/c string? exn:fail?))]
  [install-tool-from-git (-> string? environment? (or/c string? exn:fail?))]
  [install-tool-from-file (-> path-string? environment? (or/c string? exn:fail?))]
  [uninstall-tool (-> string? environment? boolean?)]
  [list-installed-tools (-> environment? (listof hash?))]
  [update-tool (-> string? environment? (or/c string? exn:fail?))]
  [get-tool-installation-path (-> string? path-string?)]
  [get-user-tools-directory (-> path-string?)]
  [get-project-tools-directory (-> path-string?)]
  [get-scope-directory (-> symbol? path-string?)]))

;; Tool installation directory paths
(define (get-user-tools-directory)
  "Get the user-local tools directory"
  (build-path (find-system-path 'home-dir) ".llm-md" "tools"))

(define (get-project-tools-directory)
  "Get the project-local tools directory"
  (build-path (current-directory) ".llm-md" "tools"))

(define (get-system-tools-directory)
  "Get the system-global tools directory"
  (build-path "/usr" "local" "llm-md" "tools"))

(define (get-tool-installation-path tool-name)
  "Get the installation path for a tool, checking scopes in order"
  (define project-path (build-path (get-project-tools-directory) tool-name))
  (define user-path (build-path (get-user-tools-directory) tool-name))
  (define system-path (build-path (get-system-tools-directory) tool-name))
  
  (cond
    [(directory-exists? project-path) project-path]
    [(directory-exists? user-path) user-path]
    [(directory-exists? system-path) system-path]
    [else user-path])) ; Default to user scope

;; Tool installation scope selection
(define (get-installation-scope env flags)
  "Determine installation scope from flags and environment"
  (cond
    [(hash-ref flags 'global #f) 'system]
    [(hash-ref flags 'project #f) 'project]
    [else 'user]))

(define (get-scope-directory scope)
  "Get directory path for installation scope"
  (case scope
    [(system) (get-system-tools-directory)]
    [(project) (get-project-tools-directory)]
    [(user) (get-user-tools-directory)]))

;; Git operations
(define (clone-git-repository url target-dir)
  "Clone a Git repository to target directory"
  (log-info "Cloning Git repository from ~a to ~a" url target-dir)
  
  (unless (directory-exists? (path-only target-dir))
    (make-directory* (path-only target-dir)))
  
  (define command (format "git clone ~a ~a" url target-dir))
  (define-values (stdout stdin pid stderr control)
    (subprocess #f #f #f "/bin/sh" "-c" command))
  
  (close-output-port stdin)
  (define output (port->string stdout))
  (define error-output (port->string stderr))
  (define exit-code (subprocess-wait pid))
  
  (if (= exit-code 0)
      output
      (error 'clone-git-repository "Git clone failed: ~a" error-output)))

(define (update-git-repository repo-dir)
  "Update a Git repository (git pull)"
  (log-info "Updating Git repository at ~a" repo-dir)
  
  (define command "git pull")
  (define-values (stdout stdin pid stderr control)
    (subprocess #f #f #f "/bin/sh" "-c" command))
  
  (close-output-port stdin)
  (define output (port->string stdout))
  (define error-output (port->string stderr))
  (define exit-code (subprocess-wait pid))
  
  (if (= exit-code 0)
      output
      (error 'update-git-repository "Git pull failed: ~a" error-output)))

;; HTTP download operations
(define (download-file url target-path)
  "Download a file from URL to target path"
  (log-info "Downloading ~a to ~a" url target-path)
  
  (unless (directory-exists? (path-only target-path))
    (make-directory* (path-only target-path)))
  
  (define command (format "curl -L -o ~a ~a" target-path url))
  (define-values (stdout stdin pid stderr control)
    (subprocess #f #f #f "/bin/sh" "-c" command))
  
  (close-output-port stdin)
  (define output (port->string stdout))
  (define error-output (port->string stderr))
  (define exit-code (subprocess-wait pid))
  
  (if (= exit-code 0)
      target-path
      (error 'download-file "Download failed: ~a" error-output)))

;; Tool manifest parsing
(define (parse-tool-manifest manifest-path)
  "Parse tool manifest (tool.json or tool.toml)"
  (define file-ext (path-get-extension manifest-path))
  (cond
    [(string=? (bytes->string/utf-8 file-ext) ".json")
     (call-with-input-file manifest-path
       (lambda (port) (read-json port)))]
    [(string=? (bytes->string/utf-8 file-ext) ".toml")
     (parse-toml-file manifest-path)]
    [else
     (error 'parse-tool-manifest "Unsupported manifest format: ~a" file-ext)]))

(define (find-tool-manifest tool-dir)
  "Find tool manifest file in tool directory"
  (define json-manifest (build-path tool-dir "tool.json"))
  (define toml-manifest (build-path tool-dir "tool.toml"))
  
  (cond
    [(file-exists? json-manifest) json-manifest]
    [(file-exists? toml-manifest) toml-manifest]
    [else #f]))

;; Tool validation
(define (validate-tool-manifest manifest)
  "Validate tool manifest structure"
  (define required-fields '(name version description operations))
  (for ([field required-fields])
    (unless (hash-has-key? manifest field)
      (error 'validate-tool-manifest "Missing required field: ~a" field)))
  
  ;; Validate version format (simplified semantic versioning)
  (define version (hash-ref manifest 'version))
  (unless (regexp-match #rx"^[0-9]+\\.[0-9]+\\.[0-9]+.*$" version)
    (error 'validate-tool-manifest "Invalid version format: ~a" version))
  
  #t)

(define (validate-tool-security manifest)
  "Validate tool security and effects"
  (define effects (hash-ref manifest 'effects '()))
  (for ([effect effects])
    (unless (tool-effect? effect)
      (error 'validate-tool-security "Invalid tool effect: ~a" effect)))
  
  #t)

;; Installation functions
(define (install-tool-from-git url env)
  "Install a tool from a Git repository"
  (with-handlers ([exn:fail? (λ (e) e)])
    (define url-parts (string-split url "/"))
    (define repo-name (path-replace-extension (last url-parts) ""))
    (define scope (get-installation-scope env (hash)))
    (define target-dir (build-path (get-scope-directory scope) repo-name))
    
    (when (directory-exists? target-dir)
      (error 'install-tool-from-git "Tool already installed: ~a" repo-name))
    
    ;; Clone repository
    (clone-git-repository url (path->string target-dir))
    
    ;; Find and parse manifest
    (define manifest-path (find-tool-manifest target-dir))
    (unless manifest-path
      (error 'install-tool-from-git "No tool manifest found in repository"))
    
    (define manifest (parse-tool-manifest manifest-path))
    (validate-tool-manifest manifest)
    (validate-tool-security manifest)
    
    ;; Register tool
    (define tool-name (hash-ref manifest 'name))
    (install-tool-from-manifest tool-name manifest target-dir env)
    
    (log-info "Successfully installed tool ~a from ~a" tool-name url)
    (format "Tool ~a installed successfully" tool-name)))

(define (install-tool-from-url url env)
  "Install a tool from a downloadable URL (archive, etc.)"
  (with-handlers ([exn:fail? (λ (e) e)])
    (define scope (get-installation-scope env (hash)))
    (define temp-file (make-temporary-file "llm-md-tool-~a" ".download"))
    
    ;; Download file
    (download-file url (path->string temp-file))
    
    ;; Extract if it's an archive (simplified - assumes tar.gz)
    (define extract-dir (make-temporary-file "llm-md-extract-~a" 'directory))
    (define command (format "tar -xzf ~a -C ~a" temp-file extract-dir))
    (system command)
    
    ;; Find manifest in extracted directory
    (define subdirs (directory-list extract-dir))
    (define tool-dir (if (= (length subdirs) 1)
                         (build-path extract-dir (first subdirs))
                         extract-dir))
    
    (define manifest-path (find-tool-manifest tool-dir))
    (unless manifest-path
      (error 'install-tool-from-url "No tool manifest found in download"))
    
    (define manifest (parse-tool-manifest manifest-path))
    (validate-tool-manifest manifest)
    (validate-tool-security manifest)
    
    ;; Move to final location
    (define tool-name (hash-ref manifest 'name))
    (define final-dir (build-path (get-scope-directory scope) tool-name))
    (copy-directory/files tool-dir final-dir)
    
    ;; Register tool
    (install-tool-from-manifest tool-name manifest final-dir env)
    
    ;; Cleanup
    (delete-file temp-file)
    (delete-directory/files extract-dir)
    
    (log-info "Successfully installed tool ~a from ~a" tool-name url)
    (format "Tool ~a installed successfully" tool-name)))

(define (install-tool-from-file file-path env)
  "Install a tool from a local file path"
  (with-handlers ([exn:fail? (λ (e) e)])
    (unless (directory-exists? file-path)
      (error 'install-tool-from-file "Directory does not exist: ~a" file-path))
    
    (define manifest-path (find-tool-manifest file-path))
    (unless manifest-path
      (error 'install-tool-from-file "No tool manifest found in directory"))
    
    (define manifest (parse-tool-manifest manifest-path))
    (validate-tool-manifest manifest)
    (validate-tool-security manifest)
    
    ;; Copy to installation directory
    (define tool-name (hash-ref manifest 'name))
    (define scope (get-installation-scope env (hash)))
    (define target-dir (build-path (get-scope-directory scope) tool-name))
    
    (when (directory-exists? target-dir)
      (error 'install-tool-from-file "Tool already installed: ~a" tool-name))
    
    (copy-directory/files file-path target-dir)
    
    ;; Register tool
    (install-tool-from-manifest tool-name manifest target-dir env)
    
    (log-info "Successfully installed tool ~a from ~a" tool-name file-path)
    (format "Tool ~a installed successfully" tool-name)))

(define (install-tool-from-manifest tool-name manifest tool-dir env)
  "Register an installed tool from its manifest"
  (define operations (hash-ref manifest 'operations (hash)))
  (define effects (hash-ref manifest 'effects '()))
  (define safe-mode-compatible (hash-ref manifest 'safe-mode-compatible #t))
  (define version (hash-ref manifest 'version "1.0.0"))
  
  ;; Create operation wrappers
  (define operation-hash (make-hash))
  (for ([(op-name op-config) (in-hash operations)])
    (define wrapper (create-installed-tool-wrapper tool-dir op-config))
    (hash-set! operation-hash op-name wrapper))
  
  ;; Register with tools system
  (register-tool! tool-name operation-hash #:version version)
  (set-tool-effects! tool-name effects)
  (mark-tool-safe-mode-compatible! tool-name safe-mode-compatible)
  
  ;; Store installation metadata
  (define install-metadata (hash 'name tool-name
                                 'version version
                                 'install-path (path->string tool-dir)
                                 'install-time (current-seconds)
                                 'manifest manifest))
  (store-installation-metadata tool-name install-metadata env))

(define (create-installed-tool-wrapper tool-dir operation-config)
  "Create a wrapper function for an installed tool operation"
  (lambda (args flags env)
    (define command (hash-ref operation-config 'command))
    (define script-path (build-path tool-dir command))
    
    (unless (file-exists? script-path)
      (error 'installed-tool-operation "Script not found: ~a" script-path))
    
    ;; Make script executable
    (file-or-directory-permissions script-path #o755)
    
    ;; Execute script with arguments
    (define cmd-args (cons (path->string script-path) args))
    (define cmd-line (string-join cmd-args " "))
    
    (log-debug "Executing installed tool command: ~a" cmd-line)
    
    (define-values (stdout stdin pid stderr control)
      (apply subprocess #f #f #f cmd-args))
    
    (close-output-port stdin)
    (define output (port->string stdout))
    (define error-output (port->string stderr))
    (define exit-code (subprocess-wait pid))
    
    (if (= exit-code 0)
        (string-trim output)
        (error 'installed-tool-operation "Command failed: ~a" error-output))))

;; Installation metadata management
(define (get-installation-metadata-file env)
  "Get the path to the installation metadata file"
  (build-path (get-user-tools-directory) "installed.json"))

(define (load-installation-metadata env)
  "Load installation metadata from file"
  (define metadata-file (get-installation-metadata-file env))
  (if (file-exists? metadata-file)
      (call-with-input-file metadata-file read-json)
      (hash)))

(define (store-installation-metadata tool-name metadata env)
  "Store installation metadata to file"
  (define metadata-file (get-installation-metadata-file env))
  (define all-metadata (load-installation-metadata env))
  (define updated-metadata (hash-set all-metadata tool-name metadata))
  
  (unless (directory-exists? (path-only metadata-file))
    (make-directory* (path-only metadata-file)))
  
  (call-with-output-file metadata-file
    (lambda (port) (write-json updated-metadata port))
    #:exists 'replace))

;; Tool management operations
(define (uninstall-tool tool-name env)
  "Uninstall a tool"
  (define metadata (load-installation-metadata env))
  (define tool-metadata (hash-ref metadata tool-name #f))
  
  (if tool-metadata
      (let ([install-path (hash-ref tool-metadata 'install-path)])
        
        ;; Remove tool directory
        (when (directory-exists? install-path)
          (delete-directory/files install-path))
        
        ;; Remove from registry
        (unregister-tool! tool-name)
        
        ;; Remove from metadata
        (let ([updated-metadata (hash-remove metadata tool-name)])
          (store-installation-metadata "temp" updated-metadata env)) ; This will overwrite the whole file
        
        (log-info "Successfully uninstalled tool: ~a" tool-name)
        #t)
      (begin
        (log-warning "Tool not found in installation metadata: ~a" tool-name)
        #f)))

(define (list-installed-tools env)
  "List all installed tools"
  (define metadata (load-installation-metadata env))
  (for/list ([(tool-name tool-info) (in-hash metadata)])
    (hash 'name tool-name
          'version (hash-ref tool-info 'version "unknown")
          'install-path (hash-ref tool-info 'install-path "unknown")
          'install-time (hash-ref tool-info 'install-time 0))))

(define (update-tool tool-name env)
  "Update an installed tool (only works for Git-based tools)"
  (with-handlers ([exn:fail? (λ (e) e)])
    (define metadata (load-installation-metadata env))
    (define tool-metadata (hash-ref metadata tool-name #f))
    
    (unless tool-metadata
      (error 'update-tool "Tool not found: ~a" tool-name))
    
    (define install-path (hash-ref tool-metadata 'install-path))
    (unless (directory-exists? (build-path install-path ".git"))
      (error 'update-tool "Tool is not a Git repository, cannot update: ~a" tool-name))
    
    ;; Update repository
    (parameterize ([current-directory install-path])
      (update-git-repository install-path))
    
    ;; Re-parse and re-register
    (define manifest-path (find-tool-manifest install-path))
    (when manifest-path
      (define manifest (parse-tool-manifest manifest-path))
      (validate-tool-manifest manifest)
      (validate-tool-security manifest)
      
      ;; Update registration
      (install-tool-from-manifest tool-name manifest install-path env))
    
    (log-info "Successfully updated tool: ~a" tool-name)
    (format "Tool ~a updated successfully" tool-name)))

(module+ test
  (require rackunit)
  
  (test-case "Installation path resolution"
    (define user-dir (get-user-tools-directory))
    (check-true (path? user-dir))
    (check-true (path-string? (path->string user-dir))))
  
  (test-case "Scope directory selection"
    (check-equal? (get-scope-directory 'user) (get-user-tools-directory))
    (check-equal? (get-scope-directory 'project) (get-project-tools-directory)))
  
  (test-case "Manifest validation"
    (define valid-manifest (hash 'name "test-tool"
                                'version "1.0.0"
                                'description "Test tool"
                                'operations (hash)))
    (check-true (validate-tool-manifest valid-manifest))
    
    (define invalid-manifest (hash 'name "test-tool"))
    (check-exn exn:fail? (lambda () (validate-tool-manifest invalid-manifest))))
  
  (test-case "Installation metadata management"
    (define test-env (make-environment))
    (define test-metadata (hash 'name "test-tool"
                               'version "1.0.0"
                               'install-path "/test/path"))
    
    ;; This test would need temporary file handling
    (check-true (hash? (load-installation-metadata test-env)))))
