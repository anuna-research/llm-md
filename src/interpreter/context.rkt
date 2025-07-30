#lang racket

(require racket/contract
         racket/exn
         "types.rkt"
         "environment.rkt"
         "utils.rkt"
         "../logging.rkt")

(provide (contract-out [make-execution-context
                        (->* (string?) ((or/c execution-context? #f)) execution-context?)]
                       [current-execution-context (parameter/c (or/c execution-context? #f))]
                       [with-new-context (-> string? (-> any) any)]
                       [handle-create-context-command (-> path-string? string?)]))

;; Parameter for Current Execution Context
(define current-execution-context (make-parameter #f))

;; @function make-execution-context
;; @description Creates a new execution context
;; @param agent-id The current agent identifier
;; @param parent Optional parent context
;; @return A new execution context
(define (make-execution-context agent-id [parent #f])
  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Failed to create execution context: ~a" (exn-message e))
                               (raise e))])
    (unless (string? agent-id)
      (log-error "Invalid agent ID type: ~v" agent-id)
      (error 'make-execution-context "Agent ID must be a string: ~v" agent-id))

    (log-debug "Creating execution context for agent: ~a" agent-id)
    (when parent
      (log-debug "With parent context from agent: ~a" (execution-context-current-agent parent)))

    (execution-context agent-id
                       'sequential
                       parent
                       (make-environment (and parent (execution-context-variables parent))))))

;; @function with-new-context
;; @description Executes a thunk with a new execution context
;; @param agent-id The agent identifier for the new context
;; @param thunk The function to execute in the new context
;; @return The result of the thunk
(define (with-new-context agent-id thunk)
  (with-handlers ([exn:fail?
                   (λ (e)
                     (log-error "Error in execution context for ~a: ~a" agent-id (exn-message e))
                     (raise e))])
    (unless (string? agent-id)
      (log-error "Invalid agent ID type: ~v" agent-id)
      (error 'with-new-context "Agent ID must be a string: ~v" agent-id))

    (log-debug "Creating new execution context for agent: ~a" agent-id)
    (define parent-context (current-execution-context))
    (when parent-context
      (log-debug "Nesting under parent context: ~a" (execution-context-current-agent parent-context)))

    (parameterize ([current-execution-context (make-execution-context agent-id parent-context)])
      (log-debug "Executing in context of agent: ~a" agent-id)
      (begin0 (thunk)
        (log-debug "Completed execution in context: ~a" agent-id)))))

;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return string - context message content
(define (handle-create-context-command dir-path)
  (with-handlers
      ([exn:fail?
        (λ (e)
          (log-error "Failed to create context from directory ~a: ~a" dir-path (exn->string e))
          (format "### error >>> \nFailed to create context: ~a\n" (exn->string e)))])
    ;; Convert dir-path to an absolute path to properly handle relative paths
    (define absolute-path (simplify-path (path->complete-path (string->path dir-path)) #f))

    (log-debug "Absolute path: ~a" (path->string absolute-path))

    (unless (directory-exists? absolute-path)
      (log-error "Directory does not exist: ~a" dir-path)
      (display-error (format "Directory does not exist: ~a" dir-path) #f)
      (exit 1))

    ;; Get the directory name to use as the top-level section using the absolute path
    (define dir-name (path->string (file-name-from-path absolute-path)))
    (log-debug "Using directory name as top-level section: ~a" dir-name)

    ;; Get current directory for creating relative paths
    (define current-dir (simplify-path (current-directory) #f))

    ;; Scan the directory structure using absolute path but creating relative paths
    (log-debug "Scanning directory structure...")
    (define structure (scan-directory absolute-path current-dir))
    (log-debug "Formatting context as TOML...")
    (define context-content (format-context-as-toml structure dir-name))

    ;; Display the generated context
    (string-append "### context >>> \n" context-content "\n")))

;; @function scan-directory
;; @description Recursively scans a directory and builds a nested structure
;; @param path Directory path to scan
;; @param base-dir Base directory for creating relative paths
;; @param rel-path-prefix Prefix for relative paths
;; @return Nested hash table representing the directory structure
(define (scan-directory path base-dir [rel-path-prefix #f])
  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Error scanning directory ~a: ~a"
                                          (if (path? path)
                                              (path->string path)
                                              path)
                                          (exn-message e))
                               (raise e))])
    (define result (make-hash))

    ;; Ensure paths are absolute and simple
    (define abs-path
      (simplify-path (if (path? path)
                         path
                         (path->complete-path (string->path path)))
                     #f))
    (define abs-base-dir
      (simplify-path (if (path? base-dir)
                         base-dir
                         (path->complete-path (string->path base-dir)))
                     #f))

    (log-debug "Scanning directory: ~a" (path->string abs-path))

    ;; Initialize rel-path-prefix for the first call
    (define current-prefix
      (if rel-path-prefix
          rel-path-prefix
          (path->string (file-name-from-path abs-path))))

    ;; First pass: Process directories
    (for ([item (directory-list abs-path)])
      (define full-path (build-path abs-path item))
      (define name (path->string item))

      ;; Skip hidden files/directories (those starting with .)
      (unless (string-prefix? name ".")
        (when (directory-exists? full-path)
          (log-debug "Found subdirectory: ~a" name)
          ;; Build the new path segment for the subdirectory
          (define new-rel-path (path->string (build-path current-prefix name)))
          ;; Add directory entries first
          (hash-set! result name (scan-directory full-path abs-base-dir new-rel-path)))))

    ;; Second pass: Process files, making sure we don't conflict with directories
    (for ([item (directory-list abs-path)])
      (define full-path (build-path abs-path item))
      (define name (path->string item))

      ;; Skip hidden files/directories (those starting with .)
      (unless (string-prefix? name ".")
        (when (file-exists? full-path)
          (log-debug "Processing file: ~a" name)
          ;; For files, extract base name and extension
          (define base-name (string-downcase (path->string (path-replace-extension name ""))))

          ;; FIX: Safely handle files without extensions
          (define extension
            (let ([ext (path-get-extension name)])
              (if ext
                  (string-downcase (bytes->string/utf-8 ext))
                  ""))) ;; Return empty string when there's no extension

          ;; Try to use base name first, then fall back to base-name-ext if key exists
          (define key
            (if (hash-has-key? result base-name)
                (if (and extension (> (string-length extension) 0))
                    (string-append base-name "-" (substring extension 1))
                    ;; If no extension, append a number
                    (let loop ([i 1])
                      (define numbered-key (format "~a-~a" base-name i))
                      (if (hash-has-key? result numbered-key)
                          (loop (add1 i))
                          numbered-key)))
                base-name))

          ;; Make sure full_path is simplified
          (define simple-full-path (simplify-path full-path #f))

          ;; Create a path relative to the base directory
          (define rel-path (path->string (find-relative-path abs-base-dir simple-full-path)))
          (log-debug "Using key '~a' for path: ~a" key rel-path)

          ;; Add to the result hash with the relative path
          (hash-set! result key rel-path))))

    (log-debug "Completed scanning directory: ~a" (path->string abs-path))
    result))

;; @function format-context-as-toml
;; @description Formats the directory structure as TOML for context
;; @param structure Nested hash representing the directory structure
;; @param dir-name The directory name to use as the top-level section
;; @return String containing the TOML formatted structure
(define (format-context-as-toml structure dir-name)
  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Error formatting context as TOML: ~a" (exn-message e))
                               (raise e))])
    (log-debug "Formatting directory structure as TOML with top section: ~a" dir-name)
    (define output "")

    ;; Add the top-level section
    (set! output (string-append output (format "[~a]\n\n" dir-name)))

    ;; First, separate directories and files
    (define directories '())
    (define files '())

    (for ([(key value) (in-hash structure)])
      (if (hash? value)
          (set! directories (cons (cons key value) directories))
          (set! files (cons (cons key value) files))))

    (log-debug "Processing ~a files and ~a directories" (length files) (length directories))

    ;; Process files first
    (for ([file-pair (in-list files)])
      (define key (car file-pair))
      (define value (cdr file-pair))
      (set! output (string-append output (format "~a = \"~a\"\n" key value))))

    ;; Add a newline if we output any files
    (when (not (null? files))
      (set! output (string-append output "\n")))

    ;; Now process directories
    (for ([dir-pair (in-list directories)])
      (define key (car dir-pair))
      (define value (cdr dir-pair))

      (log-debug "Processing directory section: ~a" key)
      ;; Create a nested table using the directory name as prefix
      (set! output (string-append output (format "[~a.~a]\n" dir-name key)))

      ;; Format the subdirectory contents
      (define subdir-content (format-nested-structure value (format "~a.~a" dir-name key)))
      (set! output (string-append output subdir-content))

      ;; Add extra newline after each section
      (set! output (string-append output "\n")))

    output))

;; @function format-nested-structure
;; @description Formats nested structure with proper TOML dotted notation
;; @param structure Hash table to format
;; @param prefix Prefix for nested keys
;; @return Formatted TOML string
(define (format-nested-structure structure prefix)
  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Error formatting nested TOML structure with prefix ~a: ~a"
                                          prefix
                                          (exn-message e))
                               (raise e))])
    (log-debug "Formatting nested structure with prefix: ~a" prefix)
    (define output "")

    ;; First, separate directories and files
    (define directories '())
    (define files '())

    (for ([(key value) (in-hash structure)])
      (if (hash? value)
          (set! directories (cons (cons key value) directories))
          (set! files (cons (cons key value) files))))

    ;; Process files first
    (for ([file-pair (in-list files)])
      (define key (car file-pair))
      (define value (cdr file-pair))
      (set! output (string-append output (format "~a = \"~a\"\n" key value))))

    ;; Now process directories
    (for ([dir-pair (in-list directories)])
      (define key (car dir-pair))
      (define value (cdr dir-pair))

      ;; Create a nested table
      (set! output (string-append output (format "\n[~a.~a]\n" prefix key)))

      ;; Format subdirectory contents
      (set! output
            (string-append output (format-nested-structure value (format "~a.~a" prefix key)))))

    output))

(module+ test
  (require rackunit
           racket/file
           racket/port)

  (test-case "Execution Context Creation"
    (define ctx (make-execution-context "test-agent"))
    (check-true (execution-context? ctx))
    (check-equal? (execution-context-current-agent ctx) "test-agent")
    (check-equal? (execution-context-flow-type ctx) 'sequential)
    (check-false (execution-context-parent-context ctx))
    (check-true (environment? (execution-context-variables ctx)))

    (check-exn exn:fail? (λ () (make-execution-context 'not-a-string))))

  (test-case "Context Creation with Parent"
    (define parent-ctx (make-execution-context "parent-agent"))
    (define child-ctx (make-execution-context "child-agent" parent-ctx))
    (check-true (execution-context? child-ctx))
    (check-equal? (execution-context-current-agent child-ctx) "child-agent")
    (check-eq? (execution-context-parent-context child-ctx) parent-ctx)
    (check-equal? (execution-context-current-agent (execution-context-parent-context child-ctx))
                  "parent-agent"))

  (test-case "Invalid Agent ID Types"
    (check-exn exn:fail? (λ () (make-execution-context 42)))
    (check-exn exn:fail? (λ () (make-execution-context 'symbol)))
    (check-exn exn:fail? (λ () (make-execution-context #f)))
    (check-exn exn:fail? (λ () (make-execution-context '()))))

  (test-case "Context Parameter"
    (check-false (current-execution-context))

    (define result
      (parameterize ([current-execution-context (make-execution-context "test")])
        (execution-context-current-agent (current-execution-context))))

    (check-equal? result "test")
    (check-false (current-execution-context)))

  (test-case "Nested Context Parameters"
    (define ctx1 (make-execution-context "outer"))
    (define ctx2 (make-execution-context "inner"))
    (parameterize ([current-execution-context ctx1])
      (check-equal? (execution-context-current-agent (current-execution-context)) "outer")
      (parameterize ([current-execution-context ctx2])
        (check-equal? (execution-context-current-agent (current-execution-context)) "inner"))
      (check-equal? (execution-context-current-agent (current-execution-context)) "outer")))

  (test-case "With New Context"
    (check-equal? (with-new-context "test-agent"
                                    (λ ()
                                      (execution-context-current-agent (current-execution-context))))
                  "test-agent")

    (check-exn exn:fail? (λ () (with-new-context 'not-a-string void)))

    (define nested-result
      (with-new-context "parent"
                        (λ ()
                          (with-new-context "child"
                                            (λ ()
                                              (define ctx (current-execution-context))
                                              (list (execution-context-current-agent ctx)
                                                    (execution-context-current-agent
                                                     (execution-context-parent-context ctx))))))))

    (check-equal? nested-result '("child" "parent")))

  (test-case "With New Context Exception Handling"
    (check-exn exn:fail? (λ () (with-new-context 42 void)))
    (check-exn exn:fail? (λ () (with-new-context 'symbol void)))

    ;; Test that exceptions in thunk are propagated
    (check-exn exn:fail? (λ () (with-new-context "test" (λ () (error "test error"))))))

  (test-case "With New Context Return Values"
    (define result (with-new-context "test" (λ () 42)))
    (check-equal? result 42)

    (define complex-result (with-new-context "test" (λ () (list 1 2 3 "hello" 'symbol))))
    (check-equal? complex-result '(1 2 3 "hello" symbol)))

  (test-case "Directory Scanning - Basic"
    ;; Create temporary test directory structure
    (define test-dir (make-temporary-file "llm-md-test-~a" 'directory))
    (define sub-dir (build-path test-dir "subdir"))

    (dynamic-wind (λ ()
                    (make-directory sub-dir)
                    (call-with-output-file (build-path test-dir "test.txt")
                                           (λ (out) (displayln "test content" out)))
                    (call-with-output-file (build-path test-dir "README.md")
                                           (λ (out) (displayln "# README" out)))
                    (call-with-output-file (build-path sub-dir "nested.rkt")
                                           (λ (out) (displayln "#lang racket" out))))
                  (λ ()
                    (define structure (scan-directory test-dir test-dir))
                    (check-true (hash? structure))
                    (check-true (hash-has-key? structure "test"))
                    (check-true (hash-has-key? structure "readme"))
                    (check-true (hash-has-key? structure "subdir"))
                    (check-true (hash? (hash-ref structure "subdir")))

                    ;; Test nested content
                    (define subdir-content (hash-ref structure "subdir"))
                    (check-true (hash-has-key? subdir-content "nested")))
                  (λ ()
                    (when (directory-exists? test-dir)
                      (delete-directory/files test-dir)))))

  (test-case "Directory Scanning - Hidden Files"
    (define test-dir (make-temporary-file "hidden-test-~a" 'directory))

    (dynamic-wind
     (λ ()
       (call-with-output-file (build-path test-dir "visible.txt") (λ (out) (displayln "visible" out)))
       (call-with-output-file (build-path test-dir ".hidden") (λ (out) (displayln "hidden" out))))
     (λ ()
       (define structure (scan-directory test-dir test-dir))
       (check-true (hash-has-key? structure "visible"))
       (check-false (hash-has-key? structure "hidden"))
       (check-false (hash-has-key? structure ".hidden")))
     (λ ()
       (when (directory-exists? test-dir)
         (delete-directory/files test-dir)))))

  (test-case "Directory Scanning - Key Conflicts"
    (define test-dir (make-temporary-file "conflict-test-~a" 'directory))

    (dynamic-wind
     (λ ()
       (call-with-output-file (build-path test-dir "duplicate.txt") (λ (out) (displayln "1" out)))
       (call-with-output-file (build-path test-dir "duplicate.md") (λ (out) (displayln "2" out))))
     (λ ()
       (define structure (scan-directory test-dir test-dir))
       (check-true (hash-has-key? structure "duplicate"))
       ;; Second file should get modified key
       (check-true (or (hash-has-key? structure "duplicate-txt")
                       (hash-has-key? structure "duplicate-md"))))
     (λ ()
       (when (directory-exists? test-dir)
         (delete-directory/files test-dir)))))

  (test-case "TOML Formatting - Simple"
    (define simple-hash (hash "file1" "path/to/file1.txt" "file2" "path/to/file2.md"))
    (define result (format-context-as-toml simple-hash "testdir"))
    (check-true (string-contains? result "[testdir]"))
    (check-true (string-contains? result "file1 = \"path/to/file1.txt\""))
    (check-true (string-contains? result "file2 = \"path/to/file2.md\"")))

  (test-case "TOML Formatting - Nested"
    (define nested-hash
      (hash "file1" "path/to/file1.txt" "subdir" (hash "nested" "subdir/nested.rkt")))
    (define result (format-context-as-toml nested-hash "testdir"))
    (check-true (string-contains? result "[testdir]"))
    (check-true (string-contains? result "[testdir.subdir]"))
    (check-true (string-contains? result "nested = \"subdir/nested.rkt\"")))

  (test-case "TOML Formatting - Empty"
    (define empty-hash (hash))
    (define result (format-context-as-toml empty-hash "empty"))
    (check-true (string-contains? result "[empty]")))

  (test-case "Create Context Command - Valid Directory"
    (define test-dir (make-temporary-file "cmd-test-~a" 'directory))

    (dynamic-wind
     (λ ()
       (call-with-output-file (build-path test-dir "sample.txt") (λ (out) (displayln "sample" out)))
       (define sub-dir (build-path test-dir "docs"))
       (make-directory sub-dir)
       (call-with-output-file (build-path sub-dir "readme.md") (λ (out) (displayln "# Docs" out))))
     (λ ()
       (define result (handle-create-context-command (path->string test-dir)))
       (check-true (string-contains? result "### context >>>"))
       (check-true (string-contains? result "sample = "))
       (check-true (string-contains? result "docs]")))
     (λ ()
       (when (directory-exists? test-dir)
         (delete-directory/files test-dir))))))
