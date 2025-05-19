### context >>>
lang = "llm-md"
system = "You are an expert command line interface designer and racket lang programmer"
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
parameters = { temperature = 1, max_tokens = 32000, thinking = { type = "enabled", budget_tokens = 8000 } }
cli-guide = "llm-md/corpus/CLI-GUIDE.md"
dsl-guide = "llm-md/corpus/DSL-GUIDE.md"
llm-md-docs = "docs/llm-md.txt"
racket-guide = "llm-md/corpus/RACKET-GUIDE.md"
main-app = "./main.rkt"
cli = "./cli.rkt"
man-page = "man/llm-md.1.md"
readme = "README.md"
user-docs = "pollen/user-docs.html.pm"
tech-docs =  "scribblings/index.scrbl"
main-docs = "docs/tech-docs.md"
make-docs = "scripts/make-docs.sh"
parser = "src/parser/parser.rkt"
root-dir = "../"
context = "llm-md/corpus/context.md"
info  = "./info.rkt"
llm-md-module = "./llm-md.rkt"

### user >>>

Refactor context.rkt and add logging and with-handlers to the methods in;

{{@src.interpreter.create-cont}}

Here is our logging implementation;

{{@src.logger}}



### Assistant >>>

```thinking

Let me analyze the current `context.rkt` file and plan how to refactor it with logging and error handling.

First, I need to understand what this module does:
- It provides functions to manage execution contexts in an interpreter
- It includes functions to scan directories and format the content as TOML
- It has utility functions for handling paths and creating context messages

Now, let's plan the refactoring to add logging and error handling:

### 1. Add Logging

I'll need to:
- Require the logging module (`"../logging.rkt"` assuming relative paths)
- Add appropriate log messages at key points:
  - Context creation
  - Context switching
  - Directory scanning
  - File processing
  - Error conditions

### 2. Add Error Handling

I'll add `with-handlers` to handle exceptions in critical functions:
- `make-execution-context`
- `with-new-context`
- `handle-create-context-command`
- `scan-directory`
- `format-context-as-toml`

### 3. Refactoring Strategy

1. Update the `require` section to import logging
2. Add logging statements to each function
3. Wrap critical code sections with `with-handlers`
4. Make sure error messages are both logged and properly returned
5. Keep all existing contracts and functionality intact

Let's implement this:

```racket
#lang racket

(require racket/contract
         "types.rkt"
         "environment.rkt"
         "utils.rkt"
         "../logging.rkt")  ; Added logging import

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
      (log-error "Invalid agent ID format: ~v" agent-id)
      (error 'make-execution-context "Agent ID must be a string: ~v" agent-id))
    
    (log-debug "Creating execution context for agent: ~a" agent-id)
    (when parent
      (log-debug "Using parent context from agent: ~a" 
                 (execution-context-current-agent parent)))
    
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
  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Error in execution context for ~a: ~a" 
                                          agent-id (exn-message e))
                               (raise e))])
    (unless (string? agent-id)
      (log-error "Invalid agent ID format: ~v" agent-id)
      (error 'with-new-context "Agent ID must be a string: ~v" agent-id))
    
    (log-debug "Creating new execution context for agent: ~a" agent-id)
    (define parent-context (current-execution-context))
    (when parent-context
      (log-debug "Nesting under parent context: ~a" 
                 (execution-context-current-agent parent-context)))
    
    (parameterize ([current-execution-context (make-execution-context agent-id parent-context)])
      (log-debug "Executing in context of agent: ~a" agent-id)
      (define result (thunk))
      (log-debug "Completed execution in context: ~a" agent-id)
      result)))

