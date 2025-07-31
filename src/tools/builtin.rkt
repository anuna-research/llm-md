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

;; @function{register-builtin-tools!}
;; @description{Register all built-in tools with the registry}
;; @returns{void?} Registers file, search, shell, extract, and diagnostics tools
;; @example{(register-builtin-tools!)}
;; @note{Must be called during system initialization}
(define (register-builtin-tools!)

  ;; File operations
  (register-tool! "file"
                  (hash 'read
                        file-read-operation
                        'write
                        file-write-operation
                        'list
                        file-list-operation
                        'exists
                        file-exists-operation
                        'copy
                        file-copy-operation
                        'delete
                        file-delete-operation)
                  #:version "1.0.0")

  ;; Search operations
  (register-tool! "search"
                  (hash 'text search-text-operation 'function search-function-operation)
                  #:version "1.0.0")

  ;; Shell operations
  (register-tool! "shell"
                  (hash 'exec shell-exec-operation 'which shell-which-operation)
                  #:version "1.0.0")

  ;; Extract operations
  (register-tool! "extract"
                  (hash 'field extract-field-operation 'item extract-item-operation)
                  #:version "1.0.0")

  ;; Diagnostics operations
  (register-tool! "diagnostics"
                  (hash 'info
                        diagnostics-info-operation
                        'env
                        diagnostics-env-operation
                        'version
                        diagnostics-version-operation)
                  #:version "1.0.0")

  (log-info "Registered built-in tools: file, search, shell, extract, diagnostics"))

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
    (check-true (tool-exists? "diagnostics"))))
