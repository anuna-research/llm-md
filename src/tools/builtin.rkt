#lang racket

#|
 @title{Built-in Tools}
 @author{LLM-MD Development Team}
 @date{2025-01-31}

 This module provides built-in tools for file operations, search functionality,
 shell command execution, data extraction, and system diagnostics.
|#

(provide (contract-out [register-builtin-tools! (-> void?)]))

(require racket/contract
         racket/file
         racket/system
         racket/string
         racket/logging
         racket/pretty
         racket/path
         json
         "registry.rkt"
         "permissions.rkt"
         "planner.rkt"
         "http-client.rkt"
         "installer.rkt"
         "prompt.rkt"
         "../parser/ast.rkt")

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; File Operations Tool
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{file-read-operation}
;; @description{Read the contents of a file}
;; @param[path]{string?} Path to the file to read
;; @returns{string?} Contents of the file
;; @example{(file-read-operation "config.json")}
(define (file-read-operation path)
  (if (file-exists? path)
      (file->string path)
      (error 'file-read "File not found: ~a" path)))

(define (file-write-operation path content)
  "Write content to a file."
  (display-to-file content path #:exists 'replace)
  #t)

(define (file-list-operation dir-path)
  "List files in a directory."
  (if (directory-exists? dir-path)
      (map path->string (directory-list dir-path))
      (error 'file-list "Directory not found: ~a" dir-path)))

(define (file-exists-operation path)
  "Check if a file exists."
  (file-exists? path))

(define (file-copy-operation src dest)
  "Copy a file from source to destination."
  (copy-file src dest #t)
  #t)

(define (file-delete-operation path)
  "Delete a file."
  (if (file-exists? path)
      (begin
        (delete-file path)
        #t)
      #f))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Search Tool
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (search-text-operation pattern #:dir [dir "."] #:type [type ""])
  "Search for text patterns in files."
  (define files (find-files-to-search dir type))
  (define results '())

  (for ([file files])
    (when (file-exists? file)
      (with-handlers ([exn:fail? (lambda (e) (void))]) ; Skip files we can't read
        (define lines (file->lines file))
        (for ([line lines]
              [line-num (in-naturals 1)])
          (when (regexp-match pattern line)
            (set! results (cons (hash 'file file 'line line-num 'text line) results)))))))

  (reverse results))

(define (search-function-operation name #:dir [dir "."] #:type [type "rkt"])
  "Search for function definitions."
  (define pattern (format "\\(define.*~a" name))
  (search-text-operation pattern #:dir dir #:type type))

(define (find-files-to-search dir type)
  "Find files to search based on directory and type filter."
  (define (file-matches-type? file)
    (or (string=? type "") (string-suffix? file (format ".~a" type))))

  (if (directory-exists? dir)
      (filter file-matches-type? (map path->string (find-files (lambda (path) #t) dir)))
      '()))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Shell Tool
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (shell-exec-operation command)
  "Execute a shell command and return output."
  (define-values (process stdout stdin stderr) (subprocess #f #f #f "/bin/sh" "-c" command))

  (close-output-port stdin)
  (define output (port->string stdout))
  (define error-output (port->string stderr))
  (subprocess-wait process)
  (define exit-code (subprocess-status process))

  (close-input-port stdout)
  (close-input-port stderr)

  (if (= exit-code 0)
      output
      (error 'shell-exec "Command failed (exit ~a): ~a" exit-code error-output)))

(define (shell-which-operation command)
  "Find the path to a command."
  (with-handlers ([exn:fail? (lambda (e) #f)])
    (string-trim (shell-exec-operation (format "which ~a" command)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Extract Tool
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (extract-field-operation data field)
  "Extract a field from structured data."
  (cond
    [(list? data) (map (lambda (item) (extract-field-from-item item field)) data)]
    [(hash? data) (hash-ref data (string->symbol field) #f)]
    [(string? data)
     (with-handlers ([exn:fail? (lambda (e) data)])
       (define parsed (string->jsexpr data))
       (extract-field-operation parsed field))]
    [else #f]))

(define (extract-field-from-item item field)
  "Extract a field from a single data item."
  (cond
    [(hash? item) (hash-ref item (string->symbol field) #f)]
    [(string? item) item] ; If it's just a string, return it
    [else (format "~a" item)]))

(define (extract-item-operation data index)
  "Extract an item at a specific index from a list."
  (if (list? data)
      (let ([idx (if (string? index)
                     (string->number index)
                     index)])
        (if (and idx (>= idx 0) (< idx (length data)))
            (list-ref data idx)
            #f))
      data))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Diagnostics Tool
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (diagnostics-info-operation)
  "Get system diagnostics information."
  (hash 'platform
        (system-type)
        'racket-version
        (version)
        'current-directory
        (current-directory)
        'memory-usage
        "unknown" ; Would need platform-specific code
        'timestamp
        (current-seconds)))

(define (diagnostics-env-operation)
  "Get environment variables."
  (define env-vars (current-environment-variables))
  (for/hash ([var env-vars])
    (values (bytes->string/utf-8 (car var)) (bytes->string/utf-8 (cdr var)))))

(define (diagnostics-version-operation)
  "Get version information."
  (hash 'racket (version) 'llm-md "1.0.0")) ; Would be read from info.rkt in real implementation

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tool Registration
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tool Wrapper Functions for New Signature
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; File operation wrappers
(define (file-read-wrapper args flags env)
  (unless (>= (length args) 1)
    (error 'file-read "Missing path argument"))
  (file-read-operation (first args)))

(define (file-write-wrapper args flags env)
  (unless (>= (length args) 2)
    (error 'file-write "Missing path and content arguments"))
  (file-write-operation (first args) (second args)))

(define (file-list-wrapper args flags env)
  (unless (>= (length args) 1)
    (error 'file-list "Missing directory argument"))
  (string-join (file-list-operation (first args)) "\n"))

(define (file-exists-wrapper args flags env)
  (unless (>= (length args) 1)
    (error 'file-exists "Missing path argument"))
  (file-exists-operation (first args)))

(define (file-copy-wrapper args flags env)
  (unless (>= (length args) 2)
    (error 'file-copy "Missing source and destination arguments"))
  (file-copy-operation (first args) (second args)))

(define (file-delete-wrapper args flags env)
  (unless (>= (length args) 1)
    (error 'file-delete "Missing path argument"))
  (file-delete-operation (first args)))

;; Shell operation wrappers
(define (shell-exec-wrapper args flags env)
  (unless (>= (length args) 1)
    (error 'shell-exec "Missing command"))
  (shell-exec-operation (first args)))

(define (shell-which-wrapper args flags env)
  (unless (>= (length args) 1)
    (error 'shell-which "Missing command"))
  (or (shell-which-operation (first args)) "not found"))

;; Extract operation wrappers
(define (extract-field-wrapper args flags env)
  (unless (>= (length args) 2)
    (error 'extract-field "Missing data and field arguments"))
  (extract-field-operation (first args) (second args)))

(define (extract-item-wrapper args flags env)
  (unless (>= (length args) 2)
    (error 'extract-item "Missing data and index arguments"))
  (extract-item-operation (first args) (string->number (second args))))

;; Search operation wrappers
(define (search-text-wrapper args flags env)
  (unless (>= (length args) 1)
    (error 'search-text "Missing search term"))
  (string-join (search-text-operation (first args)) "\n"))

(define (search-function-wrapper args flags env)
  (unless (>= (length args) 1)
    (error 'search-function "Missing function name"))
  (string-join (search-function-operation (first args)) "\n"))

;; Diagnostics operation wrappers
(define (diagnostics-info-wrapper args flags env)
  (diagnostics-info-operation))

(define (diagnostics-env-wrapper args flags env)
  (diagnostics-env-operation))

(define (diagnostics-version-wrapper args flags env)
  (diagnostics-version-operation))

;; Tool installation operation wrappers
(define (install-tool-wrapper args flags env)
  "Install a tool from URL, Git, or file"
  (unless (>= (length args) 1)
    (error 'install-tool "Missing tool source argument"))
  (define source (first args))

  (cond
    [(string-prefix? source "http://") (install-tool-from-url source env)]
    [(string-prefix? source "https://")
     (if (string-contains? source ".git")
         (install-tool-from-git source env)
         (install-tool-from-url source env))]
    [(string-prefix? source "file://") (install-tool-from-file (substring source 7) env)]
    [(directory-exists? source) (install-tool-from-file source env)]
    [else (error 'install-tool "Unsupported tool source: ~a" source)]))

(define (uninstall-tool-wrapper args flags env)
  "Uninstall a tool"
  (unless (>= (length args) 1)
    (error 'uninstall-tool "Missing tool name argument"))
  (define tool-name (first args))
  (if (uninstall-tool tool-name env)
      (format "Tool ~a uninstalled successfully" tool-name)
      (format "Tool ~a not found" tool-name)))

(define (list-installed-tools-wrapper args flags env)
  "List installed tools"
  (define tools (list-installed-tools env))
  (if (null? tools)
      "No tools installed"
      (string-join (for/list ([tool tools])
                     (format "~a@~a (~a)"
                             (hash-ref tool 'name)
                             (hash-ref tool 'version)
                             (hash-ref tool 'install-path)))
                   "\n")))

(define (update-tool-wrapper args flags env)
  "Update an installed tool"
  (unless (>= (length args) 1)
    (error 'update-tool "Missing tool name argument"))
  (define tool-name (first args))
  (update-tool tool-name env))

;; Prompt operation wrappers
(define (prompt-text-wrapper args flags env)
  (unless (>= (length args) 1)
    (error 'prompt-text "Missing prompt message"))
  (define prompt-msg (substitute-variables (first args) env))
  (define timeout (hash-ref flags 'timeout 300))
  (define pattern (hash-ref flags 'pattern #f))
  (prompt-for-text prompt-msg #:timeout timeout #:pattern pattern))

(define (prompt-confirm-wrapper args flags env)
  (unless (>= (length args) 1)
    (error 'prompt-confirm "Missing prompt message"))
  (define prompt-msg (substitute-variables (first args) env))
  (define timeout (hash-ref flags 'timeout 300))
  (prompt-for-confirmation prompt-msg #:timeout timeout))

(define (prompt-choice-wrapper args flags env)
  (unless (>= (length args) 1)
    (error 'prompt-choice "Missing prompt message"))
  (unless (hash-has-key? flags 'options)
    (error 'prompt-choice "Missing --options flag"))
  (define prompt-msg (substitute-variables (first args) env))
  (define options (hash-ref flags 'options))
  (define timeout (hash-ref flags 'timeout 300))
  (prompt-for-choice prompt-msg options #:timeout timeout))

(define (prompt-multiline-wrapper args flags env)
  (unless (>= (length args) 1)
    (error 'prompt-multiline "Missing prompt message"))
  (define prompt-msg (substitute-variables (first args) env))
  (define timeout (hash-ref flags 'timeout 300))
  (prompt-for-multiline prompt-msg #:timeout timeout))

(define (prompt-file-wrapper args flags env)
  (unless (>= (length args) 1)
    (error 'prompt-file "Missing prompt message"))
  (define prompt-msg (substitute-variables (first args) env))
  (define timeout (hash-ref flags 'timeout 300))
  (define must-exist? (hash-ref flags 'must-exist #t))
  (prompt-for-file prompt-msg #:timeout timeout #:must-exist? must-exist?))

;; @function{register-builtin-tools!}
;; @description{Register all built-in tools with the registry}
;; @returns{void?} Registers file, search, shell, extract, and diagnostics tools
;; @example{(register-builtin-tools!)}
;; @note{Must be called during system initialization}
(define (register-builtin-tools!)

  ;; File operations
  (register-tool! "file"
                  (hash 'read
                        file-read-wrapper
                        'write
                        file-write-wrapper
                        'list
                        file-list-wrapper
                        'exists
                        file-exists-wrapper
                        'copy
                        file-copy-wrapper
                        'delete
                        file-delete-wrapper)
                  #:version "1.0.0")

  ;; Register file tool effects
  (set-tool-effects! "file" '(read-fs write-fs delete-fs))
  (mark-tool-safe-mode-compatible! "file" #f) ; File operations not safe in restricted mode

  ;; Search operations
  (register-tool! "search"
                  (hash 'text search-text-wrapper 'function search-function-wrapper)
                  #:version "1.0.0")

  ;; Register search tool effects
  (set-tool-effects! "search" '(read-fs))
  (mark-tool-safe-mode-compatible! "search" #t) ; Search is safe

  ;; Shell operations
  (register-tool! "shell"
                  (hash 'exec shell-exec-wrapper 'which shell-which-wrapper)
                  #:version "1.0.0")

  ;; Register shell tool effects
  (set-tool-effects! "shell" '(exec-shell process-spawn env-read))
  (mark-tool-safe-mode-compatible! "shell" #f) ; Shell is not safe

  ;; Extract operations
  (register-tool! "extract"
                  (hash 'field extract-field-wrapper 'item extract-item-wrapper)
                  #:version "1.0.0")

  ;; Register extract tool effects (pure data operations)
  (set-tool-effects! "extract" '())
  (mark-tool-safe-mode-compatible! "extract" #t) ; Extract is safe

  ;; Diagnostics operations
  (register-tool! "diagnostics"
                  (hash 'info
                        diagnostics-info-wrapper
                        'env
                        diagnostics-env-wrapper
                        'version
                        diagnostics-version-wrapper)
                  #:version "1.0.0")

  ;; Register diagnostics tool effects
  (set-tool-effects! "diagnostics" '(env-read))
  (mark-tool-safe-mode-compatible! "diagnostics" #t) ; Diagnostics is safe

  ;; Planner operations
  (register-tool! "planner"
                  (hash 'create
                        planner-create-wrapper
                        'solve
                        planner-solve-wrapper
                        'validate
                        planner-validate-wrapper)
                  #:version "1.0.0")

  ;; Register planner tool effects (read-fs for domain/problem files)
  (set-tool-effects! "planner" '(read-fs))
  (mark-tool-safe-mode-compatible! "planner" #t) ; Planning is safe

  ;; Prompt operations
  (register-tool! "prompt"
                  (hash 'text prompt-text-wrapper
                        'confirm prompt-confirm-wrapper
                        'choice prompt-choice-wrapper
                        'multiline prompt-multiline-wrapper
                        'file prompt-file-wrapper)
                  #:version "1.0.0")

  ;; Register prompt tool effects and metadata
  (set-tool-effects! "prompt" '(interact-user))
  (mark-tool-safe-mode-compatible! "prompt" #f) ; User interaction not safe in restricted mode

  (log-info "Registered built-in tools: file, search, shell, extract, diagnostics, planner, prompt"))
;; HTTP operations
(register-tool! "http"
                (hash 'get
                      http-get-wrapper
                      'post
                      http-post-wrapper
                      'put
                      http-put-wrapper
                      'delete
                      http-delete-wrapper
                      'fetch
                      fetch-webpage-wrapper)
                #:version "1.0.0")

;; Register HTTP tool effects
(set-tool-effects! "http" '(net-out net-in))
(mark-tool-safe-mode-compatible! "http" #f) ; HTTP is not safe

;; Tool installation operations
(register-tool! "pkg"
                (hash 'install
                      install-tool-wrapper
                      'uninstall
                      uninstall-tool-wrapper
                      'list
                      list-installed-tools-wrapper
                      'update
                      update-tool-wrapper)
                #:version "1.0.0")

;; Register package management effects
(set-tool-effects! "pkg" '(read-fs write-fs net-out exec-shell))
(mark-tool-safe-mode-compatible! "pkg" #f) ; Package management is not safe

(log-info "Registered built-in tools: file, search, shell, extract, diagnostics, planner, prompt, http, pkg")

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit
           racket/file)

  (test-case "File operations"
    (define test-file "test-file.txt")
    (define test-content "Hello, World!")

    ;; Clean up any existing test file
    (when (file-exists? test-file)
      (delete-file test-file))

    ;; Test file operations
    (check-false (file-exists-operation test-file))
    (check-true (file-write-operation test-file test-content))
    (check-true (file-exists-operation test-file))
    (check-equal? (file-read-operation test-file) test-content)
    (check-true (file-delete-operation test-file))
    (check-false (file-exists-operation test-file)))

  (test-case "Extract operations"
    (define test-data (list (hash 'name "Alice" 'age 30) (hash 'name "Bob" 'age 25)))

    (check-equal? (extract-field-operation test-data "name") '("Alice" "Bob"))
    (check-equal? (extract-item-operation test-data 0) (hash 'name "Alice" 'age 30)))

  (test-case "Shell operations"
    (check-true (string? (shell-exec-operation "echo hello")))
    (check-true (string-contains? (shell-exec-operation "echo hello") "hello")))

  (test-case "Diagnostics operations"
    (define info (diagnostics-info-operation))
    (check-true (hash? info))
    (check-true (hash-has-key? info 'platform))
    (check-true (hash-has-key? info 'racket-version)))

  (test-case "Tool registration"
    (register-builtin-tools!)
    (check-true (tool-exists? "file"))
    (check-true (tool-exists? "search"))
    (check-true (tool-exists? "shell"))
    (check-true (tool-exists? "extract"))
    (check-true (tool-exists? "diagnostics"))
    (check-true (tool-exists? "planner"))
    (check-true (tool-exists? "prompt"))))
