#lang racket

(require racket/contract
         "../logging.rkt"
         "types.rkt"
         "environment.rkt"
         "utils.rkt")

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
  (unless (string? agent-id)
    (error 'make-execution-context "Agent ID must be a string: ~v" agent-id))
  (execution-context agent-id
                     'sequential
                     parent
                     (make-environment (and parent (execution-context-variables parent)))))

;; @function with-new-context
;; @description Executes a thunk with a new execution context
;; @param agent-id The agent identifier for the new context
;; @param thunk The function to execute in the new context
;; @return The result of the thunk
(define (with-new-context agent-id thunk)
  (unless (string? agent-id)
    (error 'with-new-context "Agent ID must be a string: ~v" agent-id))
  (parameterize ([current-execution-context (make-execution-context agent-id
                                                                    (current-execution-context))])
    (thunk)))

;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return string - context message content
(define (handle-create-context-command dir-path)
  ;; Convert dir-path to an absolute path to properly handle relative paths
  (define absolute-path (simplify-path (path->complete-path (string->path dir-path)) #f))

  (unless (directory-exists? absolute-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))

  (log-info "Creating context from directory: ~a" dir-path)

  ;; Get the directory name to use as the top-level section using the absolute path
  (define dir-name (path->string (file-name-from-path absolute-path)))

  ;; Get current directory for creating relative paths
  (define current-dir (simplify-path (current-directory) #f))

  ;; Scan the directory structure using absolute path but creating relative paths
  (define structure (scan-directory absolute-path current-dir))
  (define context-content (format-context-as-toml structure dir-name))

  ;; Display the generated context
  (format "### context >>> \n~a\n" context-content))

;; @function scan-directory
;; @description Recursively scans a directory and builds a nested structure
;; @param path Directory path to scan
;; @param base-dir Base directory for creating relative paths
;; @param rel-path-prefix Prefix for relative paths
;; @return Nested hash table representing the directory structure
(define (scan-directory path base-dir [rel-path-prefix #f])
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
        ;; For files, extract base name and extension
        (define base-name (string-downcase (path->string (path-replace-extension name ""))))
        (define extension (string-downcase (bytes->string/utf-8 (path-get-extension name))))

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

        ;; Add to the result hash with the relative path
        (hash-set! result key rel-path))))

  result)

;; @function format-context-as-toml
;; @description Formats the directory structure as TOML for context
;; @param structure Nested hash representing the directory structure
;; @param dir-name The directory name to use as the top-level section
;; @return String containing the TOML formatted structure
(define (format-context-as-toml structure dir-name)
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

    ;; Create a nested table using the directory name as prefix
    (set! output (string-append output (format "[~a.~a]\n" dir-name key)))

    ;; Format the subdirectory contents
    (define subdir-content (format-nested-structure value (format "~a.~a" dir-name key)))
    (set! output (string-append output subdir-content))

    ;; Add extra newline after each section
    (set! output (string-append output "\n")))

  output)

;; @function format-nested-structure
;; @description Formats nested structure with proper TOML dotted notation
;; @param structure Hash table to format
;; @param prefix Prefix for nested keys
;; @return Formatted TOML string
(define (format-nested-structure structure prefix)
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
    (set! output (string-append output (format-nested-structure value (format "~a.~a" prefix key)))))

  output)

(module+ test
  (require rackunit)

  (test-case "Execution Context Creation"
    (define ctx (make-execution-context "test-agent"))
    (check-true (execution-context? ctx))
    (check-equal? (execution-context-current-agent ctx) "test-agent")
    (check-equal? (execution-context-flow-type ctx) 'sequential)
    (check-false (execution-context-parent-context ctx))
    (check-true (environment? (execution-context-variables ctx)))

    (check-exn exn:fail? (λ () (make-execution-context 'not-a-string))))

  (test-case "Context Parameter"
    (check-false (current-execution-context))

    (define result
      (parameterize ([current-execution-context (make-execution-context "test")])
        (execution-context-current-agent (current-execution-context))))

    (check-equal? result "test")
    (check-false (current-execution-context)))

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

    (check-equal? nested-result '("child" "parent"))))