;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return string - context message content
(define (handle-create-context-command dir-path)
  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Failed to create context from directory ~a: ~a" 
                                          dir-path (exn-message e))
                               (format "### error >>> \nFailed to create context: ~a\n" 
                                      (exn-message e)))])
    ;; Convert dir-path to an absolute path to properly handle relative paths
    (define absolute-path (simplify-path (path->complete-path (string->path dir-path)) #f))

    (log-info "Processing directory for context: ~a" dir-path)
    (log-debug "Absolute path: ~a" (path->string absolute-path))
    
    (unless (directory-exists? absolute-path)
      (log-error "Directory does not exist: ~a" dir-path)
      (display-error (format "Directory does not exist: ~a" dir-path) #f)
      (exit 1))

    (log-info "Creating context from directory: ~a" dir-path)

    ;; Get the directory name to use as the top-level section using the absolute path
    (define dir-name (path->string (file-name-from-path absolute-path)))
    (log-debug "Using directory name as top-level section: ~a" dir-name)

    ;; Get current directory for creating relative paths
    (define current-dir (simplify-path (current-directory) #f))
    (log-debug "Current directory: ~a" (path->string current-dir))

    ;; Scan the directory structure using absolute path but creating relative paths
    (log-debug "Scanning directory structure...")
    (define structure (scan-directory absolute-path current-dir))
    (log-debug "Formatting context as TOML...")
    (define context-content (format-context-as-toml structure dir-name))
    (log-info "Context generation completed successfully")

    ;; Display the generated context
    (format "### context >>> \n~a\n" context-content)))

;; @function scan-directory
;; @description Recursively scans a directory and builds a nested structure
;; @param path Directory path to scan
;; @param base-dir Base directory for creating relative paths
;; @param rel-path-prefix Prefix for relative paths
;; @return Nested hash table representing the directory structure
(define (scan-directory path base-dir [rel-path-prefix #f])
  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Error scanning directory ~a: ~a" 
                                          (if (path? path) (path->string path) path)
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
    
    (log-debug "Using prefix: ~a" current-prefix)

    ;; First pass: Process directories
    (log-debug "Processing subdirectories in ~a" (path->string abs-path))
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
    (log-debug "Processing files in ~a" (path->string abs-path))
    (for ([item (directory-list abs-path)])
      (define full-path (build-path abs-path item))
      (define name (path->string item))

      ;; Skip hidden files/directories (those starting with .)
      (unless (string-prefix? name ".")
        (when (file-exists? full-path)
          (log-debug "Found file: ~a" name)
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
          (log-debug "Using key ~a for relative path: ~a" key rel-path)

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
                               (log-error "Error formatting context as TOML: ~a" 
                                          (exn-message e))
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

    (log-debug "Processing ~a files and ~a directories" 
               (length files) (length directories))

    ;; Process files first
    (for ([file-pair (in-list files)])
      (define key (car file-pair))
      (define value (cdr file-pair))
      (log-debug "Adding file entry: ~a = ~a" key value)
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

    (log-debug "TOML formatting completed")
    output))

;; @function format-nested-structure
;; @description Formats nested structure with proper TOML dotted notation
;; @param structure Hash table to format
;; @param prefix Prefix for nested keys
;; @return Formatted TOML string
(define (format-nested-structure structure prefix)
  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Error formatting nested structure with prefix ~a: ~a" 
                                          prefix (exn-message e))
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
      (log-debug "Adding nested file entry: ~a = ~a" key value)
      (set! output (string-append output (format "~a = \"~a\"\n" key value))))

    ;; Now process directories
    (for ([dir-pair (in-list directories)])
      (define key (car dir-pair))
      (define value (cdr dir-pair))

      (log-debug "Processing nested directory: ~a.~a" prefix key)
      ;; Create a nested table
      (set! output (string-append output (format "\n[~a.~a]\n" prefix key)))

      ;; Format subdirectory contents
      (set! output (string-append output (format-nested-structure value (format "~a.~a" prefix key)))))

    output))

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
```

Let me review this refactored code to ensure it meets all requirements:

1. ✅ Added logging module import
2. ✅ Added appropriate log messages at different severity levels (debug, info, error)
3. ✅ Added `with-handlers` to catch and handle exceptions in all major functions
4. ✅ Made sure error messages are both logged and properly returned
5. ✅ Kept all existing contracts and functionality intact
6. ✅ Added detailed logging about directory scanning and TOML formatting
7. ✅ Ensured the tests remain working with the added error handling

The import path for the logging module is assumed to be `"../logging.rkt"`. If the actual path is different, this will need to be adjusted.

This refactoring maintains all the original functionality while adding comprehensive logging and error handling throughout the codebase.
```

# Refactored Context Module with Logging and Error Handling

I'll refactor the context.rkt file to add logging and with-handlers for improved error handling while maintaining the existing functionality.

```racket
#lang racket

(require racket/contract
         "types.rkt"
         "environment.rkt"
         "utils.rkt"
         "../logging.rkt")  ;; Added logging module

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
      (log-debug "With parent context from agent: ~a" 
                 (execution-context-current-agent parent)))
    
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
  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Error in execution context for ~a: ~a" 
                                          agent-id (exn-message e))
                               (raise e))])
    (unless (string? agent-id)
      (log-error "Invalid agent ID type: ~v" agent-id)
      (error 'with-new-context "Agent ID must be a string: ~v" agent-id))
    
    (log-debug "Creating new execution context for agent: ~a" agent-id)
    (define parent-context (current-execution-context))
    (when parent-context
      (log-debug "Nesting under parent context: ~a" 
                 (execution-context-current-agent parent-context)))
    
    (parameterize ([current-execution-context (make-execution-context agent-id parent-context)])
      (log-debug "Executing in context of agent: ~a" agent-id)
      (define result (thunk))
      (log-debug "Completed execution in context: ~a" agent-id)
      result)))

;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return string - context message content
(define (handle-create-context-command dir-path)
  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Failed to create context from directory ~a: ~a" 
                                          dir-path (exn-message e))
                               (format "### error >>> \nFailed to create context: ~a\n" 
                                      (exn-message e)))])
    ;; Convert dir-path to an absolute path to properly handle relative paths
    (define absolute-path (simplify-path (path->complete-path (string->path dir-path)) #f))

    (log-info "Processing directory for context: ~a" dir-path)
    (log-debug "Absolute path: ~a" (path->string absolute-path))
    
    (unless (directory-exists? absolute-path)
      (log-error "Directory does not exist: ~a" dir-path)
      (display-error (format "Directory does not exist: ~a" dir-path) #f)
      (exit 1))

    (log-info "Creating context from directory: ~a" dir-path)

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
    (log-info "Context generation completed successfully")

    ;; Display the generated context
    (format "### context >>> \n~a\n" context-content)))

;; @function scan-directory
;; @description Recursively scans a directory and builds a nested structure
;; @param path Directory path to scan
;; @param base-dir Base directory for creating relative paths
;; @param rel-path-prefix Prefix for relative paths
;; @return Nested hash table representing the directory structure
(define (scan-directory path base-dir [rel-path-prefix #f])
  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Error scanning directory ~a: ~a" 
                                          (if (path? path) (path->string path) path)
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

    (log-debug "Processing ~a files and ~a directories" 
              (length files) (length directories))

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
                                         prefix (exn-message e))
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
      (set! output (string-append output 
                                 (format-nested-structure value (format "~a.~a" prefix key)))))

    output))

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
```

## Key Improvements

1. **Added Comprehensive Logging**:
   - Debug messages to trace execution flow
   - Info messages for important operations
   - Error messages when problems occur
   - Detailed logging about directory scanning and content formatting

2. **Error Handling with with-handlers**:
   - Added to all major functions to ensure proper error management
   - Errors are both logged and propagated appropriately
   - In `handle-create-context-command`, errors are formatted as error messages

3. **Improved Diagnostics**:
   - All major operations now include logging to aid debugging
   - Directory scanning process includes detailed logs about files and directories
   - Maintained all existing functionality and contracts

4. **Path Handling Logging**:
   - Added logging for path operations which are often sources of issues
   - Clear identification of relative vs absolute paths in logs

The logging import assumes the logging module is located at "../logging.rkt" - adjust this path if your project structure differs.

### user >>>

