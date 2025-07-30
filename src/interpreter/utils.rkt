#lang racket

(require racket/contract
         racket/match
         racket/exn
         racket/string
         net/base64
         uri-old
         racket/system

         "../llms/types.rkt"
         "../logging.rkt"
         "types.rkt"
         "constants.rkt"
         "environment.rkt"
         "../parser/ast.rkt"
         "../parser/parser.rkt")

;;  @function raise-context-error
;; @description Raises a critical context error that should cause exit 1
;; @param fmt Format string for error message
;; @param args Arguments for format string
(define (raise-context-error fmt . args)
  (define msg (apply format fmt args))
  (log-error "~a" msg)
  (raise (exn:fail:context msg (current-continuation-marks))))

;; Provide utilities with proper contracts
(provide with-profiling
         format-mixed-content
         current-root-directory
         resolve-file-path
         apply-patch-mode-if-enabled
         get-hash-value
         ;; Critical context errors
         raise-context-error
         (contract-out [format-error-message (-> (or/c exn? string?) boolean? string?)]
                       [display-error (-> (or/c exn? string?) boolean? void?)]
                       [with-error-handling (-> (-> any) boolean? any)]
                       [colored-text (-> string? symbol? string?)]
                       ;; Logging functions
                       [debug-print (-> string? any/c ... void?)]
                       [pretty-print-ast (-> llm-md-file? void?)]
                       [print-profile-report (-> void?)]
                       ;; Debug and profile parameters
                       [enable-debug-output? (parameter/c boolean?)]
                       [enable-profiling? (parameter/c boolean?)]
                       ;; Cache operations
                       [clear-caches! (-> void?)]
                       [with-clean-caches (-> (-> any) any)]
                       ;; Memory management
                       [cleanup-agent-states! (-> void?)]
                       [touch-agent-state! (-> agent-state? void?)]
                       ;; Environment utilities
                       [make-scope (-> environment? environment?)]
                       [image-path->base64 (-> string? string?)]))

;; Parameter for current root directory (defaults to current directory)
(define current-root-directory (make-parameter (current-directory)))

;; ===== Helper Functions =====

