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
         "environment.rkt"          ; Provides environment? and make-environment
         "../llms/parameters.rkt"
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
;; Modified evaluate-llm-md in evaluation.rkt
(define/contract (evaluate-llm-md ast env)
  (-> llm-md-file? environment? conversation?)
  (unless (llm-md-file? ast)
    (error 'evaluate-llm-md "Expected llm-md-file? instance, got: ~v" ast))
  (with-new-context "global"
    (lambda ()
      ;; Extract context message from the AST
      (define context-msg
        (let ([contexts (filter context-message? (llm-md-file-messages ast))])
          (and (pair? contexts) (first contexts))))
      
      (define system-msg
        (if (and context-msg
                 (hash-has-key? (context-message-toml-data context-msg) "system_message")
                 (not (string=? (hash-ref (context-message-toml-data context-msg) "system_message") "")))
            (hash-ref (context-message-toml-data context-msg) "system_message")
            default-system-message))

      (define context-model
        (if (and context-msg
                 (hash-has-key? (context-message-toml-data context-msg) "model"))
            (hash-ref (context-message-toml-data context-msg) "model")
            #f))

      (define context-provider
        (if (and context-msg
                 (hash-has-key? (context-message-toml-data context-msg) "provider"))
            (hash-ref (context-message-toml-data context-msg) "provider")
            #f))

      ;; Get the environment from the current execution context
      (define ctx-env (execution-context-variables (current-execution-context)))
      
      ;; Set model in environment if found in context
      (when context-model
        (set-variable! "llm-model" context-model ctx-env))
      
      ;; Set provider in environment if found in context
      (when context-provider
        (set-variable! "llm-provider" context-provider ctx-env))
      
      ;; Set all context variables in the environment
      (when context-msg
        (for ([(key value) (in-hash (context-message-toml-data context-msg))])
          (define var-name (if (symbol? key) (symbol->string key) key))
          (set-variable! var-name value ctx-env)))

      ;; Extract LLM parameters based on provider
      (define provider-value 
        (or context-provider 
            (lookup-variable "llm-provider" ctx-env)
            'anthropic))

      ;; Extract LLM parameters
      (define llm-params (extract-llm-parameters ctx-env provider-value))
      
      ;; Process non-context (agent) messages
      (define message-hashes
        (for/list ([msg (llm-md-file-messages ast)]
                   #:when (not (context-message? msg)))
          (let* ([result (interpret-message msg ctx-env)]
                 [agent-part (if (list? result) (first result) result)]
                 [content-part (if (and (list? result)
                                        (pair? (rest result)))
                                   (second result)
                                   "")])
            ;; Fix the role - if empty, use "user" as default
            (hash 'role (cond
                          [(or (null? agent-part) (equal? agent-part "()") (not agent-part))
                           "user"]  ; Default to user if empty
                          [else (string-downcase (format "~a" agent-part))])
                  'content
                  (if (list? content-part)
                      (string-join
                       (map (lambda (x) (if (string? x) x (format "~a" x)))
                            (flatten content-part))
                       " ")
                      (if (string? content-part)
                          content-part
                          (format "~a" content-part)))))))
      
      ;; Make conversation using the message hashes, system message, and parameters
      (make-conversation message-hashes system-msg llm-params))))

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
  (require rackunit)
  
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
     (lambda () (evaluate-llm-md "invalid" dummy-env)))))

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
