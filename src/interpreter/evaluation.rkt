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
         json
         racket/list
         rackunit
         "../parser/ast.rkt"         ; Defines llm-md-file? and other AST predicates
         "context.rkt"              ; Provides with-new-context and current-context parameter
         "interpreter.rkt"          ; Provides interpret-message, interpret-agent-chain, etc.
         "../llms/api.rkt"          ; Defines conversation struct, conversation? predicate, and make-conversation
         "../llms/custom-providers.rkt"
         "environment.rkt"          ; Provides environment? and make-environment
         "types.rkt")               ; Provides type predicates

(provide
 (contract-out
  [evaluate-llm-md (-> llm-md-file? environment? conversation?)]
  [conversation->json (-> conversation? string?)]))

;; Default system message when no TOML context message is defined.
(define default-system-message
  "You are a helpful AI assistant.")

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
(define (evaluate-llm-md ast env)
  (unless (llm-md-file? ast)
    (error 'evaluate-llm-md "Expected llm-md-file? instance, got: ~v" ast))
  (with-new-context "global"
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

      ;; Extract system message with improved robustness
      (define system-msg
        (if context-msg
            (let ([toml-data (context-message-toml-data context-msg)])
              ;; For debugging - print the TOML data structure
              (log-debug "TOML data: ~a" toml-data)

              (define system-value (get-hash-value toml-data "system" ""))
              (define system-message-value (get-hash-value toml-data "system_message" ""))

              (cond
                [(and (string? system-value) (not (string=? system-value "")))
                 system-value]
                [(and (string? system-message-value) (not (string=? system-message-value "")))
                 system-message-value]
                [else default-system-message]))
            default-system-message))

      ;; Register providers from context
      (when context-msg
        (with-handlers ([exn:fail? (lambda (e)
                                     (log-error "Error registering custom providers: ~a"
                                                (exn-message e))
                                     #f)])
          ;; Extract and register all providers and models in the context
          (extract-providers-from-context (context-message-toml-data context-msg))))

      ;; Get explicitly specified model from context
      (define default-model
        (get-hash-value
         (and context-msg (context-message-toml-data context-msg))
         "model"
         #f))

      ;; Get any parameters specified for the default model
      (define default-model-parameters
        (get-hash-value
         (and context-msg (context-message-toml-data context-msg))
         "parameters"
         #f))

      ;; Get the environment from the current execution context
      (define ctx-env (execution-context-variables (current-execution-context)))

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
        (get-hash-value
         (and context-msg (context-message-toml-data context-msg))
         "models"
         '()))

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
          (define var-name (if (symbol? key) (symbol->string key) key))
          (set-variable! var-name value ctx-env)))

      ;; Process non-context (agent) messages
      (define message-hashes
        (for/list ([msg (llm-md-file-messages ast)]
                   #:when (not (context-message? msg)))
          (let* ([result (interpret-message msg ctx-env)]
                 ;; If result is a list, assume its first element is agent info and second element is content.
                 [agent-part (if (list? result) (first result) result)]
                 [content-part (if (and (list? result)
                                        (pair? (rest result)))
                                   (second result)
                                   "")])
            ;; Build each message hash with a role and content.
            (hash 'role (string-downcase (format "~a" agent-part))
                  'content
                  (if (list? content-part)
                      (string-join
                       (map (lambda (x) (if (string? x) x (format "~a" x)))
                            (flatten content-part))
                       " ")
                      (if (string? content-part)
                          content-part
                          (format "~a" content-part)))))))

      ;; Make conversation using the message hashes and system message.
      (make-conversation message-hashes system-msg))))


;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Function: conversation->json
;;
;; @description
;;   Converts a conversation struct into a JSON string with keys "messages" and
;;   "system_message".
;;
;; @param conv A conversation struct (conversation?)
;; @return A string? containing the JSON representation of conv.
;;
(define (conversation->json conv)
  (unless (conversation? conv)
    (error 'conversation->json "Expected conversation? instance, got: ~v" conv))
  (jsexpr->string
   (hash 'messages (conversation-messages conv)
         'system_message (conversation-system-message conv))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Unit Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit
           "../parser/parser.rkt")

  ;; Create a dummy context message containing TOML data with a system_message key.
  (define dummy-context
    (context-message (hash "system_message" "System override message")))

  ;; Create a dummy agent message.
  (define dummy-msg
    (agent-message
     (agent-chain
      (list (agent-element (agent (agent-id "User")) #f #f)))
     (list (text-content "Hello, world!"))))

  ;; Dummy AST containing one context and one agent message.
  (define dummy-ast
    (llm-md-file (list dummy-context dummy-msg)))

  ;; Create a simple environment.
  (define dummy-env (make-environment))

  (test-case "evaluate-llm-md returns a conversation with context system message"
             (define conv (evaluate-llm-md dummy-ast dummy-env))
             (check-true (conversation? conv))
             (check-equal? (conversation-system-message conv)
                           "System override message")
             (check-true (list? (conversation-messages conv)))
             (check-true (> (length (conversation-messages conv)) 0))
             (for-each (lambda (msg)
                         (check-true (hash? msg))
                         (check-true (hash-has-key? msg 'role))
                         (check-true (hash-has-key? msg 'content)))
                       (conversation-messages conv)))

  (test-case "evaluate-llm-md uses default system message when no context present"
             (define ast-no-context
               (llm-md-file (list dummy-msg))) ; No context messages.
             (define conv (evaluate-llm-md ast-no-context dummy-env))
             (check-equal? (conversation-system-message conv)
                           default-system-message))

  (test-case "conversation->json returns valid JSON string"
             (define conv (make-conversation
                           (list (hash 'role "user" 'content "Hello"))
                           "Test system prompt"))
             (define json-str (conversation->json conv))
             (check-true (string? json-str))
             (check-true (regexp-match? #rx"messages" json-str))
             (check-true (regexp-match? #rx"system_message" json-str)))

  (test-case "conversation->json error on bad input"
             (check-exn
              exn:fail?
              (lambda () (conversation->json "not a conversation"))))

  (test-case "Round-trip evaluation and serialization"
             (define conv (evaluate-llm-md dummy-ast dummy-env))
             (define json-str (conversation->json conv))
             (check-true (string? json-str))
             (printf "Round-trip JSON output: ~a\n" json-str))

  (test-case "Error in evaluate-llm-md for invalid AST"
             (check-exn
              exn:fail?
              (lambda () (evaluate-llm-md "invalid" dummy-env))))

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
             (define-values (ast start end)
               (parse-llm-md (open-input-string test-llm-md-content)))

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
             (define-values (ast start end)
               (parse-llm-md (open-input-string test-llm-md-content)))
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
             (define-values (ast start end)
               (parse-llm-md (open-input-string test-llm-md-content)))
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
  (define-values (ast start end) 
    (parse-llm-md (open-input-string test-llm-md-content)))
  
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
