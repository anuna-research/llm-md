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
         "../llms/api.rkt" ; Defines conversation struct, conversation? predicate, and make-conversation
         "../llms/custom-providers.rkt"
         "environment.rkt" ; Provides environment? and make-environment
         "types.rkt" ; Provides type predicates
         "utils.rkt")

(provide (contract-out
          [evaluate-llm-md
           (->* (llm-md-file? environment?) (#:input-content (or/c string? #f)) conversation?)]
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
  (log-debug "Reading context from file: ~a" path)
  (define file-path (resolve-file-path path))

  (if file-path
      (with-handlers ([exn:fail?
                       (lambda (e)
                         (log-error "Error reading context file ~a: ~a" file-path (exn-message e))
                         (make-hash))])
        (log-info "Parsing context file: ~a" file-path)
        (define-values (ast start end)
          (with-input-from-file file-path (lambda () (parse-llm-md (current-input-port)))))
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
        (log-error "Context file not found: ~a" path)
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
;;   It scans the list of messages in the AST:
;;     • If a message is a context-message, its TOML data is inspected for a key
;;       "system_message" (and a non-empty value is used as the system prompt).
;;     • For any non-context message (agent message), interpret-message is called.
;;       The result is assumed to contain a "role" (from the agent part) and "content"
;;       (from the command or text content). Each such message is converted to a hash
;;       with keys 'role and 'content.
;;
;;   Note on operation precedence: The parser itself enforces operator precedence
;;   so evaluation simply traverses the AST.
;;
;; @param ast A parsed LLM‑MD file (llm-md-file?)
;; @param env The interpreter environment (environment?)
;; @return A conversation? struct containing evaluated message hashes and a system message.
(define (evaluate-llm-md ast env #:input-content [input-content #f])
  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Error in evaluate-llm-md: ~a" (exn->string e))
                               (raise e))])
    (unless (llm-md-file? ast)
      (error 'evaluate-llm-md "Expected llm-md-file? instance, got: ~v" ast))

    (log-debug "AST in evaluate-llm-md-ast ~a" ast)

    (with-new-context
     "global"
     (lambda ()
       ;; Extract context message from the AST
       (define context-msg
         (let ([contexts (filter context-message? (llm-md-file-messages ast))])
           (and (pair? contexts) (first contexts))))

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

       ;; Get the environment from the current execution context
       (define ctx-env (execution-context-variables (current-execution-context)))

       ;; Set the input content if provided
       (when input-content
         (log-info "Setting input variable to ~a" input-content)
         (set-variable! "input" input-content ctx-env))

       ;; 1. Load global config from ~/.llmmdrc (lowest priority)
       (log-debug "Loading global configuration")
       (define global-config (read-global-config))
       (for ([(key value) (in-hash global-config)])
         (define var-name
           (if (symbol? key)
               (symbol->string key)
               key))
         (log-debug "Setting global variable: ~a = ~a" var-name value)
         (set-variable! var-name value ctx-env))

       ;; 2. Load context files if specified (medium priority)
       (when context-msg
         (define context-value (get-hash-value (context-message-toml-data context-msg) "context" #f))
         (when context-value
           (log-info "Found 'context' key in context message: ~a" context-value)
           (define context-configs (process-context-files context-value))
           (for ([config context-configs])
             (for ([(key value) (in-hash config)])
               (define var-name
                 (if (symbol? key)
                     (symbol->string key)
                     key))
               (log-debug "Setting variable from context file: ~a = ~a" var-name value)
               (set-variable! var-name value ctx-env)))))

       ;; 3. Set all local context variables (highest priority)
       (when context-msg
         (log-debug "Setting local context variables")
         (for ([(key value) (in-hash (context-message-toml-data context-msg))])
           (define var-name
             (if (symbol? key)
                 (symbol->string key)
                 key))
           ;; Skip the 'context' key as it's not a direct variable
           (unless (or (equal? var-name "context") (equal? var-name 'context))
             (log-debug "Setting local variable: ~a = ~a" var-name value)
             (set-variable! var-name value ctx-env))))

       ;; Check for root_dir variable
       (define root-dir (get-hash-value (context-message-toml-data context-msg) "root-dir" #f))
       (when (and root-dir (string? root-dir))
         (log-info "Setting root directory to: ~a" root-dir)
         ;; Convert relative path to absolute if needed
         (define absolute-root-dir
           (if (relative-path? root-dir)
               (path->string (simplify-path (build-path (current-directory) root-dir) #f))
               (path->string (simplify-path (string->path root-dir) #f))))
         ;; Set the parameter for the whole application
         (current-root-directory absolute-root-dir))

       ;; Continue with existing system message extraction and processing
       (define system-msg
         (if context-msg
             (let ([toml-data (context-message-toml-data context-msg)])
               (log-debug "TOML data: ~a" toml-data)

               (define system-value (get-hash-value toml-data "system" ""))
               (define system-message-value (get-hash-value toml-data "system_message" ""))

               (cond
                 [(and (string? system-value) (not (string=? system-value ""))) system-value]
                 [(and (string? system-message-value) (not (string=? system-message-value "")))
                  system-message-value]
                 [else default-system-message]))
             default-system-message))

       ;; The rest of the original function remains unchanged...
       (when context-msg
         (with-handlers ([exn:fail? (lambda (e)
                                      (log-error "Error registering custom providers: ~a"
                                                 (exn-message e))
                                      #f)])
           (extract-providers-from-context (context-message-toml-data context-msg))))

       ;; Get explicitly specified model from context
       (define default-model
         (get-hash-value (and context-msg (context-message-toml-data context-msg)) "model" #f))

       ;; Get any parameters specified for the default model
       (define default-model-parameters
         (get-hash-value (and context-msg (context-message-toml-data context-msg)) "parameters" #f))

       ;; Set the input content if provided
       (when input-content
         (log-info "Setting input variable to ~a" input-content)
         (set-variable! "input" input-content ctx-env))

       ;; If we have a default model URN and parameters, associate them
       (when (and default-model
                  default-model-parameters
                  (string? default-model)
                  (regexp-match? #rx"^urn:llm:" default-model))
         (with-handlers ([exn:fail? (lambda (e)
                                      (log-error "Error associating parameters with default model: ~a"
                                                 (exn-message e)))])
           (define match (regexp-match #rx"^urn:llm:([^:]+):(.*)$" default-model))
           (when match
             (define provider-str (list-ref match 1))
             (define model-name (list-ref match 2))

             ;; Use set-model-parameters! to associate parameters
             (log-info "Associating parameters with default model ~a" model-name)
             (set-model-parameters! model-name default-model-parameters))))

       ;; Extract models list if present
       (define models-list
         (get-hash-value (and context-msg (context-message-toml-data context-msg)) "models" '()))

       ;; Process each model definition
       (when (and (list? models-list) (not (null? models-list)))
         (for ([model-def models-list])
           (when (hash? model-def)
             (with-handlers ([exn:fail? (lambda (e)
                                          (log-error "Error processing model definition: ~a"
                                                     (exn-message e)))])
               ;; Extract model fields with improved robustness
               (define model-name (get-hash-value model-def "name" #f))
               (define model-urn (get-hash-value model-def "urn" #f))
               (define model-params (get-hash-value model-def "parameters" #f))

               (when (and model-name model-urn)
                 ;; Store model URN for reference by name
                 (set-variable! model-name model-urn ctx-env)

                 ;; If the model URN is a valid LLM URN, extract the actual model identifier
                 ;; and associate parameters with it
                 (when (and model-params (regexp-match? #rx"^urn:llm:" model-urn))
                   (define match (regexp-match #rx"^urn:llm:([^:]+):(.*)$" model-urn))
                   (when match
                     (define model-id (list-ref match 2))
                     (log-info "Associating parameters with model ~a (~a)" model-name model-id)
                     ;; Use set-model-parameters! to associate parameters
                     (set-model-parameters! model-id model-params))))))))

       ;; Set the default model in the environment
       (when default-model
         (set-variable! "llm-model" default-model ctx-env))

       ;; Set all context variables in the environment
       (when context-msg
         (for ([(key value) (in-hash (context-message-toml-data context-msg))])
           (define var-name
             (if (symbol? key)
                 (symbol->string key)
                 key))
           (set-variable! var-name value ctx-env)))

       ;; Process non-context (agent) messages
       (define message-hashes
         (for/list ([msg (llm-md-file-messages ast)]
                    #:when (not (context-message? msg)))
           (let* ([result (interpret-message msg ctx-env)]
                  ;; If result is a list, assume its first element is agent info and second element is content.
                  [agent-part (if (list? result)
                                  (first result)
                                  result)]
                  [content-part (if (and (list? result) (pair? (rest result)))
                                    (second result)
                                    "")])
             ;; Build each message hash with a role and content.
             (define role
               (cond
                 [(list? agent-part) (string-downcase (car agent-part))]
                 [(symbol? agent-part) (string-downcase (symbol->string agent-part))]
                 [else (string-downcase (format "~a" agent-part))]))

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
                 [else (format "~a" content-part)]))

             ;; Create the message hash
             (hash 'role role 'content processed-content))))

       ;; Make conversation using the message hashes and system message.
       (define evaluated-conversation (make-conversation message-hashes system-msg))
       (log-debug "evaluated-conversation ~a" evaluated-conversation)
       evaluated-conversation))))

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
