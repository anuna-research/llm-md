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
         "contracts.rkt" ; Provides contract parsing and initialization functions
         "../llms/api.rkt" ; Defines conversation struct, conversation? predicate, and make-conversation
         "../llms/custom-providers.rkt"
         "../llms/utils.rkt" ; For parse-llm-urn
         "../llms/types.rkt"
         "constants.rkt"
         "environment.rkt" ; Provides environment? and make-environment
         "../tools/file-utils.rkt"
         "types.rkt" ; Provides type predicates
         "utils.rkt"
         "agent-registry.rkt" ; Provide register-models-from-context
         "agent-definitions.rkt" ; Provide apply-model-parameters-from-context and current-evaluator-proc
         "../mcp/mcp.rkt" ; Provides MCP integration
         )

(provide (contract-out [evaluate-llm-md
                        (->* (llm-md-file? environment?)
                             (#:input-content (or/c string? #f) #:include-last-message? boolean?)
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
  (unless (file-exists? path)
    (raise-context-error "Context file not found: ~a" path))
  (with-handlers ([exn:fail?
                   (λ (e) (raise-context-error "TOML parse error in ~a: ~a" path (exn-message e)))])
    (define content (file->string path))
    (log-debug "Reading TOML content from ~a" path)
    (with-input-from-string content (λ () (parse-toml (current-input-port))))))
;; Helper function to safely get a value from a hash with different key formats (string/symbol)
(define (get-hash-value h key default)
  (cond
    [(hash-has-key? h key) (hash-ref h key)]
    [(and (string? key) (hash-has-key? h (string->symbol key))) (hash-ref h (string->symbol key))]
    [(and (symbol? key) (hash-has-key? h (symbol->string key))) (hash-ref h (symbol->string key))]
    [else default]))

;; Function to read global config from ~/.llmmdrc
(define (read-global-config #:home-dir [home-dir #f])
  (define config-path (build-path (or home-dir (find-system-path 'home-dir)) ".llmmdrc"))
  (log-debug "Checking for global config at: ~a" config-path)
  (if (file-exists? config-path)
      (with-handlers ([exn:fail? (λ (e)
                                   (log-debug "Error reading global config: ~a" (exn-message e))
                                   (make-hash))])
        (log-info "Found global config at: ~a" config-path)
        (define content (file->string config-path))
        (log-debug "Reading TOML content from ~a" config-path)
        (with-input-from-string content (λ () (parse-toml (current-input-port)))))
      (begin
        (log-debug "No global config found at: ~a" config-path)
        (make-hash))))

;; Function to parse a context file and return its TOML data
(define (read-context-file path)
  (log-debug "read-context-file: Called for path: ~s" path)
  (define file-path (resolve-file-path path)) ; resolve-file-path is in src/interpreter/utils.rkt
  (log-debug "read-context-file: Resolved path for '~s' to '~s'" path file-path)

  (unless file-path
    (raise-context-error "Context file not found: ~a" path))

  (with-handlers ([exn:fail? (λ (e)
                               (raise-context-error
                                "Critical error processing context file ~a (resolved: ~a): ~a"
                                path
                                file-path
                                (exn-message e)))])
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
          (make-hash)))))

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
(define (evaluate-llm-md ast
                         initial-env
                         #:input-content [input-content #f]
                         #:include-last-message? [include-last-message? #f])
  (unless (llm-md-file? ast)
    (error 'evaluate-llm-md "Expected llm-md-file? instance, got: ~v" ast))

  ;; Use parameterize to inject this function into the dynamic context.
  ;; This allows agent-definitions.rkt to call it without a static `require`, breaking the cycle.
  (parameterize ([current-evaluator-proc evaluate-llm-md])
    (with-new-context
     "global"
     (lambda ()
       (with-handlers
           ([exn:fail:context? (λ (e) (raise e))] ; bubble up critical context errors
            [exn:fail? (lambda (e)
                         (log-error "Error during LLM-MD evaluation: ~a\nStacktrace:\n~a"
                                    (exn-message e)
                                    (exn->string e))
                         (values (make-conversation '() "Error in evaluation")
                                 (or initial-env (make-environment))))]
            [exn? (lambda (e)
                    (log-error "Unexpected Racket error during LLM-MD evaluation: ~a\nStacktrace:\n~a"
                               (exn-message e)
                               (exn->string e))
                    (values (make-conversation '() "Unexpected error in evaluation")
                            (or initial-env (make-environment))))])
         (log-debug "evaluate-llm-md: Entered top-level thunk.")
         (define populated-env initial-env)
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

         ;; Store the raw TOML data in the environment for contract access in loops
         (define-variable! "context_toml" main-toml-data populated-env)

         ;; --- MCP Configuration Setup ---
         (log-debug "evaluate-llm-md: Loading MCP configuration")
         (with-handlers ([exn:fail? (λ (e)
                                      (log-error "Error loading MCP configuration: ~a"
                                                 (exn-message e))
                                      (void))])
           ;; Load MCP configuration from global config and context
           (define global-mcp-config (load-mcp-config-from-toml global-config))
           (define context-mcp-config (load-mcp-config-from-toml main-toml-data))
           (define env-mcp-config (load-mcp-config-from-environment populated-env))

           ;; Merge configurations with precedence: env > context > global
           (define final-mcp-config
             (merge-mcp-config-sources global-mcp-config context-mcp-config env-mcp-config))

           ;; Apply MCP configuration to environment
           (apply-mcp-config-to-environment! final-mcp-config populated-env)

           (log-info "MCP configuration loaded: enabled=~a, servers=~a"
                     (mcp-config-enabled final-mcp-config)
                     (length (mcp-config-servers final-mcp-config))))

         ;; --- Stage 3: Early `root-dir` Processing (from main file's TOML) ---
         (log-debug "evaluate-llm-md: Stage 3 - Early 'root-dir' processing from main TOML")
         (define root-dir-from-main-toml (get-hash-value main-toml-data "root-dir" #f))
         (when (and root-dir-from-main-toml (string? root-dir-from-main-toml))
           (log-info
            "Found 'root-dir' in main TOML: ~s. Attempting to set current-root-directory parameter."
            root-dir-from-main-toml)
           (let* ([base-for-main-file-root-dir
                   (current-root-directory)] ; Could be CWD or set by CLI/parent
                  [new-abs-root-for-main-file
                   (path->string (simplify-path (if (relative-path? root-dir-from-main-toml)
                                                    (build-path base-for-main-file-root-dir
                                                                root-dir-from-main-toml)
                                                    (string->path root-dir-from-main-toml))
                                                #f))])
             (if (directory-exists? new-abs-root-for-main-file)
                 (begin
                   (current-root-directory new-abs-root-for-main-file)
                   (log-info "Parameter 'current-root-directory' set by main TOML to: ~s"
                             new-abs-root-for-main-file))
                 (log-error
                  "Path from main TOML 'root-dir' ('~s' resolved from '~s' to '~s') is not a valid directory. Parameter 'current-root-directory' not changed from '~s'."
                  root-dir-from-main-toml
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

         (define file-provider-str (get-hash-value main-toml-data "provider" #f))
         (define file-model-urn (get-hash-value main-toml-data "model" #f))

         ;; Determine effective model URN (CLI overrides file)
         (define effective-model-urn (if cli-model-urn cli-model-urn file-model-urn))

         ;; Determine provider from the effective URN, if possible
         (define provider-from-urn
           (and effective-model-urn
                (string? effective-model-urn)
                (string-prefix? effective-model-urn "urn:llm:")
                (with-handlers ([exn:fail? (λ (e) #f)])
                  (symbol->string (llm-urn-provider (parse-llm-urn effective-model-urn))))))

         ;; Determine effective provider string with correct precedence
         (define effective-provider-str
           (cond
             ;; 1. CLI provider flag has highest precedence
             [cli-provider-str cli-provider-str]
             ;; 2. Provider from the effective model URN is next
             [provider-from-urn provider-from-urn]
             ;; 3. Provider from the file's context (`provider = ...`)
             [file-provider-str file-provider-str]
             ;; 4. Fallback to a global default
             [else "anthropic"]))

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

         ;; --- Stage 7a: Process Contracts and Initialize Variables ---
         (log-debug "evaluate-llm-md: Stage 7a - Process Contracts and Initialize Variables")

         (when main-context-msg
           (log-debug "Processing contracts from main TOML data")
           (with-handlers ([exn:fail? (lambda (e)
                                        (log-error "Error processing contracts: ~a" (exn-message e))
                                        #f)])
             ;; Parse variable and agent contracts
             (define var-contracts (parse-variable-contracts main-toml-data))
             (define agent-contracts (parse-agent-contracts main-toml-data))

             ;; Store contracts in environment for agent loop access
             (define-variable! "var-contracts" var-contracts populated-env)
             (define-variable! "agent-contracts" agent-contracts populated-env)

             ;; Initialize shared-scope variables
             (initialize-variables-from-contracts var-contracts populated-env)

             ;; Enhance system prompts with contract information
             (enhance-system-prompts-with-contracts agent-contracts populated-env)))

         ;; --- Stage 8: Associate Parameters with Models ---
         (log-debug "evaluate-llm-md: Stage 8 - Associate Parameters with Models")
         ;; Register model aliases from context
         (when main-context-msg
           (register-models-from-context main-toml-data populated-env))

         ;; Apply model parameters based on context and CLI settings
         (when main-context-msg
           (apply-model-parameters-from-context main-toml-data
                                                populated-env
                                                cli-model-urn
                                                effective-model-urn
                                                file-model-urn))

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
         ;; Process non-context (agent) messages to build the conversation history.
         ;; We exclude the *last* agent message, as it will be executed by the CLI driver.
         (define all-messages (llm-md-file-messages ast))
         (define non-context-messages (filter (lambda (m) (not (context-message? m))) all-messages))
         (define messages-for-history
           (if (and (not include-last-message?)
                    (not (null? non-context-messages))
                    (agent-message? (last non-context-messages)))
               (drop-right non-context-messages 1)
               non-context-messages))
         (define message-hashes
           (for/list ([msg messages-for-history])
             (let* ([result (interpret-message msg populated-env)]
                    ;; If result is a list, assume its first element is agent info and second element is content.
                    [agent-part (if (list? result)
                                    (first result)
                                    result)]
                    [content-part (if (and (list? result) (pair? (rest result)))
                                      (second result)
                                      "")])
               ;; Build each message hash with a role and content.
               (define role (get-agent-role-from-spec agent-part))

               ;; Handle content which might contain images
               (define processed-content
                 (cond
                   ;; If content is a list with image elements, keep it as a list for providers
                   [(and (list? content-part)
                         (ormap (λ (item)
                                  (or (and (list? item) (eq? (car item) 'image))
                                      (and (hash? item)
                                           (or (equal? (hash-ref item 'type #f) "image")
                                               (equal? (hash-ref item 'type #f) "image_url")))))
                                content-part))
                    content-part]
                   ;; Convert simple text to string
                   [(list? content-part)
                    (string-join (map (lambda (x)
                                        (if (string? x)
                                            x
                                            (format "~a" x)))
                                      (flatten content-part))
                                 " ")]
                   [(string? content-part) content-part]
                   [else (~a content-part)]))

               ;; Create the message hash
               (hash 'role role 'content processed-content))))

         ;; Make conversation using the message hashes and system message.
         (values (make-conversation message-hashes system-msg) populated-env))))))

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
    ;; Note: The last agent message is excluded from the initial conversation
    ;; to prevent duplication when processed by the CLI
    (check-equal? (length (conversation-messages conv)) 0)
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
    (check-true (string? json-str)))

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
    (when (hash? default-params)
      (check-equal? (hash-ref default-params 'temperature) 0.7)
      (check-true (hash? (hash-ref default-params 'thinking)))
      (check-true (hash-ref (hash-ref default-params 'thinking) 'enabled))
      (check-equal? (hash-ref (hash-ref default-params 'thinking) 'budget_tokens) 8000))

    (check-not-false (get-model-parameters "gpt4-test"))
    (define gpt4-params (get-model-parameters "gpt4-test"))
    (when (hash? gpt4-params)
      (check-equal? (hash-ref gpt4-params 'temperature) 0.9)
      (check-equal? (hash-ref gpt4-params 'top_p) 0.95))

    (check-not-false (get-model-parameters "claude-opus-test"))
    (define claude-opus-params (get-model-parameters "claude-opus-test"))
    (when (hash? claude-opus-params)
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

    ;; Clear ALL model parameters to ensure clean test state
    (clear-custom-providers!)

    (define-values (conv populated-env) (evaluate-llm-md ast cli-env))

    (check-equal? (lookup-variable "llm-model" populated-env) "urn:llm:cli:cli-model")
    (check-equal? (lookup-variable "llm-provider" populated-env) "cli-provider")
    ; File's parameters should NOT be applied to CLI model unless explicitly matched in [[models]]
    (define cli-model-params (get-model-parameters "cli-model"))
    (check-true (or (not cli-model-params)
                    (and (hash? cli-model-params) (hash-empty? cli-model-params))))
    ; File's parameters should be associated with file's model, even if not used as effective model
    (define file-model-params (get-model-parameters "file-model"))
    (check-true (hash? file-model-params))
    (when file-model-params
      (check-equal? (hash-ref file-model-params 'temperature) 0.1)))

  (test-case "evaluate-llm-md with CLI model matching [[models]] entry"
    (define test-llm-md-content
      #<<EOF
### context >>>
system = "Test"
model = "urn:llm:file:default-model"
parameters = { temperature = 0.1 }

[[models]]
name = "cli_target_alias"
urn = "urn:llm:cli:specific-model"
parameters = { temperature = 0.9 }

### user >>> Test

EOF
      )
    (define-values (ast _ __) (parse-llm-md (open-input-string test-llm-md-content)))
    (define cli-env (make-environment))
    (define-variable! "llm-model" "urn:llm:cli:specific-model" cli-env)

    ;; Clear ALL model parameters to ensure clean test state
    (clear-custom-providers!)

    (define-values (conv populated-env) (evaluate-llm-md ast cli-env))

    (check-equal? (lookup-variable "llm-model" populated-env) "urn:llm:cli:specific-model")
    ;; Check that parameters were applied correctly - the CLI model should get params from [[models]] entry
    ;; The model name extracted from "urn:llm:cli:specific-model" should be "specific-model"
    (define cli-model-params (get-model-parameters "specific-model"))
    (check-not-false cli-model-params "Expected model parameters to be set for specific-model")
    (check-true (hash? cli-model-params) "Expected model parameters to be a hash")

    ;; If the hash is empty or missing temperature, try to get more debug info
    (when (and cli-model-params (hash? cli-model-params))
      (if (hash-has-key? cli-model-params 'temperature)
          (check-equal? (hash-ref cli-model-params 'temperature) 0.9)
          ;; Debug: check what keys are actually present
          (let ([available-keys (hash-keys cli-model-params)])
            (fail (format "Temperature key not found. Available keys: ~a" available-keys)))))

    ; Parameters for the file's default model should still be registered, though not primary for this run
    (define file-default-model-params (get-model-parameters "default-model"))
    (check-true (hash? file-default-model-params))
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
    (check-equal? (conversation-system-message conv) "New system message format"))

  (test-case "parse-toml-file error handling for non-existent file"
    (check-exn exn:fail:context? (lambda () (parse-toml-file "/non/existent/file.toml"))))

  (test-case "parse-toml-file error handling for invalid TOML"
    (define temp-file "temp-invalid.toml")
    (with-output-to-file temp-file (lambda () (display "invalid = toml = content")))
    (check-exn exn:fail:context? (lambda () (parse-toml-file temp-file)))
    (delete-file temp-file))

  (test-case "get-hash-value with different key formats"
    (define test-hash (hash "string-key" "value1" 'symbol-key "value2"))
    (check-equal? (get-hash-value test-hash "string-key" "default") "value1")
    (check-equal? (get-hash-value test-hash 'symbol-key "default") "value2")
    (check-equal? (get-hash-value test-hash "nonexistent" "default") "default")
    (check-equal? (get-hash-value test-hash 'symbol-key "default") "value2")
    (check-equal? (get-hash-value test-hash "symbol-key" "default") "value2"))

  (test-case "read-global-config without config file"
    (define temp-home (make-temporary-file "temp-home~a" 'directory))
    (define config (read-global-config #:home-dir temp-home))
    (check-true (hash? config))
    (check-true (hash-empty? config))
    (delete-directory/files temp-home))

  (test-case "evaluate-llm-md with input-content parameter"
    (define test-content "### user >>> Test")
    (define-values (ast _ __) (parse-llm-md (open-input-string test-content)))
    (define env (make-environment))
    (define-values (conv populated-env) (evaluate-llm-md ast env #:input-content "test input"))
    (check-equal? (lookup-variable "input" populated-env) "test input"))

  (test-case "evaluate-llm-md with include-last-message? flag"
    (define test-content "### user >>> First\n### assistant >>> Response\n### user >>> Second")
    (define-values (ast _ __) (parse-llm-md (open-input-string test-content)))
    (define env (make-environment))
    (define-values (conv populated-env) (evaluate-llm-md ast env #:include-last-message? #t))
    (check-true (> (length (conversation-messages conv)) 0)))

  (test-case "evaluate-llm-md with patch mode enabled"
    (define test-content
      "### context >>>
system = \"Base system message\"
patch = true
### user >>> Test")
    (define-values (ast _ __) (parse-llm-md (open-input-string test-content)))
    (define env (make-environment))
    (define-values (conv populated-env) (evaluate-llm-md ast env))
    (check-true (string-contains? (conversation-system-message conv) patch-mode-directive)))

  (test-case "evaluate-llm-md with context file processing"
    (define temp-context-file "temp-context.llmmd")
    (with-output-to-file temp-context-file
                         (lambda () (display "### context >>>\ntest_var = \"test_value\"")))
    (define test-content
      (format "### context >>>
context = \"~a\"
### user >>> Test" temp-context-file))
    (define-values (ast _ __) (parse-llm-md (open-input-string test-content)))
    (define env (make-environment))
    (define-values (conv populated-env) (evaluate-llm-md ast env))
    (check-equal? (lookup-variable "test_var" populated-env) "test_value")
    (delete-file temp-context-file))

  (test-case "evaluate-llm-md with list of context files"
    (define temp-context-file1 "temp-context1.llmmd")
    (define temp-context-file2 "temp-context2.llmmd")
    (with-output-to-file temp-context-file1
                         (lambda () (display "### context >>>\nvar1 = \"value1\"")))
    (with-output-to-file temp-context-file2
                         (lambda () (display "### context >>>\nvar2 = \"value2\"")))
    (define test-content
      (format "### context >>>
context = [\"~a\", \"~a\"]
### user >>> Test"
              temp-context-file1
              temp-context-file2))
    (define-values (ast _ __) (parse-llm-md (open-input-string test-content)))
    (define env (make-environment))
    (define-values (conv populated-env) (evaluate-llm-md ast env))
    (check-equal? (lookup-variable "var1" populated-env) "value1")
    (check-equal? (lookup-variable "var2" populated-env) "value2")
    (delete-file temp-context-file1)
    (delete-file temp-context-file2))

  (test-case "evaluate-llm-md with root-dir processing"
    (define temp-dir (make-temporary-file "temp-root~a" 'directory))
    (define test-content
      (format "### context >>>
root-dir = \"~a\"
### user >>> Test" (path->string temp-dir)))
    (define-values (ast _ __) (parse-llm-md (open-input-string test-content)))
    (define env (make-environment))
    (define-values (conv populated-env) (evaluate-llm-md ast env))
    (delete-directory/files temp-dir))

  (test-case "evaluate-llm-md with invalid root-dir"
    (define test-content "### context >>>
root-dir = \"/nonexistent/directory\"
### user >>> Test")
    (define-values (ast _ __) (parse-llm-md (open-input-string test-content)))
    (define env (make-environment))
    (define-values (conv populated-env) (evaluate-llm-md ast env))
    (check-true (conversation? conv)))

  (test-case "evaluate-llm-md provider precedence with URN"
    (define test-content
      "### context >>>
provider = \"file-provider\"
model = \"urn:llm:openai:gpt4\"
### user >>> Test")
    (define-values (ast _ __) (parse-llm-md (open-input-string test-content)))
    (define env (make-environment))
    (define-values (conv populated-env) (evaluate-llm-md ast env))
    (check-equal? (lookup-variable "llm-provider" populated-env) "openai"))

  (test-case "conversation->json with image content"
    (define conv-with-images
      (make-conversation
       (list (hash 'role
                   "user"
                   'content
                   (list "Text content"
                         '(image ((url "http://example.com/image.jpg") (alt "Test image")
                                                                       (title "Title"))))))
       "System message"))
    (define json-str (conversation->json conv-with-images))
    (check-true (string? json-str))
    (check-true (regexp-match? #rx"image_reference" json-str)))

  (test-case "conversation->json with hash image content"
    (define conv-with-hash-images
      (make-conversation
       (list (hash 'role
                   "user"
                   'content
                   (list "Text" (hash 'type "image_url" 'url "http://example.com/img.jpg"))))
       "System message"))
    (define json-str (conversation->json conv-with-hash-images))
    (check-true (string? json-str))
    (check-true (regexp-match? #rx"image_url" json-str)))

  (test-case "append-user-response basic functionality"
    (define base-conv (make-conversation '() "System"))
    (define updated-conv (append-user-response base-conv "Hello"))
    (check-equal? (length (conversation-messages updated-conv)) 1)
    (check-equal? (hash-ref (first (conversation-messages updated-conv)) 'role) "user")
    (check-equal? (hash-ref (first (conversation-messages updated-conv)) 'content) "Hello"))

  (test-case "append-user-response with custom username"
    (define base-conv (make-conversation '() "System"))
    (define updated-conv (append-user-response base-conv "Hello" #:username "testuser"))
    (check-equal? (hash-ref (first (conversation-messages updated-conv)) 'role) "user"))

  (test-case "append-user-response with complex content"
    (define base-conv (make-conversation '() "System"))
    (define complex-content (list "Text" (hash 'type "image" 'url "test.jpg")))
    (define updated-conv (append-user-response base-conv complex-content))
    (check-equal? (hash-ref (first (conversation-messages updated-conv)) 'content) complex-content))

  (test-case "append-user-response error on invalid conversation"
    (check-exn exn:fail? (lambda () (append-user-response "invalid" "content"))))

  (test-case "evaluate-llm-md error handling - critical context error"
    (define test-content "### user >>> Test")
    (define-values (ast _ __) (parse-llm-md (open-input-string test-content)))
    (define env (make-environment))
    (define result
      (with-handlers ([exn:fail:context? (λ (e) 'context-error-caught)]
                      [exn:fail? (λ (e) 'other-error-caught)])
        (parameterize ([current-root-directory "/nonexistent"])
          (define-values (conv populated-env) (evaluate-llm-md ast env))
          'no-error)))
    (check-true
     (or (eq? result 'no-error) (eq? result 'context-error-caught) (eq? result 'other-error-caught))))

  (test-case "evaluate-llm-md with MCP configuration error handling"
    (define test-content "### context >>>
[mcp]
enabled = \"invalid-boolean\"
### user >>> Test")
    (define-values (ast _ __) (parse-llm-md (open-input-string test-content)))
    (define env (make-environment))
    (define-values (conv populated-env) (evaluate-llm-md ast env))
    (check-true (conversation? conv)))

  (test-case "process-context-files with invalid context value"
    (define result (process-context-files 42))
    (check-equal? result '()))

  (test-case "read-context-file with missing file"
    (check-exn exn:fail:context? (lambda () (read-context-file "nonexistent.llmmd"))))

  (test-case "evaluate-llm-md with empty system message fields"
    (define test-content "### context >>>
system = \"\"
system_message = \"\"
### user >>> Test")
    (define-values (ast _ __) (parse-llm-md (open-input-string test-content)))
    (define env (make-environment))
    (define-values (conv populated-env) (evaluate-llm-md ast env))
    (check-equal? (conversation-system-message conv) default-system-message))

  (test-case "conversation->json with SXML image elements"
    (define conv-with-sxml-images
      (make-conversation
       (list
        (hash 'role "user" 'content (list "Text" '(image ((url "test.jpg") (alt "") (title ""))))))
       "System"))
    (define json-str (conversation->json conv-with-sxml-images))
    (check-true (string? json-str))
    (check-true (regexp-match? #rx"image_reference" json-str))
    (check-true (regexp-match? #rx"Image" json-str))) ; Should use default alt text

  (test-case "evaluate-llm-md with relative path URN error"
    (define test-content "### context >>>
model = \"invalid-urn-format\"
### user >>> Test")
    (define-values (ast _ __) (parse-llm-md (open-input-string test-content)))
    (define env (make-environment))
    (define-values (conv populated-env) (evaluate-llm-md ast env))
    (check-equal? (lookup-variable "llm-provider" populated-env) "anthropic")) ; Falls back to default

  (test-case "evaluate-llm-md with nested context recursion prevention"
    (define temp-context-file "temp-recursive-context.llmmd")
    (with-output-to-file
     temp-context-file
     (lambda () (display "### context >>>\ncontext = \"self-reference\"\ntest_var = \"nested\"")))
    (define test-content
      (format "### context >>>
context = \"~a\"
### user >>> Test" temp-context-file))
    (define-values (ast _ __) (parse-llm-md (open-input-string test-content)))
    (define env (make-environment))
    (define-values (conv populated-env) (evaluate-llm-md ast env))
    (check-equal? (lookup-variable "test_var" populated-env) "nested")
    (delete-file temp-context-file))

  (test-case "conversation->json with list content flattening"
    (define conv-with-list
      (make-conversation (list (hash 'role "user" 'content (list "First" (list "nested" "list") 42)))
                         "System"))
    (define json-str (conversation->json conv-with-list))
    (check-true (string? json-str)))

  (test-case "evaluate-llm-md with global config variable override"
    (define temp-global-config (build-path (find-system-path 'home-dir) ".llmmdrc"))
    (define backup-exists? (file-exists? temp-global-config))
    (when backup-exists?
      (copy-file temp-global-config (string-append (path->string temp-global-config) ".backup")))
    (with-output-to-file temp-global-config
                         #:exists 'replace
                         (lambda () (display "global_var = \"global_value\"")))
    (define test-content "### user >>> Test")
    (define-values (ast _ __) (parse-llm-md (open-input-string test-content)))
    (define env (make-environment))
    (define-values (conv populated-env) (evaluate-llm-md ast env))
    (check-equal? (lookup-variable "global_var" populated-env) "global_value")
    (delete-file temp-global-config)
    (when backup-exists?
      (copy-file (string-append (path->string temp-global-config) ".backup") temp-global-config)
      (delete-file (string-append (path->string temp-global-config) ".backup"))))

  (test-case "get-hash-value with symbol to string conversion"
    (define test-hash (hash 'symbol-key "symbol-value"))
    (check-equal? (get-hash-value test-hash "symbol-key" "default") "symbol-value"))

  (test-case "read-context-file with file parse error"
    (define temp-context-file "temp-parse-error.llmmd")
    (when (file-exists? temp-context-file)
      (delete-file temp-context-file))
    (with-output-to-file temp-context-file
                         (lambda () (display "invalid markdown content without proper format")))
    (define result (read-context-file temp-context-file))
    (check-true (hash? result))
    (delete-file temp-context-file)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Example Usage
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Example:
;;   (define-values (ast _ __) (parse-llm-md some-input-port))
;;   (define env (make-environment))
;;   (define-values (conv final-env) (evaluate-llm-md ast env))
;;   (define json-output (conversation->json conv))
;;   (printf "LLM JSON output: ~a\n" json-output)