;; @function{apply-patch-mode-if-enabled}
;; @description{Applies patch mode directive if enabled in TOML data or environment}
;; @param[base-system-msg]{string?} The base system message
;; @param[toml-data]{hash?} TOML configuration data
;; @param[env]{environment?} The environment to check
;; @returns{string?} The system message with patch directive if enabled
(define (apply-patch-mode-if-enabled base-system-msg toml-data env)
  (let* ([patch-enabled-in-toml? (or (hash-ref toml-data 'patch #f) (hash-ref toml-data "patch" #f))]
         [patch-enabled-in-env? (lookup-variable/default "patch" env #f)])
    (if (or patch-enabled-in-toml? patch-enabled-in-env?)
        (string-append base-system-msg "\n\n" patch-mode-directive)
        base-system-msg)))

;; Helper function to safely get a value from a hash with either string or symbol keys
(define (get-hash-value hash key default)
  (cond
    [(not hash) default]
    [(hash-has-key? hash key) (hash-ref hash key)]
    [(and (string? key) (hash-has-key? hash (string->symbol key)))
     (hash-ref hash (string->symbol key))]
    [(and (symbol? key) (hash-has-key? hash (symbol->string key)))
     (hash-ref hash (symbol->string key))]
    [else default]))

;; @function resolve-file-path
;; @description Resolves a file path considering both root directory and current directory
;; @param path [path-string?] Path to resolve
;; @return [or/c path-string? #f] Resolved path or #f if not found
(define (resolve-file-path path)
  ;; Handle empty or invalid paths early
  (if (or (not (string? path)) (string=? path ""))
      #f
      (let ([cwd (current-directory)]
            [root-dir (current-root-directory)])
        ;; Calculate paths to try
        (define paths-to-try
          (if (absolute-path? path)
              ;; If it's already an absolute path, just try it as-is
              (list path)
              ;; Otherwise try relative path combinations
              (list path
                    ;; Try paths relative to root directory
                    (if (string-prefix? path "./")
                        (path->string (build-path root-dir (substring path 2)))
                        (path->string (build-path root-dir path)))
                    ;; Try relative path based on current directory
                    (if (string-prefix? path "./")
                        (path->string (build-path cwd (substring path 2)))
                        (path->string (build-path cwd path)))
                    ;; Try path in examples directory
                    (path->string (build-path cwd
                                              "examples"
                                              (if (string-prefix? path "./")
                                                  (substring path 2)
                                                  path))))))

        ;; Try each path and return the first that exists
        (for/first ([p (in-list paths-to-try)]
                    #:when (file-exists? p))
          p))))

;; @function format-mixed-content
;; @description Formats mixed content (text and images) for display
;; @param content The content to format
;; @return A string representation of the content
(define (format-mixed-content content)
  (cond
    [(list? content)
     (string-join
      (for/list ([item content])
        (cond
          ;; Handle OpenAI image format
          [(and (hash? item) (equal? (hash-ref item 'type #f) "image_url"))
           (format "![Image](~a)" (hash-ref (hash-ref item 'image_url) 'url))]

          ;; Handle Anthropic image format
          [(and (hash? item) (equal? (hash-ref item 'type #f) "image"))
           (let ([source (hash-ref item 'source)])
             (if (equal? (hash-ref source 'type) "url")
                 (format "![Image](~a)" (hash-ref source 'url))
                 ;; For base64 images, create a data URL
                 (format "![Image](data:~a;base64,~a)"
                         (hash-ref source 'media_type)
                         (hash-ref source 'data))))]

          ;; Handle text content
          [(and (hash? item) (equal? (hash-ref item 'type #f) "text")) (hash-ref item 'text "")]

          ;; Handle SXML format images
          [(and (list? item) (eq? (car item) 'image))
           (define attrs (cadr item))
           (define url (cadr (assoc 'url attrs)))
           (define alt (or (cadr (assoc 'alt attrs #f)) "Image"))
           (format "![~a](~a)" alt url)]

          ;; Default case
          [else (format "~a" item)]))
      "\n")]

    [(string? content) content]
    [else (format "~a" content)]))

;; ANSI color codes
(define color-codes
  (hash 'red
        "\033[31m"
        'green
        "\033[32m"
        'yellow
        "\033[33m"
        'blue
        "\033[34m"
        'magenta
        "\033[35m"
        'cyan
        "\033[36m"
        'bold
        "\033[1m"
        'reset
        "\033[0m"))

;; @function color-supported?
;; @description Checks if terminal supports color output
;; @return Boolean indicating color support
(define (color-supported?)
  (and (not (equal? (getenv "NO_COLOR") "1")) (not (equal? (getenv "TERM") "dumb"))))

;; @function colored-text
;; @description Formats text with ANSI color codes if supported
;; @param text Text to format
;; @param color Color name (red, green, yellow, blue, magenta, cyan, bold)
;; @return Formatted text
(define/contract (colored-text text color)
  (-> string? symbol? string?)
  (if (color-supported?)
      (string-append (hash-ref color-codes color "") text (hash-ref color-codes 'reset ""))
      text))

;; @function format-llm-error
;; @description Formats LLM provider-specific errors
;; @param msg Error message
;; @return Formatted error message
(define (format-llm-error msg)
  (cond
    ;; Rate limiting errors
    [(regexp-match #rx"rate-limit-error: (.+)" msg)
     =>
     (λ (m)
       (string-append (colored-text "Rate Limit Error: " 'bold)
                      (colored-text (second m) 'red)
                      "\n\nSuggestion: Reduce request frequency or wait before retrying."))]

    ;; Authentication errors
    [(regexp-match #rx"authentication-error: (.+)" msg)
     =>
     (λ (m)
       (string-append (colored-text "Authentication Error: " 'bold)
                      (colored-text (second m) 'red)
                      "\n\nSuggestion: Check your API key environment variable."))]

    ;; Context length errors
    [(regexp-match #rx"context-length-error: (.+)" msg)
     =>
     (λ (m)
       (string-append
        (colored-text "Context Length Error: " 'bold)
        (colored-text (second m) 'red)
        "\n\nSuggestion: Reduce your input size or use a model with larger context window."))]

    ;; Generic API errors
    [(regexp-match #rx"API request failed \\(([0-9]+)\\): (.+)" msg)
     =>
     (λ (m)
       (string-append (colored-text (format "API Error (Status ~a): " (second m)) 'bold)
                      (colored-text (third m) 'red)))]

    [else #f]))

;; @function format-parser-error
;; @description Formats parser-specific errors
;; @param msg Error message
;; @return Formatted error message
(define (format-parser-error msg)
  (cond
    ;; Parse errors with line/column
    [(regexp-match #rx"Parse error at line ([0-9]+), column ([0-9]+):[ \n]*(.*)" msg)
     =>
     (λ (m)
       (define line (second m))
       (define col (third m))
       (define details (string-trim (fourth m)))

       (string-append (colored-text "Parse Error: " 'bold)
                      "at "
                      (colored-text (format "line ~a, column ~a" line col) 'yellow)
                      "\n\n"
                      (colored-text details 'red)))]

    ;; Other parsing errors
    [(regexp-match #rx"error while parsing" msg)
     (string-append (colored-text "Parse Error: " 'bold) (colored-text msg 'red))]

    [else #f]))

;; @function format-error-message
;; @description Formats error messages with improved readability
;; @param error An exception or error message string
;; @param include-stack Whether to include stack trace
;; @return Formatted error message
(define/contract (format-error-message error include-stack?)
  (-> (or/c exn? string?) boolean? string?)

  (define msg
    (cond
      [(string? error) error]
      [(exn? error) (exn-message error)]
      [else (format "~a" error)]))

  ;; Try specific formatters first
  (define formatted
    (or (format-llm-error msg)
        (format-parser-error msg)
        ;; Generic formatting
        (string-append (colored-text "Error: " 'bold) msg)))

  ;; Add stack trace if requested and available
  (if (and include-stack? (exn? error))
      (string-append formatted
                     "\n\n"
                     (colored-text "Stack Trace:" 'bold)
                     "\n"
                     (exn->string error)) ;; Use built-in exn->string
      formatted))

;; @function display-error
;; @description Displays a formatted error message to stderr
;; @param error An exception or error message string
;; @param include-stack Whether to include stack trace
;; @return void
(define/contract (display-error error include-stack?)
  (-> (or/c exn? string?) boolean? void?)
  (parameterize ([current-output-port (current-error-port)])
    (displayln (format-error-message error include-stack?))))

;; Logger setup
(define interpreter-logger (make-logger 'llm-md-interpreter (current-logger)))

;; Parameters for controlling behavior
(define enable-debug-output? (make-parameter #f))
(define enable-profiling? (make-parameter #f))

;; Debug print function
(define (debug-print fmt . args)
  (when (enable-debug-output?)
    (apply printf fmt args)
    (flush-output)))

;; @function play-error-sound-safe
;; @description Plays error sound with safe error handling to avoid infinite loops
;; @return [void?]
(define (play-error-sound-safe)
  (with-handlers ([exn:fail? (λ (e) (void))])
    ;; Cross-platform audio file playback (safe version with extra error handling)
    (let ([sound-file (build-path (current-directory) "sounds" "error.wav")])
      (cond
        [(equal? (system-type 'os) 'macosx)
         ;; On macOS, use afplay with extra safety
         (if (file-exists? sound-file)
             (system (format "afplay \"~a\" > /dev/null 2>&1 &" sound-file))
             (void))]
        [(equal? (system-type 'os) 'windows)
         ;; On Windows, safe audio playback
         (if (file-exists? sound-file)
             (system
              (format
               "powershell -c \"try { (New-Object Media.SoundPlayer '~a').Play() } catch { }\" > nul 2>&1 &"
               sound-file))
             (void))]
        [(or (equal? (system-type 'os) 'unix) (equal? (system-type 'os) 'linux))
         ;; On Linux, try audio file with fallback to silence
         (if (file-exists? sound-file)
             (system (format "aplay \"~a\" > /dev/null 2>&1 &" sound-file))
             (void))]
        ;; Fallback - do nothing to avoid errors
        [else (void)])))
  (void))

;; Error handling wrapper
(define (with-error-handling thunk debug-mode?)
  (with-handlers ([exn:fail? (λ (e)
                               (log-error "~a" (exn-message e))
                               (when debug-mode?
                                 (log-debug "Stack trace: ~a" (exn->string e)))
                               (play-error-sound-safe)
                               (exit 1))]
                  [exn:break? (λ (e)
                                (log-info "Interpretation interrupted")
                                (raise e))])
    (thunk)))

;; Profiling support
(define execution-times (make-hash))

(define-syntax-rule (with-profiling name body ...)
  (if (enable-profiling?)
      (let ([start (current-inexact-milliseconds)])
        (begin0 (begin
                  body ...)
          (let ([end (current-inexact-milliseconds)])
            (hash-update! execution-times 'name (λ (old) (cons (- end start) old)) '()))))
      (begin
        body ...)))

(define (print-profile-report)
  (when (enable-profiling?)
    (printf "\nProfile Report:\n")
    (for ([(name times) (in-hash execution-times)])
      (define times-list
        (if (empty? times)
            '(0)
            times))
      (define avg (/ (apply + times-list) (length times-list)))
      (define maxval
        (if (empty? times-list)
            0
            (apply max times-list)))
      (define minval
        (if (empty? times-list)
            0
            (apply min times-list)))
      (log-info "~a:\n" name)
      (log-info "  Calls: ~a\n" (length times-list))
      (log-info "  Average: ~ams\n" (real->decimal-string avg 2))
      (log-info "  Maximum: ~ams\n" (real->decimal-string maxval 2))
      (log-info "  Minimum: ~ams\n" (real->decimal-string minval 2)))))

;; @function pretty-print-ast
;; @description Pretty prints an LLM-MD AST for debugging
;; @param ast The AST to print
(define (pretty-print-ast ast)
  (match ast
    [(? llm-md-file? f)
     (log-debug "LLM-MD File:\n")
     (for ([msg (llm-md-file-messages f)])
       (pretty-print-message msg 2))]
    [_ (log-error "Invalid AST\n")]))

;; @function pretty-print-message
;; @description Pretty prints a message node
;; @param msg The message to print
;; @param indent The current indentation level
(define (pretty-print-message msg indent)
  (define indent-str (make-string indent #\space))
  (match msg
    [(? agent-message? m)
     (log-info "~aAgent Message:\n" indent-str)
     (log-info "~a  Chain:\n" indent-str)
     (pretty-print-chain (agent-message-agent-chain m) (+ indent 4))
     (log-info "~a  Content:\n" indent-str)
     (for ([item (agent-message-content m)])
       (pretty-print-content item (+ indent 4)))]
    [(? context-message? m)
     (log-info "~aContext Message:\n" indent-str)
     (pretty-print-hash (context-message-toml-data m) (+ indent 2))]))

;; @function pretty-print-chain
;; @description Pretty prints an agent chain
;; @param chain The chain to print
;; @param indent The current indentation level
(define (pretty-print-chain chain indent)
  (define indent-str (make-string indent #\space))
  (for ([element (agent-chain-elements chain)])
    (match element
      [(? agent-element? e)
       (let ([agent (agent-element-agent e)]
             [op (agent-element-operation e)]
             [label (agent-element-label e)])
         (log-info
          "~aAgent: ~a\n"
          indent-str
          (match agent
            [(? agent? a) (agent-id-name (agent-identifier a))]
            [(? node-reference? r) (format "@~a" (agent-id-name (node-reference-identifier r)))]
            [_ "Unknown agent type"]))
         (when op
           (log-info "~a  Operation: ~a\n" indent-str (operation-type op)))
         (when label
           (log-info "~a  Label: ~a\n" indent-str (agent-label-name label))))])))

;; @function pretty-print-content
;; @description Pretty prints a content item
;; @param item The content item to print
;; @param indent The current indentation level
(define (pretty-print-content item indent)
  (define indent-str (make-string indent #\space))
  (match item
    [(? text-content? t) (log-info "~aText: ~a\n" indent-str (text-content-text t))]
    [(? string-text? t) (log-info "~aString: \"~a\"\n" indent-str (string-text-text t))]
    [(? link? l)
     (log-info "~aLink: [~a](~a)~a\n"
               indent-str
               (link-text l)
               (link-url l)
               (if (link-title l)
                   (format " \"~a\"" (link-title l))
                   ""))]
    [(? image? i)
     (log-info "~aImage: ![~a](~a)~a\n"
               indent-str
               (image-alt-text i)
               (image-url i)
               (if (image-title i)
                   (format " \"~a\"" (image-title i))
                   ""))]
    [(? llm-md-command? c)
     (log-info "~aCommand~a:\n" indent-str (if (llm-md-command-force-modifier? c) " (forced)" ""))
     (pretty-print-command (llm-md-command-content c) (+ indent 2))]
    [(? comment? c) (log-info "~aComment: ;; ~a\n" indent-str (comment-text c))]
    [(? escaped-text? e) (log-info "~aEscaped: ```~a```\n" indent-str (escaped-text-text e))]
    [(? newline-content?) ("~a<newline>\n" indent-str)]
    [_ (log-info "~aUnknown content type: ~a\n" indent-str item)]))

;; @function pretty-print-command
;; @description Pretty prints a command
;; @param cmd The command to print
;; @param indent The current indentation level
(define (pretty-print-command cmd indent)
  (define indent-str (make-string indent #\space))
  (match cmd
    [(? shell-command? s)
     (log-info "~aShell~a: ~a\n"
               indent-str
               (if (shell-command-shell s)
                   (format " (~a)" (shell-command-shell s))
                   "")
               (shell-command-command s))]
    [(? variable-operation? v)
     (log-info "~aVariable Operation: ~a = ~a\n"
               indent-str
               (variable-operation-name v)
               (variable-operation-value v))]
    [(? assignment? a)
     (log-info "~aAssignment: ~a ~a ~a\n"
               indent-str
               (variable-id (assignment-variable a))
               (assignment-operator a)
               (assignment-value a))]
    [(? return-statement? r) (log-info "~aReturn: ~a\n" indent-str (return-statement-expression r))]
    [(? break-statement?) (log-info "~aBreak\n" indent-str)]
    [(? continue-statement?) (log-info "~aContinue\n" indent-str)]
    [(? pending-response?) (log-info "~aPending Response\n" indent-str)]
    [(? variable? v) (log-info "~aVariable Reference: ~a\n" indent-str (variable-id v))]
    [(? text-content? t) (log-info "~aText: ~a\n" indent-str (text-content-text t))]
    [_ (log-info "~aUnknown command type: ~a\n" indent-str cmd)]))

;; @function pretty-print-hash
;; @description Pretty prints a hash table
;; @param hash The hash table to print
;; @param indent The current indentation level
(define (pretty-print-hash hash indent)
  (define indent-str (make-string indent #\space))
  (for ([(key value) (in-hash hash)])
    (log-info "~a~a: " indent-str key)
    (match value
      [(? hash?)
       (log-info "\n")
       (pretty-print-hash value (+ indent 2))]
      [(? list?)
       (log-info "\n")
       (for ([item value])
         (log-info "~a  - ~a\n" indent-str item))]
      [_ (log-info "~a\n" value)])))

;; Cache management
(define variable-cache (make-hash))
(define expression-cache (make-hash))

(define (clear-caches!)
  (hash-clear! variable-cache)
  (hash-clear! expression-cache))

(define (with-clean-caches thunk)
  (dynamic-wind clear-caches! thunk clear-caches!))

;; Memory management
(define agent-states (make-hash))

(define (cleanup-agent-states!)
  (let ([current-time (current-seconds)])
    (for ([(id state) (in-hash agent-states)])
      (when (> (- current-time (agent-state-last-access state)) 3600)
        (hash-remove! agent-states id)))))

(define (touch-agent-state! state)
  (set-agent-state-last-access! state (current-seconds)))

;; Environment utilities
(define (make-scope parent-env)
  (make-environment parent-env))

;; @function image-path->base64
;; @description Converts an image path to base64 encoding if it's a local file
;; @param url The image URL or file path
;; @return Either the original URL or a base64 data URL with MIME type
(define (image-path->base64 url)
  (cond
    ;; If it's already a data URL, return as is
    [(string-prefix? url "data:image/") url]

    ;; If it's an HTTP(S) URL, return as is
    [(or (string-prefix? url "http://") (string-prefix? url "https://")) url]

    ;; Check if it's a local file path
    [else
     ;; Use our resolve-file-path function to try different paths
     (define path-str (resolve-file-path url))

     (if path-str
         (with-handlers ([exn:fail? (λ (e)
                                      (log-error "Error reading image file: ~a" (exn-message e))
                                      url)])
           ;; Convert path string to path object
           (define path (string->path path-str))

           ;; Read the file and convert directly to base64 (no streaming)
           (define file-bytes (file->bytes path))
           (define base64-str (bytes->string/utf-8 (base64-encode file-bytes #"")))

           ;; Properly handle file extension which could be a byte string or string
           (define extension (path-get-extension path))
           (define extension-str
             (if (bytes? extension)
                 (bytes->string/utf-8 extension)
                 extension))

           ;; Determine MIME type from file extension string
           (define mime-type
             (case (string->symbol (substring extension-str 1))
               [(png) "image/png"]
               [(jpg jpeg) "image/jpeg"]
               [(gif) "image/gif"]
               [(webp) "image/webp"]
               [else "application/octet-stream"]))

           ;; Return data URL
           (format "data:~a;base64,~a" mime-type base64-str))

         ;; If file doesn't exist, return the original URL
         (begin
           (log-warning "Image file not found: ~a" url)
           url))]))

;; Unit tests
(module+ test
  (require rackunit
           racket/file)

  (test-case "Profiling"
    (parameterize ([enable-profiling? #t])
      (with-profiling test (sleep 0.1))
      (check-not-exn (λ ()
                       (parameterize ([current-output-port (open-output-string)])
                         (print-profile-report))))))

  (test-case "Cache Management"
    (clear-caches!)
    (check-equal? (hash-count variable-cache) 0)
    (check-equal? (hash-count expression-cache) 0)

    (check-not-exn (λ () (with-clean-caches (λ () (void))))))

  (test-case "Memory Management"
    (define test-state (agent-state "test" (make-hash) '() 0))
    (check-not-exn (λ () (touch-agent-state! test-state)))
    (check-not-exn (λ () (cleanup-agent-states!))))

  (test-case "Error Handling"
    ;; Test format-error-message
    (define test-error (exn:fail "Test error" (current-continuation-marks)))
    (check-pred string? (format-error-message test-error #f))
    (check-pred string? (format-error-message "String error" #f))

    ;; Test with-error-handling success case
    (define result (with-error-handling (λ () "success") #f))
    (check-equal? result "success"))

  (test-case "Colored Text"
    ;; Test various color options
    (check-pred string? (colored-text "test" 'red))
    (check-pred string? (colored-text "test" 'green))
    (check-pred string? (colored-text "test" 'blue))
    (check-pred string? (colored-text "test" 'yellow))
    (check-pred string? (colored-text "test" 'unknown)))

  (test-case "Debug Print"
    ;; Should not throw exceptions (capture stdout to avoid test runner issues)
    (parameterize ([enable-debug-output? #t]
                   [current-output-port (open-output-string)])
      (check-not-exn (λ () (debug-print "Test: ~a" "value"))))

    (parameterize ([enable-debug-output? #f])
      (check-not-exn (λ () (debug-print "Test: ~a" "value")))))

  (test-case "Hash Value Utilities"
    (define test-hash (hash 'key1 "value1" "key2" "value2"))

    ;; Test symbol key lookup
    (check-equal? (get-hash-value test-hash 'key1 "default") "value1")

    ;; Test string key lookup
    (check-equal? (get-hash-value test-hash "key2" "default") "value2")

    ;; Test cross-type lookup (symbol key, string value)
    (check-equal? (get-hash-value test-hash "key1" "default") "value1")

    ;; Test cross-type lookup (string key, symbol value)
    (check-equal? (get-hash-value test-hash 'key2 "default") "value2")

    ;; Test missing key
    (check-equal? (get-hash-value test-hash 'missing "default") "default")

    ;; Test null hash
    (check-equal? (get-hash-value #f 'key "default") "default"))

  (test-case "Environment Utilities"
    (define env (make-environment #f))
    (define scope (make-scope env))
    (check-pred environment? scope))

  (test-case "Patch Mode Application"
    (define env (make-environment #f))
    (define toml-data (hash 'patch #t))

    ;; Test with patch enabled in TOML
    (define result1 (apply-patch-mode-if-enabled "base message" toml-data env))
    (check-true (string-contains? result1 "base message"))
    (check-true (string-contains? result1 patch-mode-directive))

    ;; Test without patch enabled
    (define result2 (apply-patch-mode-if-enabled "base message" (hash) env))
    (check-equal? result2 "base message"))

  (test-case "File Path Resolution"
    ;; Test with non-existent relative file
    (check-false (resolve-file-path "non-existent-file.txt")))

  (test-case "Image Path to Base64"
    ;; Test with non-existent file (should handle gracefully)
    (check-equal? (image-path->base64 "/non/existent/image.png") "/non/existent/image.png"))

  (test-case "Context Error Handling"
    ;; Test raise-context-error
    (check-exn exn:fail:context? (λ () (raise-context-error "Test context error: ~a" "details"))))

  (test-case "Mixed Content Formatting"
    ;; Test with simple string list
    (define content-list (list "Hello" " " "world"))
    (check-pred string? (format-mixed-content content-list))

    ;; Test with empty list
    (check-equal? (format-mixed-content '()) "")

    ;; Test with single string
    (check-equal? (format-mixed-content "single string") "single string")

    ;; Test with mixed content types
    (define mixed-list (list "text" 123 'symbol))
    (check-pred string? (format-mixed-content mixed-list)))

  ;; Additional comprehensive tests for utils functionality

  (test-case "Error Message Formatting"
    ;; Test with exception
    (define test-exn (exn:fail "Test error" (current-continuation-marks)))
    (define error-msg (format-error-message test-exn #f))
    (check-true (string-contains? error-msg "Test error"))

    ;; Test with string (disable colors for predictable output)
    (parameterize ([current-environment-variables
                    (environment-variables-copy (current-environment-variables))])
      (environment-variables-set! (current-environment-variables) #"NO_COLOR" #"1")
      (define str-msg (format-error-message "Simple error" #f))
      (check-equal? str-msg "Error: Simple error"))

    ;; Test with debug mode
    (define debug-msg (format-error-message test-exn #t))
    (check-true (string-contains? debug-msg "Test error")))

  (test-case "Error Display Function"
    ;; Test error display doesn't throw (redirect both stdout and stderr)
    (check-not-exn (λ ()
                     (parameterize ([current-error-port (open-output-string)]
                                    [current-output-port (open-output-string)])
                       (display-error "test error" #f))))
    (check-not-exn (λ ()
                     (parameterize ([current-error-port (open-output-string)]
                                    [current-output-port (open-output-string)])
                       (display-error (exn:fail "test" (current-continuation-marks)) #t)))))

  (test-case "Error Handling Wrapper"
    ;; Test successful execution
    (define result1 (with-error-handling (λ () "success") #f))
    (check-equal? result1 "success")

    ;; Note: Cannot test error case as with-error-handling calls (exit 1) on errors
    ;; which would terminate the test process. This is the intended behavior for
    ;; production use.
    ) ; Close the test-case

  (test-case "Colored Text Function"
    ;; Test different color options
    (check-pred string? (colored-text "test" 'red))
    (check-pred string? (colored-text "test" 'green))
    (check-pred string? (colored-text "test" 'blue))
    (check-pred string? (colored-text "test" 'bold))
    (check-pred string? (colored-text "test" 'unknown))

    ;; Test that result contains original text
    (define colored (colored-text "hello" 'red))
    (check-true (string-contains? colored "hello")))

  (test-case "Profiling Functionality"
    ;; Test profiling wrapper
    (parameterize ([enable-profiling? #t])
      (define result (with-profiling "test-operation" "result"))
      (check-equal? result "result"))

    ;; Test without profiling
    (parameterize ([enable-profiling? #f])
      (define result (with-profiling "test-operation" "result"))
      (check-equal? result "result"))

    ;; Test profile report (capture stdout to avoid test runner issues)
    (check-not-exn (λ ()
                     (parameterize ([current-output-port (open-output-string)])
                       (print-profile-report)))))

  (test-case "AST Pretty Printing"
    ;; Test with minimal AST
    (define test-ast (llm-md-file '()))
    (check-not-exn (λ () (pretty-print-ast test-ast))))

  (test-case "Debug Output Parameter"
    ;; Test parameter manipulation
    (parameterize ([enable-debug-output? #t])
      (check-true (enable-debug-output?)))

    (parameterize ([enable-debug-output? #f])
      (check-false (enable-debug-output?))))

  (test-case "Profiling Parameter"
    ;; Test parameter manipulation
    (parameterize ([enable-profiling? #t])
      (check-true (enable-profiling?)))

    (parameterize ([enable-profiling? #f])
      (check-false (enable-profiling?))))

  (test-case "Cache Management"
    ;; Test cache operations don't error
    (check-not-exn (λ () (clear-caches!)))

    ;; Test with-clean-caches
    (define result (with-clean-caches (λ () "clean result")))
    (check-equal? result "clean result"))

  (test-case "Agent State Management"
    ;; Test cleanup doesn't error
    (check-not-exn (λ () (cleanup-agent-states!)))

    ;; Test touch operation with mock agent state
    (define mock-state (agent-state "test-agent" 'running (make-hash) '()))
    (check-not-exn (λ () (touch-agent-state! mock-state))))

  (test-case "Root Directory Parameter"
    ;; Test parameter manipulation
    (define original-dir (current-root-directory))
    (parameterize ([current-root-directory "/tmp"])
      (check-equal? (current-root-directory) "/tmp"))

    ;; Ensure original is restored
    (check-equal? (current-root-directory) original-dir))

  (test-case "File Path Resolution - Extended"
    ;; Test with non-existent absolute path (should return #f)
    (define abs-path "/non/existent/path.txt")
    (check-false (resolve-file-path abs-path))

    ;; Test with non-existent relative path (should return #f)
    (define rel-path "non-existent-file.txt")
    (check-false (resolve-file-path rel-path)))

  (test-case "Hash Value Utilities - Extended"
    ;; Test with nested hash access
    (define nested-hash (hash 'level1 (hash 'level2 "nested-value")))
    (check-equal? (get-hash-value nested-hash 'level1 "default") (hash 'level2 "nested-value"))

    ;; Test with boolean values
    (define bool-hash (hash 'true-val #t 'false-val #f))
    (check-true (get-hash-value bool-hash 'true-val "default"))
    (check-false (get-hash-value bool-hash 'false-val "default"))

    ;; Test with number values
    (define num-hash (hash 'number 42))
    (check-equal? (get-hash-value num-hash 'number 0) 42))

  (test-case "Patch Mode Application - Extended"
    (define env (make-environment #f))

    ;; Test with string key in TOML
    (define toml-str-key (hash "patch" #t))
    (define result1 (apply-patch-mode-if-enabled "base" toml-str-key env))
    (check-true (string-contains? result1 patch-mode-directive))

    ;; Test with patch disabled
    (define toml-disabled (hash 'patch #f))
    (define result2 (apply-patch-mode-if-enabled "base" toml-disabled env))
    (check-equal? result2 "base")

    ;; Test with patch in environment
    (set-variable! "patch" #t env)
    (define result3 (apply-patch-mode-if-enabled "base" (hash) env))
    (check-true (string-contains? result3 patch-mode-directive)))

  (test-case "Base64 Image Conversion - Error Cases"
    ;; Test with invalid file paths (should return original URL, not throw)
    (check-equal? (image-path->base64 "") "")
    (check-equal? (image-path->base64 "/invalid/path/image.png") "/invalid/path/image.png"))

  (test-case "Context Error with Multiple Arguments"
    ;; Test raise-context-error with format args
    (check-exn exn:fail:context? (λ () (raise-context-error "Error ~a: ~a" "code" 500)))

    ;; Test with single argument
    (check-exn exn:fail:context? (λ () (raise-context-error "Simple error"))))

  (test-case "Environment Scope Creation"
    ;; Test with different environment states
    (define parent-env (make-environment #f))
    (set-variable! "parent-var" "parent-value" parent-env)

    (define child-scope (make-scope parent-env))
    (check-pred environment? child-scope)

    ;; Test that child can access parent variables
    (check-equal? (lookup-variable "parent-var" child-scope) "parent-value"))

  (test-case "Mixed Content with Complex Structures"
    ;; Test with hash tables
    (define hash-content (list (hash 'type "text") "regular string"))
    (check-pred string? (format-mixed-content hash-content))

    ;; Test with nested lists
    (define nested-content (list "outer" (list "inner1" "inner2")))
    (check-pred string? (format-mixed-content nested-content))

    ;; Test with boolean values
    (define bool-content (list #t #f "text"))
    (check-pred string? (format-mixed-content bool-content))))
