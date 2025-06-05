#lang racket

;; Module: evaluation.rkt
;; Description:
;;   This module provides functions to evaluate a parsed LLM‑MD AST in a given
;;   interpreter environment and produce a conversation struct. The evaluation
;;   function extracts the system message from the TOML context data (if present)
;;   under the key "system_message" and otherwise falls back to a default system
;;   message. Additionally, the module provides a function to serialize the resulting
;;   conversation struct to JSON.

(require racket/contract
         racket/match
         racket/format
         racket/file
         racket/path
         racket/pretty
         racket/exn
         json
         racket/list
         rackunit
         toml
         "../logging.rkt"
         "../parser/ast.rkt" ; Defines llm-md-file? and other AST predicates
         "../parser/parser.rkt" ; For parse-llm-md
         "context.rkt" ; Provides with-new-context and current-context parameter
         "interpreter.rkt" ; Provides interpret-message, interpret-agent-chain, etc.
         "agent-definitions.rkt"
         "../llms/api.rkt" ; Defines conversation struct, conversation? predicate, and make-conversation
         "../llms/custom-providers.rkt"
         "constants.rkt"
         "environment.rkt" ; Provides environment? and make-environment
         "types.rkt" ; Provides type predicates
         "utils.rkt")

(provide (contract-out [evaluate-llm-md
                        (->* (llm-md-file? environment?)
                             (#:input-content (or/c string? #f))
                             (values conversation? environment?))]
                       [conversation->json (-> conversation? string?)]
                       [append-user-response
                        (->* (conversation? (or/c string? (listof (or/c string? list? hash?))))
                             (#:username string?)
                             conversation?)]))

;; Default system message when no TOML context message is defined.
(define default-system-message "You are a helpful AI assistant.")

;; Function to parse a TOML file
(define (parse-toml-file path)
  (if (file-exists? path)
      (with-handlers ([exn:fail? (lambda (e)
                                   (log-error "TOML parse error in context message: ~a"
                                              (exn-message e))
                                   (context-message (hash)))])
        (define content (file->string path))
        (log-debug "Reading TOML content from ~a" path)
        (with-input-from-string content (λ () (parse-toml (current-input-port)))))
      (begin
        (log-debug "TOML file not found: ~a" path)
        (make-hash))))

;; Function to read global config from ~/.llmmdrc
(define (read-global-config)
  (define config-path (build-path (find-system-path 'home-dir) ".llmmdrc"))
  (log-debug "Checking for global config at: ~a" config-path)
  (if (file-exists? config-path)
      (begin
        (log-info "Found global config at: ~a" config-path)
        (parse-toml-file config-path))
      (begin
        (log-debug "No global config found at: ~a" config-path)
        (make-hash))))

;; Function to parse a context file and return its TOML data
(define (read-context-file path)
  (log-debug "read-context-file: Called for path: ~s" path)
  (define file-path (resolve-file-path path)) ; resolve-file-path is in src/interpreter/utils.rkt
  (log-debug "read-context-file: Resolved path for '~s' to '~s'" path file-path)

  (if file-path
      (with-handlers
          ([#t ; Catch any error, not just exn:fail?
            (lambda (e)
              (log-error
               "!!! CRITICAL ERROR during read-context-file for ~a (resolved: ~a): ~s. Stacktrace: ~a"
               path
               file-path
               (exn-message e)
               (exn->string e)) ; Log full stacktrace
              (make-hash))]) ; Return empty hash to allow continuation if possible
        (log-info "Parsing context file: ~a (exists: ~s)" file-path (file-exists? file-path))

        (log-debug "read-context-file: Attempting to read content of ~s into string..." file-path)
        (define content (file->string file-path))
        (log-debug "read-context-file: Successfully read ~a chars from ~s. Content (first 200): ~s"
                   (string-length content)
                   file-path
                   (substring content 0 (min 200 (string-length content))))

        (log-debug "read-context-file: About to call parse-llm-md for the content of ~s" file-path)
        (define-values (ast start end)
          (with-input-from-string content (lambda () (parse-llm-md (current-input-port)))))
        (log-debug "read-context-file: Successfully parsed AST from ~s" file-path)

        (define context-msg
          (let ([contexts (filter context-message? (llm-md-file-messages ast))])
            (and (pair? contexts) (first contexts))))
        (if context-msg
            (begin
              (log-debug "Found context message in file: ~a" file-path)
              (context-message-toml-data context-msg))
            (begin
              (log-debug "No context message found in file: ~a" file-path)
              (make-hash))))
      (begin
        (log-error "Context file not found (original path: ~a, resolved: ~s)" path file-path)
        (make-hash))))

;; Function to process context files
(define (process-context-files context-value)
  (log-debug "Processing context value: ~a" context-value)

  ;; Use parameterize to temporarily set root directory to current directory
  ;; when resolving context file paths
  (parameterize ([current-root-directory (current-directory)])
    (cond
      [(string? context-value)
       (log-debug "Context is a single file path")
       (list (read-context-file context-value))]
      [(list? context-value)
       (log-debug "Context is a list of file paths")
       (map read-context-file context-value)]
      [else
       (log-debug "Context value is not a string or list, ignoring")
       '()])))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Function: evaluate-llm-md
;;
;; @description
;;   Evaluates a parsed LLM‑MD file (AST) in the provided interpreter environment.
;;   It populates an environment with context variables and interprets messages.
;;
;; @param ast A parsed LLM‑MD file (llm-md-file?)
;; @param initial-env The initial interpreter environment (environment?), typically
;;                    containing CLI-set values for llm-provider and llm-model.
;; @return (values conversation? environment?)
;;          A conversation? struct and the populated environment?.
(define (evaluate-llm-md ast initial-env #:input-content [input-content #f])
  (unless (llm-md-file? ast)
    (error 'evaluate-llm-md "Expected llm-md-file? instance, got: ~v" ast))

  (with-new-context
   "global"
   (lambda ()
     (with-handlers ([exn:fail? (lambda (e)
                                  (log-error "Error during LLM-MD evaluation: ~a\nStacktrace:\n~a"
                                             (exn-message e)
                                             (exn->string e))
                                  (values (make-conversation '() "Error in evaluation")
                                          (or initial-env (make-environment))))]
                     [exn? (lambda (e)
                             (log-error
                              "Unexpected Racket error during LLM-MD evaluation: ~a\nStacktrace:\n~a"
                              (exn-message e)
                              (exn->string e))
                             (values (make-conversation '() "Unexpected error in evaluation")
                                     (or initial-env (make-environment))))])
       (log-debug "evaluate-llm-md: Entered top-level thunk.")
       (define populated-env (execution-context-variables (current-execution-context)))
       (log-debug "evaluate-llm-md: Initial populated-env (from execution-context) obtained.")

       ;; --- Stage 1: Base Environment Setup ---
       (log-debug "evaluate-llm-md: Stage 1 - Base Environment Setup")
       (when input-content
         (log-info "Defining 'input' variable in populated-env with: ~s" input-content)
         (define-variable! "input" input-content populated-env))

       ;; --- Stage 2: Load File-Based Configurations (Global, Main TOML) ---
       (log-debug "evaluate-llm-md: Stage 2 - Load Global and Main TOML Configs")
       (log-debug "Loading global configuration into populated-env")
       (define global-config (read-global-config))
       (for ([(key value) (in-hash global-config)])
         (let ([var-name (if (symbol? key)
                             (symbol->string key)
                             key)])
           (log-debug "Defining global variable in populated-env: ~a = ~s" var-name value)
           (define-variable! var-name value populated-env)))

       (define main-context-msg
         (let ([contexts (filter context-message? (llm-md-file-messages ast))])
           (and (pair? contexts) (first contexts))))
       (define main-toml-data
         (if main-context-msg
             (context-message-toml-data main-context-msg)
             (make-hash)))
       (log-debug "evaluate-llm-md: Main TOML data extracted from AST.")

       ;; --- Stage 3: Early `root-dir` Processing (from main file's TOML) ---
       (log-debug "evaluate-llm-md: Stage 3 - Early 'root-dir' processing from main TOML")
       (define root_dir_from_main_toml (get-hash-value main-toml-data "root-dir" #f))
       (when (and root_dir_from_main_toml (string? root_dir_from_main_toml))
         (log-info
          "Found 'root-dir' in main TOML: ~s. Attempting to set current-root-directory parameter."
          root_dir_from_main_toml)
         (let* ([base-for-main-file-root-dir
                 (current-root-directory)] ; Could be CWD or set by CLI/parent
                [new-abs-root-for-main-file
                 (path->string (simplify-path (if (relative-path? root_dir_from_main_toml)
                                                  (build-path base-for-main-file-root-dir
                                                              root_dir_from_main_toml)
                                                  (string->path root_dir_from_main_toml))
                                              #f))])
           (if (directory-exists? new-abs-root-for-main-file)
               (begin
                 (current-root-directory new-abs-root-for-main-file)
                 (log-info "Parameter 'current-root-directory' set by main TOML to: ~s"
                           new-abs-root-for-main-file))
               (log-error
                "Path from main TOML 'root-dir' ('~s' resolved from '~s' to '~s') is not a valid directory. Parameter 'current-root-directory' not changed from '~s'."
                root_dir_from_main_toml
                base-for-main-file-root-dir
                new-abs-root-for-main-file
                (current-root-directory)))))
       (log-debug
        "evaluate-llm-md: Early 'root-dir' processing complete. current-root-directory is now: ~s"
        (current-root-directory))

       ;; --- Stage 4: Load Nested Contexts (using potentially updated current-root-directory) ---
       (log-debug "evaluate-llm-md: Stage 4 - Load Nested Contexts")
       (define main-context-file-spec (get-hash-value main-toml-data "context" #f))
       (when main-context-file-spec
         (log-info "Found 'context' key in main context message: ~a. Processing nested contexts."
                   main-context-file-spec)
         (define context-configs
           (process-context-files
            main-context-file-spec)) ; process-context-files now uses the dynamic current-root-directory
         (for ([config context-configs])
           (for ([(key value) (in-hash config)])
             (define var-name-str
               (if (symbol? key)
                   (symbol->string key)
                   (if (string? key)
                       key
                       (format "~s" key))))
             (if (string=? var-name-str "context")
                 (log-warning
                  "Skipping 'context' key from nested context file '~a' to prevent recursion."
                  (cond
                    [(string? main-context-file-spec) main-context-file-spec]
                    [(and (list? main-context-file-spec) (pair? main-context-file-spec))
                     (car main-context-file-spec)]
                    [else "unknown"]))
                 (begin
                   (log-debug "Defining variable from nested context in populated-env: ~a = ~s"
                              var-name-str
                              value)
                   (define-variable! var-name-str value populated-env))))))

       ;; --- Stage 5: Load Local Main Context Variables (excluding 'context' and 'root-dir') ---
       (log-debug "evaluate-llm-md: Stage 5 - Load Local Main Context Variables")
       (log-debug
        "Defining local context variables from main file in populated-env (excluding 'context' and 'root-dir')")
       (for ([(key value) (in-hash main-toml-data)])
         (define var-name
           (if (symbol? key)
               (symbol->string key)
               key))
         (unless (or (equal? var-name "context") (equal? var-name "root-dir"))
           (log-debug "Defining local variable from main TOML in populated-env: ~a = ~s"
                      var-name
                      value)
           (define-variable! var-name value populated-env)))
       (log-debug "evaluate-llm-md: All file-based configurations loaded into populated-env.")

       ;; --- Stage 6: Determine Effective Provider and Model (CLI Override Logic) ---
       (log-debug "evaluate-llm-md: Stage 6 - Determine Effective Provider and Model")
       (define cli-provider-str (lookup-variable/default "llm-provider" initial-env #f))
       (define cli-model-urn (lookup-variable/default "llm-model" initial-env #f))

       (define file-provider-str (lookup-variable/default "llm-provider" populated-env #f))
       (define file-model-urn (lookup-variable/default "model" populated-env #f))

       (define effective-provider-str (if cli-provider-str cli-provider-str file-provider-str))
       (define effective-model-urn (if cli-model-urn cli-model-urn file-model-urn))

       (when effective-provider-str
         (log-info "Effective provider set to: ~s (CLI: ~s, File: ~s)"
                   effective-provider-str
                   cli-provider-str
                   file-provider-str)
         (define-variable! "llm-provider" effective-provider-str populated-env))
       (when effective-model-urn
         (log-info "Effective model URN set to: ~s (CLI: ~s, File: ~s)"
                   effective-model-urn
                   cli-model-urn
                   file-model-urn)
         (define-variable! "llm-model" effective-model-urn populated-env))
       (log-debug "evaluate-llm-md: Effective provider and model determined and set.")

       ;; --- Stage 7: Process Other Special Context Variables (Custom Providers) ---
       (log-debug "evaluate-llm-md: Stage 7 - Process Custom Providers from main TOML")
       (when main-context-msg
         (log-debug "Extracting custom providers from main TOML data.")
         (with-handlers ([exn:fail? (lambda (e)
                                      (log-error "Error registering custom providers: ~a"
                                                 (exn-message e))
                                      #f)])
           (extract-providers-from-context main-toml-data)))
       (log-debug "evaluate-llm-md: Custom providers processed.")

       ;; --- Stage 8: Associate Parameters with Models ---
       (log-debug "evaluate-llm-md: Stage 8 - Associate Parameters with Models")
       (define file_top_level_parameters (lookup-variable/default "parameters" populated-env #f))
       (define file_models_array (lookup-variable/default "models" populated-env '()))

       (if cli-model-urn ; If CLI specified a model
           (log-info
            "CLI model '~s' is active. Top-level file 'parameters' will be ignored for it unless explicitly matched in a [[models]] entry with the same URN."
            cli-model-urn)
           (when (and
                  effective-model-urn
                  (string? effective-model-urn) ; If no CLI model, file's default model is effective
                  (hash? file_top_level_parameters)
                  (not (hash-empty? file_top_level_parameters))
                  (regexp-match? #rx"^urn:llm:" effective-model-urn))
             (log-info "Applying top-level file 'parameters' to file-defined default model '~s'"
                       effective-model-urn)
             (let ([match (regexp-match #rx"^urn:llm:([^:]+):(.*)$" effective-model-urn)])
               (when match
                 (let ([model-name-from-urn (list-ref match 2)])
                   (unless (string=? model-name-from-urn "")
                     (set-model-parameters! model-name-from-urn file_top_level_parameters)))))))

       (when (and (list? file_models_array) (not (null? file_models_array)))
         (log-debug "Processing 'models' array from context for aliases and specific parameters.")
         (for ([model-def file_models_array])
           (when (hash? model-def)
             (with-handlers ([exn:fail?
                              (lambda (e)
                                (log-error "Error processing model definition from 'models' array: ~a"
                                           (exn-message e)))])
               (define model-alias-name (get-hash-value model-def "name" #f))
               (define model-urn-val (get-hash-value model-def "urn" #f))
               (define model-specific-params (get-hash-value model-def "parameters" #f))
               (when (and model-alias-name model-urn-val)
                 (log-debug "Defining model alias in populated-env: ~a = ~s"
                            model-alias-name
                            model-urn-val)
                 (define-variable! model-alias-name model-urn-val populated-env)
                 (when (and (hash? model-specific-params)
                            (not (hash-empty? model-specific-params))
                            (regexp-match? #rx"^urn:llm:" model-urn-val))
                   (let ([match (regexp-match #rx"^urn:llm:([^:]+):(.*)$" model-urn-val)])
                     (when match
                       (let ([model-id-for-params (list-ref match 2)])
                         (unless (string=? model-id-for-params "")
                           (log-info
                            "Associating 'parameters' from 'models' array entry for alias '~a' with model ~s (URN ~s)"
                            model-alias-name
                            model-id-for-params
                            model-urn-val)
                           (set-model-parameters! model-id-for-params model-specific-params)))))))))))
       (log-debug "evaluate-llm-md: Model parameters associated.")

       ;; --- Stage 9: Finalize System Message and Interpret Messages ---
       (log-debug "evaluate-llm-md: Stage 9 - Finalize System Message and Interpret Messages")
       (define patch-mode-enabled? (get-hash-value main-toml-data "patch" #f))
       (define base-system-msg
         (if main-context-msg
             (let ([system-value (get-hash-value main-toml-data "system" "")]
                   [system-message-value (get-hash-value main-toml-data "system_message" "")])
               (cond
                 [(and (string? system-value) (not (string=? system-value ""))) system-value]
                 [(and (string? system-message-value) (not (string=? system-message-value "")))
                  system-message-value]
                 [else default-system-message]))
             default-system-message))
       (define system-msg
         (if patch-mode-enabled?
             (string-append base-system-msg "\n\n" patch-mode-directive)
             base-system-msg))
       (log-debug "System message determined: ~a..."
                  (substring system-msg 0 (min 50 (string-length system-msg))))

       (when main-context-msg
         (register-agent-from-context main-toml-data populated-env))

       (log-debug "Processing non-context (agent) messages.")
       (define (message-hashes)
         (for/list ([msg (llm-md-file-messages ast)]
                    [idx (in-naturals)] ; For logging index
                    #:when (not (context-message? msg)))
           (log-debug "evaluate-llm-md -> message-hashes: Processing message #~a: ~s"
                      idx
                      (if (agent-message? msg)
                          (agent-message-agent-chain msg)
                          msg))
           (define result
             (with-handlers
                 ([exn?
                   (lambda (e)
                     (log-error
                      "evaluate-llm-md -> message-hashes: ERROR in interpret-message for msg #~a: ~a. Stack: ~a"
                      idx
                      (exn-message e)
                      (exn->string e))
                     (list "error-in-interpret-message"
                           (format "Error interpreting message %s" idx)))])
               (interpret-message msg populated-env)))
           (log-debug "evaluate-llm-md -> message-hashes: Result for message #~a: ~s"
                      idx
                      (if (list? result)
                          (take result 2)
                          result))
           (let* ([agent-part (if (list? result)
                                  (first result)
                                  result)]
                  [content-part (if (and (list? result) (pair? (rest result)))
                                    (second result)
                                    "")])
             (define role
               (cond
                 [(list? agent-part) (string-downcase (car agent-part))]
                 [(symbol? agent-part) (string-downcase (symbol->string agent-part))]
                 [else (string-downcase (format "~a" agent-part))]))
             (define processed-content
               (cond
                 [(and (list? content-part)
                       (ormap (λ (item)
                                (or (and (list? item) (eq? (car item) 'image))
                                    (and (hash? item)
                                         (or (equal? (hash-ref item 'type #f) "image")
                                             (equal? (hash-ref item 'type #f) "image_url")))))
                              content-part))
                  content-part]
                 [(list? content-part)
                  (string-join (map (lambda (x)
                                      (if (string? x)
                                          x
                                          (format "~a" x)))
                                    (flatten content-part))
                               " ")]
                 [(string? content-part) content-part]
                 [else (format "~a" content-part)]))
             (hash 'role role 'content processed-content))))

       (log-debug
        "evaluate-llm-md: Finished evaluating llm-md. Returning conversation and populated environment.") ; This is the last line you saw

       ;; --- Start of more detailed logging for the critical section ---
       (log-debug "evaluate-llm-md: About to call the (message-hashes) thunk.")
       (define messages-list-val #f)
       (with-handlers
           ([exn?
             (lambda (e)
               (log-error
                "evaluate-llm-md: CRITICAL ERROR during (message-hashes) thunk execution: ~a. Stack: ~a"
                (exn-message e)
                (exn->string e))
               (set! messages-list-val
                     (list (hash 'role
                                 "error"
                                 'content
                                 (format "Error in message-hashes thunk: %s" (exn-message e))))))])
         (set! messages-list-val (message-hashes))) ; Execute the thunk
       (log-debug
        "evaluate-llm-md: (message-hashes) thunk call completed. Result has ~a items. First item (if any): ~s"
        (length messages-list-val)
        (if (pair? messages-list-val)
            (car messages-list-val)
            "empty-list"))

       (log-debug "evaluate-llm-md: System message for make-conversation is (first 100 chars): ~s"
                  (substring system-msg 0 (min 100 (string-length system-msg))))

       (log-debug "evaluate-llm-md: About to call make-conversation.")
       (define returned-conversation-val #f)
       (with-handlers
           ([exn?
             (lambda (e)
               (log-error "evaluate-llm-md: CRITICAL ERROR during make-conversation: ~a. Stack: ~a"
                          (exn-message e)
                          (exn->string e))
               (set! returned-conversation-val
                     (make-conversation '()
                                        (format "Error in make-conversation: %s" (exn-message e)))))])
         (set! returned-conversation-val (make-conversation messages-list-val system-msg)))
       (log-debug "evaluate-llm-md: make-conversation call completed.")

       (define conversation-log-str
         (with-handlers ([exn? (lambda (e)
                                 (format "ERROR formatting conversation for log: ~a"
                                         (exn-message e)))])
           (format "~s" returned-conversation-val)))
       (log-debug "returned conversation (as string for logging): ~a"
                  conversation-log-str) ; This is the log that was missing

       (log-debug
        "evaluate-llm-md: About to return values from evaluate-llm-md. Conversation is conversation?: ~s. Populated-env is environment?: ~s"
        (conversation? returned-conversation-val)
        (environment? populated-env))
       (values returned-conversation-val populated-env)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Function: conversation->json
;;
;; @description
;;   Converts a conversation struct into a JSON string with keys "messages" and
;;   "system_message". Ensures all image elements are properly serialized.
;;
;; @param conv A conversation struct (conversation?)
;; @return A string? containing the JSON representation of conv.
;;
(define (conversation->json conv)
  (unless (conversation? conv)
    (error 'conversation->json "Expected conversation? instance, got: ~v" conv))

  ;; Process messages to ensure any 'image symbols are converted to serializable format
  (define processed-messages
    (for/list ([msg (conversation-messages conv)])
      (define role (hash-ref msg 'role))
      (define content (hash-ref msg 'content))

      ;; If content is a list that might contain 'image elements, process it
      (define processed-content
        (if (list? content)
            (for/list ([item content])
              (cond
                ;; Convert SXML image to hash format
                [(and (list? item) (eq? (car item) 'image))
                 (let* ([attrs (cadr item)]
                        [url-attr (assoc 'url attrs)]
                        [url-orig (and url-attr (cadr url-attr))]
                        [alt-attr (assoc 'alt attrs)]
                        [alt-text (and alt-attr
                                       (cadr alt-attr)
                                       (not (string=? (cadr alt-attr) ""))
                                       (cadr alt-attr))]
                        [title-attr (assoc 'title attrs)]
                        [title-text (and title-attr (cadr title-attr))])
                   ;; Create a serializable hash
                   (hash 'type
                         "image_reference"
                         'url
                         (or url-orig "")
                         'alt
                         (or alt-text "Image")
                         'title
                         (or title-text "")))]

                ;; Already in hash format
                [(and (hash? item)
                      (or (equal? (hash-ref item 'type #f) "image")
                          (equal? (hash-ref item 'type #f) "image_url")))
                 item]

                ;; Other types
                [else item]))

            ;; Not a list, return as is
            content))

      ;; Create a new message hash with processed content
      (hash 'role role 'content processed-content)))

  ;; Now create JSON with processed messages
  (jsexpr->string
   (hash 'messages processed-messages 'system_message (conversation-system-message conv))))

;; @function append-user-response
;; @description Appends a user response to an existing conversation with proper header
;; @param conv A conversation struct to append to
;; @param content The user message content to append
;; @param username Optional username (defaults to "user")
;; @return A new conversation with the appended user message
(define/contract (append-user-response conv content #:username [username "user"])
  (->* (conversation? (or/c string? (listof (or/c string? list? hash?))))
       (#:username string?)
       conversation?)

  (unless (conversation? conv)
    (error 'append-user-response "Expected conversation? instance, got: ~v" conv))

  ;; Create new message hash with user role and provided content
  (define new-message (hash 'role "user" 'content content))

  ;; Create new conversation with appended message
  (make-conversation (append (conversation-messages conv) (list new-message))
                     (conversation-system-message conv)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Unit Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit
           "../parser/parser.rkt")

  ;; Create a dummy context message containing TOML data with a system_message key.
  (define dummy-context (context-message (hash "system_message" "System override message")))

  ;; Create a dummy agent message.
  (define dummy-msg
    (agent-message (agent-chain (list (agent-element (agent (agent-id "User")) #f #f)))
                   (list (text-content "Hello, world!"))))

  ;; Dummy AST containing one context and one agent message.
  (define dummy-ast (llm-md-file (list dummy-context dummy-msg)))

  ;; Create a simple environment.
  (define dummy-env (make-environment))

  (test-case "evaluate-llm-md returns a conversation with context system message"
    (define-values (conv env) (evaluate-llm-md dummy-ast dummy-env))
    (check-true (conversation? conv))
    (check-equal? (conversation-system-message conv) "System override message")
    (check-true (list? (conversation-messages conv)))
    (check-true (> (length (conversation-messages conv)) 0))
    (for-each (lambda (msg)
                (check-true (hash? msg))
                (check-true (hash-has-key? msg 'role))
                (check-true (hash-has-key? msg 'content)))
              (conversation-messages conv)))

  (test-case "evaluate-llm-md uses default system message when no context present"
    (define ast-no-context (llm-md-file (list dummy-msg))) ; No context messages.
    (define-values (conv env) (evaluate-llm-md ast-no-context dummy-env))
    (check-equal? (conversation-system-message conv) default-system-message))

  (test-case "conversation->json returns valid JSON string"
    (define conv (make-conversation (list (hash 'role "user" 'content "Hello")) "Test system prompt"))
    (define json-str (conversation->json conv))
    (check-true (string? json-str))
    (check-true (regexp-match? #rx"messages" json-str))
    (check-true (regexp-match? #rx"system_message" json-str)))

  (test-case "conversation->json error on bad input"
    (check-exn exn:fail? (lambda () (conversation->json "not a conversation"))))

  (test-case "Round-trip evaluation and serialization"
    (define-values (conv env) (evaluate-llm-md dummy-ast dummy-env))
    (define json-str (conversation->json conv))
    (check-true (string? json-str))
    (printf "Round-trip JSON output: ~a\n" json-str))

  (test-case "Error in evaluate-llm-md for invalid AST"
    (check-exn exn:fail? (lambda () (evaluate-llm-md "invalid" dummy-env))))

  (test-case "evaluate-llm-md correctly processes model parameters"
    (define test-llm-md-content
      "### context >>>
system = \"You are a helpful research assistant\"
model = \"urn:llm:anthropic:claude-test\"
parameters = { temperature = 0.7, thinking = { enabled = true, budget_tokens = 8000 } }

[[models]]
name = \"gpt4\"
urn = \"urn:llm:openai:gpt4-test\"
parameters = { temperature = 0.9, top_p = 0.95 }

[[models]]
name = \"claude-opus\"
urn = \"urn:llm:anthropic:claude-opus-test\"
parameters = { temperature = 0.5, top_p = 1.0 }

### user >>>

Tell me what you can do and how we can work together?
")
    (for ([model (list "claude-test" "gpt4-test" "claude-opus-test")])
      (when (get-model-parameters model)
        (set-model-parameters! model (make-hash))))
    (define-values (ast start end) (parse-llm-md (open-input-string test-llm-md-content)))
    (define initial-env (make-environment))
    (define-values (conv populated-env) (evaluate-llm-md ast initial-env))

    (check-true (conversation? conv))
    (check-equal? (conversation-system-message conv) "You are a helpful research assistant")

    (check-not-false (get-model-parameters "claude-test"))
    (define default-params (get-model-parameters "claude-test"))
    (when default-params
      (check-equal? (hash-ref default-params 'temperature) 0.7)
      (check-true (hash? (hash-ref default-params 'thinking)))
      (check-true (hash-ref (hash-ref default-params 'thinking) 'enabled))
      (check-equal? (hash-ref (hash-ref default-params 'thinking) 'budget_tokens) 8000))

    (check-not-false (get-model-parameters "gpt4-test"))
    (define gpt4-params (get-model-parameters "gpt4-test"))
    (when gpt4-params
      (check-equal? (hash-ref gpt4-params 'temperature) 0.9)
      (check-equal? (hash-ref gpt4-params 'top_p) 0.95))

    (check-not-false (get-model-parameters "claude-opus-test"))
    (define claude-opus-params (get-model-parameters "claude-opus-test"))
    (when claude-opus-params
      (check-equal? (hash-ref claude-opus-params 'temperature) 0.5)
      (check-equal? (hash-ref claude-opus-params 'top_p) 1.0)))

  (test-case "evaluate-llm-md with CLI override for model"
    (define test-llm-md-content
      "### context >>>
system = \"File system message\"
model = \"urn:llm:file:file-model\"
parameters = { temperature = 0.1 }
### user >>> Test")
    (define-values (ast _ __) (parse-llm-md (open-input-string test-llm-md-content)))
    (define cli-env (make-environment))
    (define-variable! "llm-model" "urn:llm:cli:cli-model" cli-env) ; Simulate CLI --model
    (define-variable! "llm-provider" "cli-provider" cli-env) ; Simulate CLI --provider

    (when (get-model-parameters "file-model")
      (set-model-parameters! "file-model" (make-hash)))
    (when (get-model-parameters "cli-model")
      (set-model-parameters! "cli-model" (make-hash)))

    (define-values (conv populated-env) (evaluate-llm-md ast cli-env))

    (check-equal? (lookup-variable "llm-model" populated-env) "urn:llm:cli:cli-model")
    (check-equal? (lookup-variable "llm-provider" populated-env) "cli-provider")
    ; File's parameters should NOT be applied to CLI model unless explicitly matched in [[models]]
    (check-false (get-model-parameters "cli-model"))
    ; File's parameters should be associated with file's model, even if not used as effective model
    (define file-model-params (get-model-parameters "file-model"))
    (check-true file-model-params)
    (when file-model-params
      (check-equal? (hash-ref file-model-params 'temperature) 0.1)))

  (test-case "evaluate-llm-md with CLI model matching [[models]] entry"
    (define test-llm-md-content
      "### context >>>
system = \"Test\"
model = \"urn:llm:file:default-model\" ; File default model
parameters = { temperature = 0.1 }     ; Params for file default model

[[models]]
name = \"cli_target_alias\"
urn = \"urn:llm:cli:specific-model\"   ; Model that CLI will specify
parameters = { temperature = 0.9 }    ; Params for this specific model

### user >>> Test")
    (define-values (ast _ __) (parse-llm-md (open-input-string test-llm-md-content)))
    (define cli-env (make-environment))
    (define-variable! "llm-model" "urn:llm:cli:specific-model" cli-env)

    (when (get-model-parameters "default-model")
      (set-model-parameters! "default-model" (make-hash)))
    (when (get-model-parameters "specific-model")
      (set-model-parameters! "specific-model" (make-hash)))

    (define-values (conv populated-env) (evaluate-llm-md ast cli-env))

    (check-equal? (lookup-variable "llm-model" populated-env) "urn:llm:cli:specific-model")
    (define cli-model-params (get-model-parameters "specific-model"))
    (check-true cli-model-params)
    (when cli-model-params
      (check-equal? (hash-ref cli-model-params 'temperature) 0.9)) ; Params from [[models]] entry used

    ; Parameters for the file's default model should still be registered, though not primary for this run
    (define file-default-model-params (get-model-parameters "default-model"))
    (check-true file-default-model-params)
    (when file-default-model-params
      (check-equal? (hash-ref file-default-model-params 'temperature) 0.1)))

  (test-case "evaluate-llm-md maintains backward compatibility"
    (define test-llm-md-content
      "### context >>>
system_message = \"Legacy system message format\"
model = \"urn:llm:anthropic:claude-legacy\"
### user >>> Hello there!")
    (define-values (ast start end) (parse-llm-md (open-input-string test-llm-md-content)))
    (define initial-env (make-environment))
    (define-values (conv populated-env) (evaluate-llm-md ast initial-env))
    (check-equal? (conversation-system-message conv) "Legacy system message format"))

  (test-case "evaluate-llm-md prioritizes 'system' over 'system_message'"
    (define test-llm-md-content
      "### context >>>
system = \"New system message format\"
system_message = \"Legacy system message format\"
model = \"urn:llm:anthropic:claude-priority\"
### user >>> Hello there!")
    (define-values (ast start end) (parse-llm-md (open-input-string test-llm-md-content)))
    (define initial-env (make-environment))
    (define-values (conv populated-env) (evaluate-llm-md ast initial-env))
    (check-equal? (conversation-system-message conv) "New system message format")))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Example Usage
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Example:
;;   (define-values (ast _ __) (parse-llm-md some-input-port))
;;   (define env (make-environment))
;;   (define-values (conv final-env) (evaluate-llm-md ast env))
;;   (define json-output (conversation->json conv))
;;   (printf "LLM JSON output: ~a\n" json-output)
