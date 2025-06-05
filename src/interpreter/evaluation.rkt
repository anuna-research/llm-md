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
;; @param initial-env The initial interpreter environment (environment?)
;; @return (values conversation? environment?)
;;          A conversation? struct and the populated environment?.
(define (evaluate-llm-md ast initial-env #:input-content [input-content #f])
  (unless (llm-md-file? ast)
    (error 'evaluate-llm-md "Expected llm-md-file? instance, got: ~v" ast))

  (with-handlers ([exn:fail? ; Catch general Racket errors during evaluation
                   (lambda (e)
                     (log-error "Error during LLM-MD evaluation: ~a\nStacktrace:\n~a"
                                (exn-message e)
                                (exn->string e))
                     ;; Return default/empty values to allow graceful failure if possible
                     (values (make-conversation '() "Error in evaluation")
                             (or initial-env (make-environment))))] ; return initial or fresh env
                  ; Catch any other Racket exception
                  [exn? (lambda (e)
                          (log-error
                           "Unexpected Racket error during LLM-MD evaluation: ~a\nStacktrace:\n~a"
                           (exn-message e)
                           (exn->string e))
                          (values (make-conversation '() "Unexpected error in evaluation")
                                  (or initial-env (make-environment))))])

    (with-new-context
     "global"
     (lambda ()
       (log-debug "evaluate-llm-md: THUNK_A entered")
       (define current-ctx (current-execution-context))
       (log-debug "evaluate-llm-md: current-ctx retrieved: ~s. Is execution-context? ~s"
                  current-ctx
                  (execution-context? current-ctx))

       (define populated-env (execution-context-variables current-ctx))
       (log-debug "evaluate-llm-md: populated-env defined: ~s. Is environment? ~s"
                  populated-env
                  (environment? populated-env))

       ;; Merge CLI-set provider/model from initial-env into populated-env
       (log-debug "Merge CLI provider/model into populated-env")
       (define cli-provider (lookup-variable/default "llm-provider" initial-env #f))
       (define cli-model (lookup-variable/default "llm-model" initial-env #f))

       (when cli-provider
         (log-debug "Defining llm-provider from CLI: ~s in populated-env" cli-provider)
         (define-variable! "llm-provider" cli-provider populated-env))
       (when cli-model
         (log-debug "Defining llm-model from CLI: ~s in populated-env" cli-model)
         (define-variable! "llm-model" cli-model populated-env))

       ;; Extract context message from the AST
       (log-debug "Extract context msg from AST")
       (define context-msg
         (let ([contexts (filter context-message? (llm-md-file-messages ast))])
           (and (pair? contexts) (first contexts))))

       (define main-toml-data
         (if context-msg
             (context-message-toml-data context-msg)
             (make-hash)))

       ;; Check if patch mode is enabled in context variables
       (log-debug "Check patch mode")
       (define patch-mode-enabled? (get-hash-value main-toml-data "patch" #f))

       ;; Get base system message
       (log-debug "Get base system message")
       (define base-system-msg
         (if context-msg ; Check context-msg, not main-toml-data, as main-toml-data is never #f
             (let ([system-value (get-hash-value main-toml-data "system" "")]
                   [system-message-value (get-hash-value main-toml-data "system_message" "")])
               (log-debug "TOML data from main context-msg: ~a" main-toml-data)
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

       (log-debug "Register agents from context (if any from main TOML)")
       (when context-msg ; (or use main-toml-data if it's guaranteed to be from context-msg)
         (register-agent-from-context main-toml-data populated-env))

       (log-debug "Set input content")
       (when input-content
         (log-info "Defining 'input' variable in populated-env with: ~s" input-content)
         (define-variable! "input" input-content populated-env))

       (log-debug "Loading global configuration into populated-env")
       (define global-config (read-global-config))
       (for ([(key value) (in-hash global-config)])
         (let ([var-name (if (symbol? key)
                             (symbol->string key)
                             key)])
           (log-debug "Defining global variable in populated-env: ~a = ~s" var-name value)
           (define-variable! var-name value populated-env)))

       (define main-context-file-spec (get-hash-value main-toml-data "context" #f))
       (when main-context-file-spec
         (log-info "Found 'context' key in main context message: ~a. Processing nested contexts."
                   main-context-file-spec)
         (define context-configs (process-context-files main-context-file-spec))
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
                  "Skipping 'context' key from nested context file '~a' to prevent recursion. Value: ~s"
                  (cond
                    [(string? main-context-file-spec) main-context-file-spec]
                    [(and (list? main-context-file-spec) (pair? main-context-file-spec))
                     (car main-context-file-spec)]
                    [else "unknown"])
                  value)
                 (begin
                   (log-debug "Defining variable from nested context in populated-env: ~a = ~s"
                              var-name-str
                              value)
                   (define-variable! var-name-str value populated-env))))))

       (log-debug "Defining local context variables from main file in populated-env")
       (for ([(key value) (in-hash main-toml-data)])
         (define var-name
           (if (symbol? key)
               (symbol->string key)
               key))
         (unless (or (equal? var-name "context") (equal? var-name 'context))
           (log-debug "Defining local variable in populated-env: ~a = ~s" var-name value)
           (define-variable! var-name value populated-env)))

       (define root-dir-val (lookup-variable/default "root-dir" populated-env #f))

       (when (and root-dir-val (string? root-dir-val))
         (log-info
          "evaluate-llm-md: Attempting to set current-root-directory parameter with value: ~a"
          root-dir-val)
         (define absolute-root-dir #f) ; Initialize
         (with-handlers
             ([exn?
               (lambda (e)
                 (log-error
                  "evaluate-llm-md: ERROR calculating absolute-root-dir from '~s'. CWD: '~s'. Error: ~a"
                  root-dir-val
                  (path->string (current-directory))
                  (exn-message e))
                 (set! absolute-root-dir #f))]) ; Ensure it's #f on error
           (set! absolute-root-dir
                 (if (relative-path? root-dir-val)
                     (path->string (simplify-path (build-path (current-directory) root-dir-val) #f))
                     (path->string (simplify-path (string->path root-dir-val) #f)))))

         (if absolute-root-dir
             (begin
               (log-info "evaluate-llm-md: Absolute root directory calculated as: ~s"
                         absolute-root-dir)
               (current-root-directory absolute-root-dir) ; This is the parameter call
               (log-info "evaluate-llm-md: current-root-directory parameter successfully set."))
             (log-error
              "evaluate-llm-md: Failed to calculate absolute-root-dir. current-root-directory parameter not set.")))
       (log-info "evaluate-llm-md: Finished processing root-dir.") ; Key checkpoint

       (when context-msg
         (log-info "evaluate-llm-md: Attempting to extract custom providers from main TOML.")
         (with-handlers ([exn:fail? (lambda (e)
                                      (log-error "Error registering custom providers: ~a"
                                                 (exn-message e))
                                      #f)])
           (extract-providers-from-context main-toml-data))
         (log-info "evaluate-llm-md: Finished extracting custom providers.")) ; Key checkpoint

       ;; Associate top-level "parameters" with the top-level "model" URN.
       (define top-level-model-urn (lookup-variable/default "model" populated-env #f))
       (define top-level-parameters (lookup-variable/default "parameters" populated-env #f))
       (log-info "evaluate-llm-md: Top-level model URN: ~s, Top-level parameters: ~s"
                 top-level-model-urn
                 (if (hash? top-level-parameters)
                     (hash-keys top-level-parameters)
                     top-level-parameters))

       (when (and top-level-model-urn
                  (string? top-level-model-urn)
                  (hash? top-level-parameters)
                  (not (hash-empty? top-level-parameters))
                  (regexp-match? #rx"^urn:llm:" top-level-model-urn))
         (log-info "evaluate-llm-md: Conditions met to associate top-level parameters.")
         (with-handlers ([exn:fail?
                          (lambda (e)
                            (log-error "Error associating top-level parameters with model ~s: ~a"
                                       top-level-model-urn
                                       (exn-message e)))])
           (define match (regexp-match #rx"^urn:llm:([^:]+):(.*)$" top-level-model-urn))
           (when match
             (define model-name-from-urn (list-ref match 2))
             (if (string=? model-name-from-urn "")
                 (log-warning
                  "Top-level model URN '~a' does not specify a model name; cannot associate parameters."
                  top-level-model-urn)
                 (begin
                   (log-info "Associating top-level 'parameters' with model ~s (from URN ~s)"
                             model-name-from-urn
                             top-level-model-urn)
                   (set-model-parameters! model-name-from-urn top-level-parameters)
                   (log-info
                    "evaluate-llm-md: Successfully called set-model-parameters! for top-level model.")))))) ; Key checkpoint
       (log-info "evaluate-llm-md: Finished associating top-level parameters.")

       ;; Process the 'models' array for aliases and their specific parameters
       (define models-list-val (lookup-variable/default "models" populated-env '()))
       (when (and (list? models-list-val) (not (null? models-list-val)))
         (log-debug "Processing 'models' array from context.")
         (for ([model-def models-list-val])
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
                   (define match (regexp-match #rx"^urn:llm:([^:]+):(.*)$" model-urn-val))
                   (when match
                     (define model-id-for-params (list-ref match 2))
                     (if (string=? model-id-for-params "")
                         (log-warning
                          "Model URN '~a' for alias '~a' does not specify a model name; cannot associate parameters."
                          model-urn-val
                          model-alias-name)
                         (begin
                           (log-info
                            "Associating parameters for model alias ~a (for URN model ~s from URN ~s)"
                            model-alias-name
                            model-id-for-params
                            model-urn-val)
                           (set-model-parameters! model-id-for-params model-specific-params))))))))))

       ;; Ensure "llm-model" in populated-env reflects the final default model URN
       ;; This is important if the 'model' key was only in global/nested context and not local.
       (log-debug "Set top-level-model ~a" top-level-model-urn)
       (when top-level-model-urn
         (define-variable! "llm-model" top-level-model-urn populated-env))

       (log-debug "Processing non-context (agent) messages.")
       (define message-hashes
         (for/list ([msg (llm-md-file-messages ast)]
                    #:when (not (context-message? msg)))
           (let* ([result (interpret-message msg populated-env)]
                  [agent-part (if (list? result)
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

       (log-info "Finished evaluating llm-md. Returning conversation and populated environment.")
       (values (make-conversation message-hashes system-msg) populated-env)))))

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
    (define conv (evaluate-llm-md dummy-ast dummy-env))
    (check-true (conversation? conv))
    (check-equal? (conversation-system-message conv) "System override message")
    (check-true (list? (conversation-messages conv)))
    (check-true (> (length (conversation-messages conv)) 0))
    (for-each (lambda (msg)
                (check-true (hash? msg))
                (check-true (hash-has-key? msg 'role))
                (check-true (hash-has-key? msg 'content)))
              (conversation-messages conv)))

  ;; (test-case "evaluate-llm-md uses default system message when no context present"
  ;;   (define ast-no-context (llm-md-file (list dummy-msg))) ; No context messages.
  ;;   (define conv (evaluate-llm-md ast-no-context dummy-env))
  ;;   (check-equal? (conversation-system-message conv) default-system-message))

  (test-case "conversation->json returns valid JSON string"
    (define conv (make-conversation (list (hash 'role "user" 'content "Hello")) "Test system prompt"))
    (define json-str (conversation->json conv))
    (check-true (string? json-str))
    (check-true (regexp-match? #rx"messages" json-str))
    (check-true (regexp-match? #rx"system_message" json-str)))

  (test-case "conversation->json error on bad input"
    (check-exn exn:fail? (lambda () (conversation->json "not a conversation"))))

  (test-case "Round-trip evaluation and serialization"
    (define conv (evaluate-llm-md dummy-ast dummy-env))
    (define json-str (conversation->json conv))
    (check-true (string? json-str))
    (printf "Round-trip JSON output: ~a\n" json-str))

  (test-case "Error in evaluate-llm-md for invalid AST"
    (check-exn exn:fail? (lambda () (evaluate-llm-md "invalid" dummy-env))))

  (test-case "evaluate-llm-md correctly processes model parameters"
    ;; Create test content with both direct model parameters and models array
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

    ;; Clear any existing values from previous tests
    (for ([model (list "claude-test" "gpt4-test" "claude-opus-test")])
      (when (get-model-parameters model)
        (set-model-parameters! model (make-hash))))

    ;; Parse and evaluate the LLM-MD content
    (define-values (ast start end) (parse-llm-md (open-input-string test-llm-md-content)))

    ;; Debug: Inspect the context message
    (define contexts (filter context-message? (llm-md-file-messages ast)))
    (define context-msg (and (pair? contexts) (first contexts)))
    (when context-msg
      (printf "Context message present, TOML data: ~a\n" (context-message-toml-data context-msg))
      (define toml-data (context-message-toml-data context-msg))
      (printf "Keys in TOML data: ~a\n" (hash-keys toml-data))
      (printf "Has 'system' key: ~a\n" (hash-has-key? toml-data 'system))
      (printf "Has \"system\" key: ~a\n" (hash-has-key? toml-data "system")))

    (define env (make-environment))
    (define conv (evaluate-llm-md ast env))

    ;; Verify the conversation was created properly
    (check-true (conversation? conv))
    (check-equal? (conversation-system-message conv) "You are a helpful research assistant")

    ;; Verify parameters were associated with the default model
    (check-not-false (get-model-parameters "claude-test"))
    (define default-params (get-model-parameters "claude-test"))
    (when default-params
      (check-equal? (hash-ref default-params 'temperature) 0.7)
      (check-true (hash? (hash-ref default-params 'thinking)))
      (check-true (hash-ref (hash-ref default-params 'thinking) 'enabled))
      (check-equal? (hash-ref (hash-ref default-params 'thinking) 'budget_tokens) 8000))

    ;; Verify parameters were associated with models from the models array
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

  ;; Test for backward compatibility with original system_message key
  (test-case "evaluate-llm-md maintains backward compatibility"
    (define test-llm-md-content
      "### context >>>
system_message = \"Legacy system message format\"
model = \"urn:llm:anthropic:claude-legacy\"

### user >>>

Hello there!
")

    ;; Parse and evaluate the LLM-MD content
    (define-values (ast start end) (parse-llm-md (open-input-string test-llm-md-content)))
    (define env (make-environment))
    (define conv (evaluate-llm-md ast env))

    ;; Verify the system message was properly extracted
    (check-equal? (conversation-system-message conv) "Legacy system message format"))

  ;; Test for using both system message formats with precedence for 'system'
  (test-case "evaluate-llm-md prioritizes 'system' over 'system_message'"
    (define test-llm-md-content
      "### context >>>
system = \"New system message format\"
system_message = \"Legacy system message format\"
model = \"urn:llm:anthropic:claude-priority\"

### user >>>

Hello there!
")

    ;; Parse and evaluate the LLM-MD content
    (define-values (ast start end) (parse-llm-md (open-input-string test-llm-md-content)))
    (define env (make-environment))
    (define conv (evaluate-llm-md ast env))

    ;; Verify that 'system' takes precedence
    (check-equal? (conversation-system-message conv) "New system message format"))

  (test-case "evaluate-llm-md processes direct model URN with parameters"
    ;; Create test content with a direct model URN and parameters
    (define test-llm-md-content
      "### context >>>
system = \"You are a helpful research assistant\"
lang = \"llm-md\"
poem = \"./examples/test.txt\"
model = \"urn:llm:anthropic:claude-3-7-sonnet-20250219\"
parameters = { temperature = 0.7, thinking = { enabled = true, budget_tokens = 8000 } }

### user >>>

Tell me what you can do and how we can work together?
")

    ;; Clear any existing values from previous tests
    (when (get-model-parameters "claude-3-7-sonnet-20250219")
      (set-model-parameters! "claude-3-7-sonnet-20250219" (make-hash)))

    ;; Parse and evaluate the LLM-MD content
    (define-values (ast start end) (parse-llm-md (open-input-string test-llm-md-content)))

    ;; Debug: Inspect the context message
    (define contexts (filter context-message? (llm-md-file-messages ast)))
    (define context-msg (and (pair? contexts) (first contexts)))
    (when context-msg
      (printf "Context message present, TOML data: ~a\n" (context-message-toml-data context-msg))
      (define toml-data (context-message-toml-data context-msg))
      (printf "Keys in TOML data: ~a\n" (hash-keys toml-data))
      (printf "Has 'system' key: ~a\n" (hash-has-key? toml-data 'system))
      (printf "Has \"system\" key: ~a\n" (hash-has-key? toml-data "system")))

    ;; Create the testing environment
    (define env (make-environment))
    (define conv (evaluate-llm-md ast env))

    ;; Verify the conversation was created properly
    (check-true (conversation? conv))
    (check-equal? (conversation-system-message conv) "You are a helpful research assistant")

    ;; Verify parameters were associated with the model
    (check-not-false (get-model-parameters "claude-3-7-sonnet-20250219"))
    (define model-params (get-model-parameters "claude-3-7-sonnet-20250219"))
    (when model-params
      (check-equal? (hash-ref model-params 'temperature) 0.7)
      (check-true (hash? (hash-ref model-params 'thinking)))
      (check-true (hash-ref (hash-ref model-params 'thinking) 'enabled))
      (check-equal? (hash-ref (hash-ref model-params 'thinking) 'budget_tokens) 8000))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Example Usage
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Example:
;;   (define ast (parse-llm-md some-input-port))
;;   (define env (make-environment))
;;   (define conv (evaluate-llm-md ast env))
;;   (define json-output (conversation->json conv))
;;   (printf "LLM JSON output: ~a\n" json-output)
;;
;; Note:
;;   The parser's grammar already handles operator precedence.
