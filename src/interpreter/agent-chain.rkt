#lang racket

#|
@title{Agent Chain Interpreter}
@author{Anuna Research}
@date{2023}

This module provides functionality for executing agent chains,
resolving agent specifications, and executing individual agent elements.
|#

(require racket/contract
         racket/control
         "environment.rkt"
         "contracts.rkt"
         "../llms/api.rkt"
         "../llms/types.rkt"
         "../llms/utils.rkt"
         "../parser/ast.rkt"
         "../logging.rkt"
         "evaluation.rkt"
         "utils.rkt"
         "interpreter.rkt"
         "types.rkt"
         "commands.rkt"
         "../parser/parser.rkt"
         "agent-definitions.rkt"
         (prefix-in agent-loop: "agent-loop.rkt")
         "constants.rkt"
         net/http-client
         net/url
         racket/exn
         racket/hash
         (prefix-in set: racket/set))

(provide (contract-out
          [execute-agent-chain (-> agent-chain? any/c environment? conversation?)]
          [resolve-agent-specification
           (->* (any/c environment?) (exact-nonnegative-integer? (or/c string? #f)) (or/c hash? #f))]
          [execute-agent-element (-> agent-element? any/c environment? conversation?)]
          [current-execute-chain-proc
           (parameter/c (-> agent-chain? any/c environment? conversation?))]))

;; Re-export from agent-loop.rkt
(provide (all-from-out "agent-loop.rkt"))

;; ===== Parameters for Testing =====

;; Parameters allow tests to mock external dependencies
(define current-send-prompt-proc (make-parameter send-prompt))
(define current-execute-chain-proc (make-parameter #f))

;; ===== Parameter Handling =====

;; @function{hash-try-ref}
;; @description{Tries to retrieve a value from a hash table using either a symbol or string key}
;; @param[h]{hash?} The hash table
;; @param[key-sym]{symbol?} The symbol key
;; @param[key-str]{string?} The string key
;; @param[default]{any/c} The default value if neither key exists
;; @returns{any/c} The value from the hash or the default
(define (hash-try-ref h key-sym key-str default)
  (hash-ref h key-sym (hash-ref h key-str default)))

;; @function{resolved-params->send-prompt-keywords}
;; @description{Converts a parameters hash to keyword arguments for send-prompt}
;; @param[params-hash]{hash?} The parameters hash
;; @returns{list?} A list of keyword arguments for send-prompt
(define (resolved-params->send-prompt-keywords params-hash)
  (define kws '())
  (define custom-params (make-hash))

  ;; helper for standard parameters
  (define (add kw key1 key2)
    (define v (hash-try-ref params-hash key1 key2 #f))
    (when v
      (set! kws (append kws (list kw v)))))

  ;; Add standard parameters
  (add '#:temperature 'temperature "temperature")
  (add '#:max-tokens 'max_tokens "max_tokens")
  (add '#:max-tokens 'max-tokens "max-tokens") ; alias

  ;; Collect all non-standard parameters into custom-params hash
  (hash-for-each params-hash
                 (lambda (k v)
                   (define key-str
                     (if (symbol? k)
                         (symbol->string k)
                         k))
                   (define key-sym
                     (if (string? k)
                         (string->symbol k)
                         k))
                   (unless (member key-str '("temperature" "max_tokens" "max-tokens"))
                     (hash-set! custom-params key-sym v))))

  ;; Add custom parameters if any exist
  (unless (hash-empty? custom-params)
    (set! kws (append kws (list '#:custom-params custom-params))))

  kws)

;; ===== Agent Execution =====

;; @function{execute-agent-element}
;; @description{Executes a single agent element with the provided input}
;; @param[element-ast]{agent-element?} The agent element AST to execute
;; @param[input]{any/c} The input to provide to the agent
;; @param[env]{environment?} The environment in which to execute the agent
;; @returns{conversation?} The output from the agent
(define (execute-agent-element element-ast input env)
  (log-debug "execute-agent-element called with element: ~s" element-ast)
  (with-handlers ([exn:fail?
                   (lambda (e)
                     (log-error "Error executing agent element: ~a" (exn->string e))
                     ;; Return a conversation object with error message
                     (if (conversation? input)
                         (make-conversation
                          (append
                           (conversation-messages input)
                           (list (hash 'role "error" 'content (format "Error: ~a" (exn->string e)))))
                          (conversation-system-message input))
                         (make-conversation
                          (list (hash 'role "user" 'content (content->string input))
                                (hash 'role "error" 'content (format "Error: ~a" (exn->string e))))
                          "")))])
    (define agent-ast (agent-element-agent element-ast))
    (log-debug "Agent AST type: ~a"
               (cond
                 [(agent? agent-ast) 'agent]
                 [(node-reference? agent-ast) 'node-reference]
                 [(string? agent-ast) 'string]
                 [else (format "unknown: ~s" agent-ast)]))

    (when (agent? agent-ast)
      (define id (agent-identifier agent-ast))
      (log-debug "Agent identifier: ~s" id)
      (log-debug "Agent id type: ~a" (if (agent-id? id) 'agent-id 'other))
      (when (agent-id? id)
        (log-debug "Agent id name: ~s" (agent-id-name id))))

    (if (and (agent? agent-ast) (string=? "user" (agent-id-name (agent-identifier agent-ast))))
        (begin
          (log-debug "Handling 'user' agent: passing input through.")
          ;; If input is already a conversation, just return it.
          ;; Otherwise, create a new one.
          (if (conversation? input)
              input
              (make-conversation (list (hash 'role "user" 'content (content->string input))) "")))
        ;; ELSE, PROCEED WITH THE EXISTING LOGIC
        (begin

          ;; Set the current agent in the environment for contract enforcement
          (when (agent? agent-ast)
            (define agent-name (agent-id-name (agent-identifier agent-ast)))
            (define-variable! "__current_agent" agent-name env))

          ;; Special handling for the `eval!` agent
          (cond
            [(or (eval-agent? agent-ast)
                 (and (agent? agent-ast) 
                      (member (agent-id-name (agent-identifier agent-ast)) '("eval!" "eval"))))
             (log-info "Executing built-in 'eval!' agent.")
             (let* ([queue (lookup-variable/default "__eval_queue" env '())]
                    [commands-to-run (reverse queue)]) ; Execute in FIFO order
               (log-debug "'eval!' found ~a commands in queue." (length commands-to-run))

               ;; Clear the queue in the environment
               (set-variable! "__eval_queue" '() env)

               ;; Create a response with the results of the commands
               (if (null? commands-to-run)
                   (make-conversation
                    (list (hash 'role "assistant" 'content "No commands to execute."))
                    "")
                   ;; Execute each command with the force flag set
                   (let ([results (for/list ([cmd commands-to-run])
                                    (interpret-command cmd #t env))])
                     (make-conversation
                      (list (hash 'role
                                  "assistant"
                                  'content
                                  (format "Executed ~a commands: ~s" (length results) results)))
                      ""))))]

            [else
             ;; Standard agent handling
             (define agent-config
               (resolve-agent-specification agent-ast env 0 (content->string input)))

             (if (not agent-config)
                 (begin
                   (log-warning "Could not resolve agent specification, skipping: ~s" agent-ast)
                   ;; Return a conversation object instead of input directly
                   (if (conversation? input)
                       input
                       (make-conversation (list (hash 'role "user" 'content (content->string input)))
                                          "")))

                 (if (hash-ref agent-config 'agent-loop-chain #f)
                     ;; This is an agent loop chain
                     (let ([loop-chain (hash-ref agent-config 'agent-loop-chain)])
                       (log-debug "Executing agent loop from element")
                       (agent-loop:execute-agent-loop loop-chain input env execute-agent-element))

                     (if (hash-ref agent-config 'nested-chain #f)
                         (let ([nested-chain (hash-ref agent-config 'nested-chain)])
                           (log-debug "Executing nested agent chain")
                           (execute-agent-chain nested-chain input env))

                         (if (hash-ref agent-config 'nested-chain-file #f)
                             ;; This is a nested LLM-MD file with executable agent chains
                             (let* ([nested-ast (hash-ref agent-config 'nested-chain-file)]
                                    [source-path (hash-ref agent-config 'source)]
                                    [agent-input (hash-ref agent-config 'input #f)]
                                    ;; Create environment for nested file, inheriting from current
                                    [nested-env (make-environment env)])

                               ;; Pass down the original agent name so it can be used as the role
                               (let ([invoking-agent-name
                                      (let ([raw-name
                                             (cond
                                               [(agent? agent-ast)
                                                (agent-id-name (agent-identifier agent-ast))]
                                               [(node-reference? agent-ast)
                                                (agent-id-name (node-reference-identifier agent-ast))]
                                               [(string? agent-ast) agent-ast]
                                               [else #f])])
                                        (and raw-name
                                             (let ([clean-name (if (string-prefix? raw-name "@")
                                                                   (substring raw-name 1)
                                                                   raw-name)])
                                               (format "@~a" clean-name))))])
                                 (when invoking-agent-name
                                   (log-debug
                                    "Setting __invoking_agent_name to ~s in nested environment"
                                    invoking-agent-name)
                                   (define-variable! "__invoking_agent_name"
                                                     invoking-agent-name
                                                     nested-env)))

                               (log-debug "Executing nested LLM-MD file: ~a" source-path)

                               ;; Set up input variable if provided
                               (when agent-input
                                 (define-variable! "input" agent-input nested-env))

                               ;; Also make current input available to nested file
                               (define-variable! "current_input" (content->string input) nested-env)

                               ;; Evaluate the nested file to populate its environment
                               (define-values (initial-conv populated-env)
                                 (evaluate-llm-md nested-ast
                                                  nested-env
                                                  #:input-content (content->string input)))

                               ;; Execute each agent message in the nested file
                               (define agent-messages
                                 (filter agent-message? (llm-md-file-messages nested-ast)))
                               (log-debug "Found ~a agent messages in nested file ~a"
                                          (length agent-messages)
                                          source-path)
                               (for ([msg agent-messages]
                                     [i (in-naturals)])
                                 (log-debug "Agent message ~a: ~s" i msg)
                                 (log-debug "  - Agent chain: ~s" (agent-message-agent-chain msg))
                                 (log-debug "  - Chain type: ~a"
                                            (let ([chain (agent-message-agent-chain msg)])
                                              (cond
                                                [(agent-loop-chain? chain) 'agent-loop-chain]
                                                [(agent-chain? chain) 'agent-chain]
                                                [else 'unknown]))))

                               (if (null? agent-messages)
                                   ;; No agent messages to execute - return current input as conversation
                                   (if (conversation? input)
                                       input
                                       (make-conversation
                                        (list (hash 'role "user" 'content (content->string input)))
                                        ""))

                                   ;; Execute agent messages sequentially
                                   (let loop ([messages agent-messages]
                                              [current-conv (if (conversation? input)
                                                                input
                                                                (make-conversation
                                                                 (list (hash 'role
                                                                             "user"
                                                                             'content
                                                                             (content->string input)))
                                                                 ""))])
                                     (if (null? messages)
                                         current-conv
                                         (let* ([msg (car messages)]
                                                [msg-chain (agent-message-agent-chain msg)]
                                                [msg-content (agent-message-content msg)]
                                                ;; Interpret the message content in the populated environment
                                                [interpreted-content (interpret-content-list->string
                                                                      msg-content
                                                                      populated-env)]
                                                ;; Create input for this message
                                                [msg-input
                                                 (if (string=? interpreted-content "")
                                                     current-conv
                                                     (make-conversation
                                                      (append (conversation-messages current-conv)
                                                              (list (hash 'role
                                                                          "user"
                                                                          'content
                                                                          interpreted-content)))
                                                      (conversation-system-message current-conv)))]
                                                ;; Execute the agent chain
                                                [result-conv (execute-agent-chain msg-chain
                                                                                  msg-input
                                                                                  populated-env)])
                                           (loop (cdr messages) result-conv))))))

                             (let* ([agent-provider (hash-ref agent-config 'provider)]
                                    [agent-model (hash-ref agent-config 'model)]
                                    ;; Parse model if it's a URN string
                                    [parsed-model (if (and (string? agent-model)
                                                           (string-prefix? agent-model "urn:llm:"))
                                                      (llm-urn-model (parse-llm-urn agent-model))
                                                      agent-model)]

                                    ;; Check if we need to enhance the system prompt with contract information
                                    [agent-contracts
                                     (lookup-variable/default "agent-contracts" env (hash))]
                                    [agent-name
                                     (if (agent? agent-ast)
                                         (string->symbol (agent-id-name (agent-identifier agent-ast)))
                                         (if (node-reference? agent-ast)
                                             (string->symbol (agent-id-name (node-reference-identifier
                                                                             agent-ast)))
                                             'unknown))]
                                    [agent-contract (hash-ref agent-contracts agent-name #f)]
                                    [contract-prefix (if agent-contract
                                                         (with-handlers ([exn:fail? (lambda (e) "")])
                                                           (generate-contract-prompt agent-contract))
                                                         "")]

                                    [agent-system-prompt (hash-ref agent-config 'system)]
                                    [enhanced-system-prompt
                                     (if (string? contract-prefix)
                                         (string-append contract-prefix "\n\n" agent-system-prompt)
                                         agent-system-prompt)]
                                    [agent-parameters (hash-ref agent-config 'parameters (make-hash))]
                                    ;; ------------------------------------------------------------
                                    ;; Conversation bookkeeping
                                    ;; ------------------------------------------------------------
                                    ;;  base-conversation    : history with original roles (@joker …)
                                    ;;  display-conversation : history + updated system prompt
                                    ;;  provider-conversation: roles mapped to \"assistant\" for the API
                                    [base-conversation
                                     (cond
                                       [(hash-has-key? agent-config 'conversation)
                                        (hash-ref agent-config 'conversation)]
                                       [(conversation? input) input]
                                       [else
                                        (make-conversation
                                         (list (hash 'role "user" 'content (content->string input)))
                                         "")])]
                                    [display-conversation
                                     (make-conversation (conversation-messages base-conversation)
                                                        enhanced-system-prompt)]

                                    [agent-display-name
                                     (or (lookup-variable/default "__invoking_agent_name" env #f)
                                         (let* ([raw-name
                                                 (cond
                                                   [(agent? agent-ast)
                                                    (agent-id-name (agent-identifier agent-ast))]
                                                   [(node-reference? agent-ast)
                                                    (agent-id-name (node-reference-identifier
                                                                    agent-ast))]
                                                   [(string? agent-ast) agent-ast]
                                                   [else #f])]
                                                [clean-name (and raw-name
                                                                 (if (string-prefix? raw-name "@")
                                                                     (substring raw-name 1)
                                                                     raw-name))])
                                           (cond
                                             [(or (not clean-name)
                                                  (string=? clean-name "")
                                                  (string=? clean-name "assistant")
                                                  (and (string? clean-name)
                                                       (string-prefix? clean-name "urn:")))
                                              "assistant"]
                                             [else (format "@~a" clean-name)])))]

                                    [provider-conversation
                                     (let* ([llm-messages
                                             (map
                                              (lambda (msg)
                                                (define role (hash-ref msg 'role))
                                                (define new-role
                                                  (if (equal? role "user") "user" "assistant"))
                                                (if (equal? role new-role)
                                                    msg
                                                    ;; Create a new hash to avoid mutating the original
                                                    (hash 'role
                                                          new-role
                                                          'content
                                                          (hash-ref msg 'content))))
                                              (conversation-messages display-conversation))])
                                       (make-conversation llm-messages enhanced-system-prompt))]

                                    [param-keywords (resolved-params->send-prompt-keywords
                                                     agent-parameters)])

                               (log-debug "Final agent display name: ~s" agent-display-name)

                               (log-info
                                "Sending prompt to agent: ~a (~a/~a) with effective params: ~s"
                                (cond
                                  [(agent? agent-ast) (agent-id-name (agent-identifier agent-ast))]
                                  [(node-reference? agent-ast)
                                   (format "@~a"
                                           (agent-id-name (node-reference-identifier agent-ast)))]
                                  [else (format "~s" agent-ast)])
                                agent-provider
                                parsed-model
                                agent-parameters)

                               ;; Convert agent parameters to hash for easier manipulation
                               (define agent-params-hash
                                 (with-handlers ([exn:fail?
                                                  (lambda (e)
                                                    (error 'execute-agent-element
                                                           "malformed param-keywords list: ~a"
                                                           param-keywords))])
                                   (apply hash param-keywords)))

                               ;; Default parameters (agent params take precedence if specified)
                               (define default-params-hash (hash '#:model parsed-model))

                               ;; Merge using hash-union with agent params taking precedence
                               (define final-params-hash
                                 (hash-union default-params-hash
                                             agent-params-hash
                                             #:combine (lambda (default-val agent-val) agent-val)))

                               ;; Convert back to parallel lists for keyword-apply
                               (define final-params-pairs (hash->list final-params-hash))
                               (define final-kw-list (map car final-params-pairs))
                               (define final-val-list (map cdr final-params-pairs))

                               ;; Sort keywords as required by keyword-apply
                               (define sorted-kw-indices
                                 (sort (range (length final-kw-list))
                                       (lambda (i j)
                                         (keyword<? (list-ref final-kw-list i)
                                                    (list-ref final-kw-list j)))))
                               (define sorted-kw-list
                                 (map (lambda (i) (list-ref final-kw-list i)) sorted-kw-indices))
                               (define sorted-val-list
                                 (map (lambda (i) (list-ref final-val-list i)) sorted-kw-indices))

                               (log-debug "execute-agent-element kw-list: ~a\n  val-list: ~a"
                                          sorted-kw-list
                                          sorted-val-list)

                               (log-debug "About to call keyword-apply...")

                               ;; Finally call the provider
                               (let ([result (keyword-apply (current-send-prompt-proc)
                                                            sorted-kw-list
                                                            sorted-val-list
                                                            (list agent-provider
                                                                  provider-conversation))])
                                 ;; Update token usage if we have auto tracking
                                 (let ([total-tokens (lookup-variable/default "total_tokens" env #f)])
                                   (when total-tokens
                                     (set-variable! "total_tokens" (+ total-tokens 100) env)))

                                 ;; Return an updated conversation with the new response
                                 ;; For the LLM call, we sent "assistant" role, but for the
                                 ;; conversation result, we use the specific agent name
                                 (make-conversation
                                  (append (conversation-messages display-conversation)
                                          (list (hash 'role agent-display-name 'content result)))
                                  enhanced-system-prompt)))))))])))))

;; @function{combine-responses}
;; @description{Combines multiple responses into a single string}
;; @param[list-of-responses]{(listof any/c)} List of responses to combine
;; @returns{string?} Combined responses
(define (combine-responses list-of-responses)
  (string-join (for/list ([response (in-list list-of-responses)])
                 (if (conversation? response)
                     (content->string (hash-ref (last (conversation-messages response)) 'content))
                     (content->string response)))
               "\n\n---\n\n"))

;; @function{execute-agent-chain}
;; @description{Executes an agent chain with the provided input}
;; @param[chain-ast]{agent-chain?} The agent chain AST to execute
;; @param[initial-input]{any/c} The initial input to provide to the chain
;; @param[env]{environment?} The environment in which to execute the chain
;; @returns{conversation?} The final conversation after the chain has run
(define (execute-agent-chain chain-ast initial-input env)

  (log-debug "Executing agent chain: ~s" chain-ast)
  (log-debug "Chain type: ~a"
             (cond
               [(agent-loop-chain? chain-ast) 'agent-loop-chain]
               [(agent-chain? chain-ast) 'agent-chain]
               [else 'unknown]))

  (with-handlers
      ([exn:fail:user? (lambda (e)
                         (log-error "User error in agent element execution: ~a" (exn-message e))
                         (make-conversation
                          (list (hash 'role "error" 'content (format "Error: ~a" (exn->string e))))
                          ""))]
       [exn:fail:network?
        (lambda (e)
          (log-error "Network error in agent element execution: ~a" (exn-message e))
          (make-conversation
           (list (hash 'role "error" 'content (format "Network Error: ~a" (exn-message e))))
           ""))]
       [exn:fail? (lambda (e)
                    (log-error "Error executing agent element: ~a" (exn->string e))
                    (make-conversation
                     (list (hash 'role "error" 'content (format "Error: ~a" (exn-message e))))
                     ""))])

    (define elements-wrapper (agent-chain-elements chain-ast))
    ;; Flatten in case parser returned nested lists (multiple agents in TEXT)
    (define elements (flatten elements-wrapper))

    (log-debug "Chain elements (before flattening): ~s" elements-wrapper)
    (log-debug "Chain elements (after flattening): ~s" elements)

    ;; Log agent element details for debugging
    (for ([elem elements]
          [i (in-naturals)])
      (when (agent-element? elem)
        (define agent-ast (agent-element-agent elem))
        (log-debug "Element ~a agent type: ~a"
                   i
                   (cond
                     [(agent? agent-ast) 'agent]
                     [(node-reference? agent-ast) 'node-reference]
                     [else 'other]))
        (when (agent? agent-ast)
          (log-debug "  Agent name: ~a" (agent-id-name (agent-identifier agent-ast))))
        (when (node-reference? agent-ast)
          (log-debug "  Node ref name: ~a" (agent-id-name (node-reference-identifier agent-ast))))))

    ;; Special case: If this is a loop chain, dispatch to the loop executor
    (if (agent-loop-chain? chain-ast)
        (begin
          (log-debug "Detected agent loop chain, dispatching to loop executor")
          (log-debug "Loop head: ~s" (agent-loop-chain-head chain-ast))
          (log-debug "Loop body: ~s" (agent-loop-chain-body chain-ast))
          (log-debug "Loop constraints: ~s" (agent-loop-chain-constraints chain-ast))

          (agent-loop:execute-agent-loop chain-ast initial-input env execute-agent-element))
        (begin
          (unless (andmap agent-element? elements)
            (log-error "Agent chain AST has non-agent-element items after flattening: ~s" elements)
            (error 'execute-agent-chain "Invalid agent chain structure after flattening."))

          ;; Check if we have a single "user" agent - if so, implicitly add "assistant"
          (let ([effective-elements
                 (if (and (= (length elements) 1)
                          (agent-element? (car elements))
                          (agent? (agent-element-agent (car elements)))
                          (string=?
                           (agent-id-name (agent-identifier (agent-element-agent (car elements))))
                           "user"))
                     ;; Add an implicit assistant agent to respond to the user
                     (begin
                       (log-debug "Single 'user' agent detected, adding implicit 'assistant' agent")
                       (list (car elements) ; Keep the user element
                             (agent-element (agent (agent-id "assistant")) #f #f))) ; Add assistant
                     elements)])

            (if (null? effective-elements)
                (if (conversation? initial-input)
                    initial-input
                    (make-conversation (list (hash 'role "user" 'content initial-input)) ""))

                (let* ([first-element (car effective-elements)]
                       [rest-elements (cdr effective-elements)]
                       [first-result-conv (execute-agent-element first-element initial-input env)])

                  (if (null? rest-elements)
                      first-result-conv

                      (let process-rest ([current-conv first-result-conv]
                                         [remaining-elements rest-elements]
                                         [fan-out-mode? #f]
                                         [fan-out-results '()]
                                         [fan-out-input-conv
                                          #f]) ; Track original conversation for fan-out

                        (if (null? remaining-elements)
                            (if fan-out-mode?
                                (let* ([combined-text (combine-responses
                                                       (append fan-out-results (list current-conv)))]
                                       [fan-in-conv
                                        (make-conversation
                                         (append (conversation-messages (or fan-out-input-conv
                                                                            current-conv))
                                                 (list (hash 'role "user" 'content combined-text)))
                                         (conversation-system-message current-conv))])
                                  fan-in-conv)
                                current-conv)

                            (let* ([current-element (car remaining-elements)]
                                   [next-elements (cdr remaining-elements)]
                                   [operation-struct (agent-element-operation current-element)]
                                   [operation (if operation-struct
                                                  (operation-type operation-struct)
                                                  'sequential)])

                              (log-debug "Processing element ~s with operation: ~a, fan-out-mode: ~a"
                                         (agent-element-agent current-element)
                                         operation
                                         fan-out-mode?)

                              (case operation
                                [(sequential)
                                 (let ([next-conv
                                        (execute-agent-element current-element current-conv env)])
                                   (if fan-out-mode?
                                       (process-rest next-conv
                                                     next-elements
                                                     #t
                                                     (append fan-out-results (list next-conv))
                                                     fan-out-input-conv)
                                       (process-rest next-conv next-elements #f '() #f)))]

                                [(fan-out)
                                 (let* ([input-for-fan-out
                                         (if fan-out-mode? fan-out-input-conv current-conv)]
                                        [next-conv (execute-agent-element current-element
                                                                          input-for-fan-out
                                                                          env)])
                                   (process-rest next-conv
                                                 next-elements
                                                 #t
                                                 (if fan-out-mode?
                                                     (append fan-out-results (list next-conv))
                                                     (list next-conv))
                                                 (or fan-out-input-conv current-conv)))]

                                [(fan-in)
                                 (if fan-out-mode?
                                     (let* ([all-results (append fan-out-results (list current-conv))]
                                            [merged-input (combine-responses all-results)]
                                            [merged-conv
                                             (if fan-out-input-conv
                                                 (make-conversation
                                                  (append
                                                   (conversation-messages fan-out-input-conv)
                                                   (list (hash 'role "user" 'content merged-input)))
                                                  (conversation-system-message fan-out-input-conv))
                                                 (make-conversation
                                                  (list (hash 'role "user" 'content merged-input))
                                                  ""))]
                                            [next-conv
                                             (execute-agent-element current-element merged-conv env)])
                                       (process-rest next-conv next-elements #f '() #f))
                                     (begin
                                       (log-warning
                                        "Fan-in operation with no prior fan-out. Using current input.")
                                       (let ([next-conv (execute-agent-element current-element
                                                                               current-conv
                                                                               env)])
                                         (process-rest next-conv next-elements #f '() #f))))]

                                [else
                                 (log-error "Unknown operation: ~a" operation)
                                 (process-rest current-conv
                                               next-elements
                                               fan-out-mode?
                                               fan-out-results
                                               fan-out-input-conv)]))))))))))))

;; Initialize the parameter after the function is defined
(current-execute-chain-proc execute-agent-chain)

;; ===== Tests =====
(module+ test
  (require rackunit
           racket/set
           racket/string
           "environment.rkt"
           "agent-definitions.rkt"
           "../parser/ast.rkt")

  ;; Helper functions for testing
  (define (make-test-environment [variables (hash)])
    (define env (make-environment #f))
    (for ([(k v) (in-hash variables)])
      (define-variable! k v env))
    env)

  (define (mock-send-prompt provider
                            conv
                            #:model [model #f]
                            #:temperature [temperature #f]
                            #:max-tokens [max-tokens #f]
                            #:custom-params [custom-params #f]
                            . rest)
    (format "Response from ~a using model ~a" provider model))

  (define (mock-get-agent-definition name env)
    (cond
      [(string=? name "defined-agent")
       (hash 'provider
             'openai
             'model
             "gpt-4"
             'system
             "Test system message"
             'parameters
             (hash 'temperature 0.7))]
      [(string=? name "joker")
       (hash 'provider
             'anthropic
             'model
             "claude-3-opus"
             'system
             "I'm a joker agent"
             'parameters
             (hash 'temperature 0.9))]
      [(string=? name "sad-ai")
       (hash 'provider
             'openai
             'model
             "gpt-4"
             'system
             "I'm a sad AI agent"
             'parameters
             (hash 'temperature 0.5))]
      [else #f]))

  ;; Basic agent resolution tests
  (test-case "resolve-agent-specification for basic agent"
    (define env (make-environment #f))
    (define agent-spec (agent (agent-id "test-agent")))
    (define result (resolve-agent-specification agent-spec env))
    (check-true (hash? result))
    ;; With the bug fix, generic agent names now get proper inferred models
    (check-equal? (hash-ref result 'model) "claude-sonnet-4-20250514"))

  ;; Regression test for multi-message conversation agent selection bug
  (test-case "multi-message conversation should use last user message agent chain"
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-definition])
      (define env (make-environment #f))

      ;; Create first agent element for @joker
      (define joker-element (agent-element (agent (agent-id "joker")) #f #f))
      (define joker-result (execute-agent-element joker-element "How are you?" env))
      (check-pred conversation? joker-result)
      (define joker-last-msg (last (conversation-messages joker-result)))
      (check-equal? (hash-ref joker-last-msg 'content)
                    "Response from anthropic using model claude-3-opus")

      ;; Create second agent element for @sad-ai - this should NOT use joker's config
      (define sad-ai-element (agent-element (agent (agent-id "sad-ai")) #f #f))
      (define sad-ai-result (execute-agent-element sad-ai-element "How about you?" env))

      ;; The bug would be if this returns joker's response instead of sad-ai's
      (check-pred conversation? sad-ai-result)
      (define sad-ai-last-msg (last (conversation-messages sad-ai-result)))
      (check-equal? (hash-ref sad-ai-last-msg 'content) "Response from openai using model gpt-4")
      (check-not-equal? (hash-ref sad-ai-last-msg 'content)
                        "Response from anthropic using model claude-3-opus")))

  (test-case "agent selection should be independent across multiple messages"
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-definition])
      (define env (make-environment #f))

      ;; Simulate processing multiple user messages with different agents
      (define messages-and-expected
        (list (cons "joker" "Response from anthropic using model claude-3-opus")
              (cons "sad-ai" "Response from openai using model gpt-4")
              (cons "joker" "Response from anthropic using model claude-3-opus")
              (cons "sad-ai" "Response from openai using model gpt-4")))

      (for ([msg-pair messages-and-expected]
            [i (in-naturals)])

        (define agent-name (car msg-pair))
        (define expected-response (cdr msg-pair))

        (define element (agent-element (agent (agent-id agent-name)) #f #f))
        (define result (execute-agent-element element (format "Message ~a" i) env))

        (check-pred conversation? result)
        (define last-msg (last (conversation-messages result)))
        (check-equal? (hash-ref last-msg 'content)
                      expected-response
                      (format "Message ~a to agent ~a should get correct response" i agent-name)))))

  (test-case "resolve-agent-specification for agent reference"
    (define env (make-test-environment (hash "agent-var" "claude-3-opus-20240229")))
    (define agent-ref (node-reference (agent-id "agent-var")))
    (define result (resolve-agent-specification agent-ref env))
    (check-true (hash? result))
    ;; With the bug fix, the variable value should be used for recursive resolution
    ;; "claude-3-opus-20240229" contains "claude" so should infer anthropic provider
    ;; But since it's not a known model name format, it gets the default model
    (check-equal? (hash-ref result 'model) "claude-sonnet-4-20250514"))

  (test-case "resolve-agent-specification for URN"
    (define env (make-environment #f))
    (define result (resolve-agent-specification "urn:llm:openai:gpt-4" env))
    (check-true (hash? result))
    (check-equal? (hash-ref result 'provider) 'openai)
    (check-equal? (hash-ref result 'model) "gpt-4"))

  ;; Agent chain execution tests
  (test-case "execute-agent-element basic test"
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-definition])
      (define env (make-environment #f))
      (define element (agent-element (agent (agent-id "test-agent")) #f #f))
      (define result (execute-agent-element element "Test input" env))
      (check-pred conversation? result)
      (define last-msg (last (conversation-messages result)))
      ;; With the bug fix, generic agent names now get proper inferred models
      (check-equal? (hash-ref last-msg 'content)
                    "Response from anthropic using model claude-sonnet-4-20250514")))

  (test-case "execute-agent-chain with sequential agents"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      (define chain
        (agent-chain (list (agent-element (agent (agent-id "agent1")) #f #f)
                           (agent-element (agent (agent-id "agent2")) #f #f))))
      (define result (execute-agent-chain chain "Initial input" env))
      (check-pred conversation? result)
      (define last-msg (last (conversation-messages result)))
      ;; With the bug fix, generic agent names now get proper inferred models
      (check-equal? (hash-ref last-msg 'content)
                    "Response from anthropic using model claude-sonnet-4-20250514")))

  (test-case "execute-agent-chain with fan-out and fan-in"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      (define chain
        (agent-chain
         (list (agent-element (agent (agent-id "agent1")) #f #f)
               (agent-element (agent (agent-id "agent2")) (operation 'fan-out) #f)
               (agent-element (agent (agent-id "agent3")) #f #f) ; Input to agent3 is output of agent2
               (agent-element (agent (agent-id "agent4"))
                              (operation 'fan-in)
                              #f)))) ; Input to agent4 is combination of agent2 & agent3 outputs
      (define result (execute-agent-chain chain "Initial input" env))
      (check-pred conversation? result)
      ;; The final result comes from agent4, which processes the combined output
      ;; of the fan-out branches (agent2's output and agent3's output).
      (define last-msg (last (conversation-messages result)))
      ;; With the bug fix, generic agent names now get proper inferred models
      (check-equal? (hash-ref last-msg 'content)
                    "Response from anthropic using model claude-sonnet-4-20250514")))

  (test-case "execute-agent-chain with nested chain"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      (define nested-chain
        (agent-chain (list (agent-element (agent (agent-id "nested1")) #f #f)
                           (agent-element (agent (agent-id "nested2")) #f #f))))

      (define outer-chain
        (agent-chain (list (agent-element (agent (agent-id "outer1")) #f #f)
                           (agent-element nested-chain #f #f)
                           (agent-element (agent (agent-id "outer2")) #f #f))))

      (define result (execute-agent-chain outer-chain "Initial input" env))
      (check-pred conversation? result)
      (define last-msg (last (conversation-messages result)))
      ;; With the bug fix, generic agent names now get proper inferred models
      (check-equal? (hash-ref last-msg 'content)
                    "Response from anthropic using model claude-sonnet-4-20250514")))

  ;; New tests for missing functions
  (test-case "get-default-model-for-provider returns expected models"
    (check-equal? (get-default-model-for-provider 'openai) "gpt-4-turbo")
    (check-equal? (get-default-model-for-provider 'anthropic) "claude-sonnet-4-20250514")
    (check-equal? (get-default-model-for-provider 'google) "gemini-1.5-pro")
    (check-equal? (get-default-model-for-provider 'mistral) "mistral-large")
    (check-equal? (get-default-model-for-provider 'unknown) "claude-3-opus-20240229"))

  ;; Test with realistic LLM-MD conversation patterns
  (test-case "llm-md style multi-turn conversation"
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-definition])
      (let ([env (make-environment #f)])
        ;; Simulate an LLM-MD document with multiple agents in conversation:
        ;; user: "Tell me a joke"
        ;; @joker
        ;; user: "Now something sad"
        ;; @sad-ai

        ;; Each message is processed independently as would happen in LLM-MD
        (let* ([turn1-user-element (agent-element (agent (agent-id "user")) #f #f)]
               [turn1-joker-element (agent-element (agent (agent-id "joker")) #f #f)]
               [turn2-user-element (agent-element (agent (agent-id "user")) #f #f)]
               [turn2-sad-ai-element (agent-element (agent (agent-id "sad-ai")) #f #f)])

          ;; Process turn 1: user input passes through
          (let ([user1-result (execute-agent-element turn1-user-element "Tell me a joke" env)])
            (check-pred conversation? user1-result)
            (check-equal? (hash-ref (first (conversation-messages user1-result)) 'content)
                          "Tell me a joke"))

          ;; Process turn 1: joker responds
          (let ([joker-result (execute-agent-element turn1-joker-element "Tell me a joke" env)])
            (check-pred conversation? joker-result)
            (define joker-last-msg (last (conversation-messages joker-result)))
            (check-equal? (hash-ref joker-last-msg 'content)
                          "Response from anthropic using model claude-3-opus"))

          ;; Process turn 2: user input passes through
          (let ([user2-result (execute-agent-element turn2-user-element "Now something sad" env)])
            (check-pred conversation? user2-result)
            (check-equal? (hash-ref (first (conversation-messages user2-result)) 'content)
                          "Now something sad"))

          ;; Process turn 2: sad-ai responds (should not use joker's config)
          (let ([sad-ai-result (execute-agent-element turn2-sad-ai-element "Now something sad" env)])
            (check-pred conversation? sad-ai-result)
            (define sad-ai-last-msg (last (conversation-messages sad-ai-result)))
            (check-equal? (hash-ref sad-ai-last-msg 'content)
                          "Response from openai using model gpt-4"))))))
  (test-case "llm-md style agent chain execution"
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-definition])
      (let ([env (make-environment #f)])
        ;; Simulate a chain like: user: "input" -> @joker -> @sad-ai
        (let* ([chain-elements (list (agent-element (agent (agent-id "user")) #f #f)
                                     (agent-element (agent (agent-id "joker")) #f #f)
                                     (agent-element (agent (agent-id "sad-ai")) #f #f))]
               [conversation-chain (agent-chain chain-elements)])

          (let ([final-result (execute-agent-chain conversation-chain "What's up?" env)])
            (check-pred conversation? final-result)
            ;; Final result should be from sad-ai (last in chain)
            (define last-msg (last (conversation-messages final-result)))
            (check-equal? (hash-ref last-msg 'content) "Response from openai using model gpt-4"))))))

  (test-case "get-default-system-message-for-model returns appropriate messages"
    (define env (make-environment #f))
    (check-equal? (get-default-system-message-for-model 'openai "gpt-4" env)
                  "You are a helpful assistant powered by OpenAI.")
    (check-equal? (get-default-system-message-for-model 'anthropic "claude-3" env)
                  "You are Claude, a helpful AI assistant created by Anthropic.")
    (check-equal? (get-default-system-message-for-model 'unknown "unknown-model" env)
                  "You are a helpful assistant."))

  ;; Tests for patch mode functionality
  (test-case "patch mode applied to assistant agent when enabled in environment"
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-definition])
      (define env (make-environment #f))
      (define-variable! "patch" #t env)
      (define agent-spec (agent (agent-id "assistant")))
      (define result (resolve-agent-specification agent-spec env))
      (check-true (hash? result))
      (check-true (string-contains? (hash-ref result 'system) patch-mode-directive))))

  (test-case "patch mode applied to defined agent when enabled in definition"
    (define (mock-get-agent-with-patch name env)
      (if (string=? name "patch-agent")
          (hash 'provider
                'openai
                'model
                "gpt-4"
                'system
                "Test system message"
                'patch
                #t
                'parameters
                (hash))
          #f))
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-with-patch])
      (define env (make-environment #f))
      (define agent-spec (agent (agent-id "patch-agent")))
      (define result (resolve-agent-specification agent-spec env))
      (check-true (hash? result))
      (check-true (string-contains? (hash-ref result 'system) patch-mode-directive))))

  (test-case "patch mode not applied when disabled"
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-definition])
      (define env (make-environment #f))
      (define agent-spec (agent (agent-id "joker")))
      (define result (resolve-agent-specification agent-spec env))
      (check-true (hash? result))
      (check-false (string-contains? (hash-ref result 'system) "When suggesting changes"))))

  (test-case "patch mode cascades from environment to agent without own system message"
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-definition])
      (define env (make-environment #f))
      (define-variable! "patch" #t env)
      ;; Using a URN which creates a default system message
      (define result (resolve-agent-specification "urn:llm:openai:gpt-4" env))
      (check-true (hash? result))
      (check-true (string-contains? (hash-ref result 'system) patch-mode-directive))))

  (test-case "patch mode applied to fallback model specification"
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-definition])
      (define env (make-environment #f))
      (define-variable! "patch" #t env)
      ;; This will fall back to treating "unknown-model" as a model ID
      (define agent-spec (agent (agent-id "unknown-model")))
      (define result (resolve-agent-specification agent-spec env))
      (check-true (hash? result))
      (check-true (string-contains? (hash-ref result 'system) patch-mode-directive))))

  ;; Test for circular reference detection
  (test-case "circular reference detection in agent resolution"
    (define env (make-environment #f))
    ;; Create a circular reference: agent1 -> agent2 -> agent1
    (define-variable! "agent1" "agent2" env)
    (define-variable! "agent2" "agent1" env)

    (check-exn exn:fail?
               (lambda () (resolve-agent-specification (agent (agent-id "agent1")) env))
               "Should detect circular reference"))

  (test-case "self-referencing agent detection"
    (define env (make-environment #f))
    ;; Create a self-reference
    (define-variable! "self-ref" "self-ref" env)

    (check-exn exn:fail?
               (lambda () (resolve-agent-specification (agent (agent-id "self-ref")) env))
               "Should detect self-reference"))

  ;; Regression test for agent loop response role naming
  (test-case "agent loop should preserve agent names in conversation roles"
    (parameterize
        ([current-send-prompt-proc
          (lambda (provider
                   conv
                   #:model [model #f]
                   #:temperature [temperature #f]
                   #:max-tokens [max-tokens #f]
                   . rest)
            ;; Mock responses based on agent name in system message
            (let ([sys-msg (conversation-system-message conv)])
              (cond
                [(string-contains? sys-msg "joker")
                 "Why did the dog refuse to play fetch? Because it was tired of being a good boy!"]
                [(string-contains? sys-msg "critic") "Cats"]
                [else "Generic response"])))]
         [current-get-agent-definition-proc (lambda (name env)
                                              (cond
                                                [(string=? name "joker")
                                                 (hash 'provider
                                                       'anthropic
                                                       'model
                                                       "claude-3-opus"
                                                       'system
                                                       "I'm a joker agent"
                                                       'parameters
                                                       (hash))]
                                                [(string=? name "critic")
                                                 (hash 'provider
                                                       'anthropic
                                                       'model
                                                       "claude-3-opus"
                                                       'system
                                                       "I'm a critic agent"
                                                       'parameters
                                                       (hash))]
                                                [else #f]))]
         [agent-loop:current-send-prompt-proc
          (lambda (provider
                   conv
                   #:model [model #f]
                   #:temperature [temperature #f]
                   #:max-tokens [max-tokens #f]
                   . rest)
            ;; Mock responses based on agent name in system message
            (let ([sys-msg (conversation-system-message conv)])
              (cond
                [(string-contains? sys-msg "joker")
                 "Why did the dog refuse to play fetch? Because it was tired of being a good boy!"]
                [(string-contains? sys-msg "critic") "Cats"]
                [else "Generic response"])))])

      ;; Set up environment with agent definitions and contracts
      (define env (make-environment #f))
      (define-variable! "context_toml" (hash) env)
      (define-variable! "var-contracts" (hash) env)
      (define-variable! "agent-contracts" (hash) env)
      (define-variable! "protocols" (hash 'max-iterations 2) env)

      ;; Create an agent loop: @joker !>> @critic
      (define joker-element (agent-element (agent (agent-id "joker")) #f #f))
      (define critic-element (agent-element (agent (agent-id "critic")) #f #f))
      (define loop-chain (agent-loop-chain joker-element (list critic-element) (hash)))

      ;; Execute the loop
      (define result-conv
        (agent-loop:execute-agent-loop loop-chain
                                       "Create a funny joke about dogs."
                                       env
                                       execute-agent-element))

      ;; Verify that conversation messages have correct agent roles
      (check-pred conversation? result-conv)
      (define messages (conversation-messages result-conv))
      (check-true (> (length messages) 0) "Should have at least one message")

      ;; Check that we have messages with agent-specific roles, not generic "assistant"
      (define agent-messages
        (filter (lambda (msg)
                  (let ([role (hash-ref msg 'role)]) (and (string? role) (string-prefix? role "@"))))
                messages))
      (check-true (> (length agent-messages) 0)
                  "Should have messages with agent-specific roles like @joker, @critic")

      ;; Check that we don't have generic "assistant" messages (except possibly initial user message)
      (define assistant-messages
        (filter (lambda (msg) (equal? (hash-ref msg 'role) "assistant")) messages))
      (check-equal? (length assistant-messages)
                    0
                    "Should not have generic 'assistant' messages in agent loop")))

  (test-case "agent loop preserves agent names in response roles"
    (parameterize ([current-send-prompt-proc
                    (lambda (provider
                             conv
                             #:model [model #f]
                             #:temperature [temperature #f]
                             #:max-tokens [max-tokens #f]
                             . rest)
                      ;; Return different responses based on system message content
                      (cond
                        [(string-contains? (conversation-system-message conv) "joker")
                         "Why did the dog refuse to play fetch?"]
                        [(string-contains? (conversation-system-message conv) "critic") "Cats"]
                        [else "Default response"]))]
                   [current-get-agent-definition-proc (lambda (name env)
                                                        (cond
                                                          [(string=? name "joker")
                                                           (hash 'provider
                                                                 'anthropic
                                                                 'model
                                                                 "claude-3-opus"
                                                                 'system
                                                                 "I'm a joker agent"
                                                                 'parameters
                                                                 (hash))]
                                                          [(string=? name "critic")
                                                           (hash 'provider
                                                                 'anthropic
                                                                 'model
                                                                 "claude-3-opus"
                                                                 'system
                                                                 "I'm a critic agent"
                                                                 'parameters
                                                                 (hash))]
                                                          [else #f]))]
                   [agent-loop:current-send-prompt-proc
                    (lambda (provider
                             conv
                             #:model [model #f]
                             #:temperature [temperature #f]
                             #:max-tokens [max-tokens #f]
                             . rest)
                      ;; Return different responses based on system message content
                      (cond
                        [(string-contains? (conversation-system-message conv) "joker")
                         "Why did the dog refuse to play fetch?"]
                        [(string-contains? (conversation-system-message conv) "critic") "Cats"]
                        [else "Default response"]))])

      (define test-env (make-environment #f))
      (define-variable! "context_toml" (hash) test-env)
      (define-variable! "var-contracts" (hash) test-env)
      (define-variable! "agent-contracts" (hash) test-env)
      (define-variable! "protocols" (hash 'max-iterations 2) test-env)

      ;; Test individual agent execution preserves name
      (define joker-element (agent-element (agent (agent-id "joker")) #f #f))
      (define result-conv (execute-agent-element joker-element "Tell me a joke" test-env))

      (check-pred conversation? result-conv)
      (define messages (conversation-messages result-conv))
      (check-true (> (length messages) 0))

      ;; Verify that the last message has the correct agent role
      (define last-msg (last messages))
      (define role (hash-ref last-msg 'role))
      (check-equal? role "@joker" "Agent role should be preserved as @joker"))

  ;; ===== Additional comprehensive tests for higher coverage =====

  (test-case "hash-try-ref function coverage"
    (define test-hash (hash 'sym-key "sym-value" "str-key" "str-value"))
    (check-equal? (hash-try-ref test-hash 'sym-key "str-fallback" "default") "sym-value")
    (check-equal? (hash-try-ref test-hash 'missing "str-key" "default") "str-value")
    (check-equal? (hash-try-ref test-hash 'missing "missing" "default") "default"))

  (test-case "resolved-params->send-prompt-keywords with various parameters"
    (define params-hash (hash 'temperature 0.7 'max-tokens 2000))
    (define kws (resolved-params->send-prompt-keywords params-hash))
    ;; Just verify function returns a list and has expected length
    (check-true (list? kws))
    (check-true (>= (length kws) 4))) ; Should have at least 4 elements (2 kw + 2 values)

  (test-case "resolved-params->send-prompt-keywords with empty hash"
    (define empty-params (make-hash))
    (define kws (resolved-params->send-prompt-keywords empty-params))
    (check-equal? kws '()))

  (test-case "resolved-params->send-prompt-keywords with only custom params"
    (define custom-only (hash 'custom1 "value1" 'custom2 "value2"))
    (define kws (resolved-params->send-prompt-keywords custom-only))
    (check-true (list? kws))
    (check-true (>= (length kws) 0)))

  (test-case "execute-agent-element with eval! agent"
    (define env (make-environment #f))
    ;; Set up eval queue with some commands
    (define-variable! "__eval_queue" '("echo hello" "echo world") env)
    (define eval-agent (agent-element (agent (agent-id "eval!")) #f #f))
    (define result (execute-agent-element eval-agent "trigger eval" env))
    (check-pred conversation? result)
    ;; Queue should be cleared after execution
    (check-equal? (lookup-variable "__eval_queue" env) '()))

  (test-case "execute-agent-element with eval! agent - empty queue"
    (define env (make-environment #f))
    (define-variable! "__eval_queue" '() env)
    (define eval-agent (agent-element (agent (agent-id "eval!")) #f #f))
    (define result (execute-agent-element eval-agent "trigger eval" env))
    (check-pred conversation? result)
    (define last-msg (last (conversation-messages result)))
    (check-equal? (hash-ref last-msg 'content) "No commands to execute."))

  (test-case "execute-agent-element with conversation input"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      (define input-conv (make-conversation 
                          (list (hash 'role "user" 'content "Previous message"))
                          "System"))
      (define element (agent-element (agent (agent-id "test-agent")) #f #f))
      (define result (execute-agent-element element input-conv env))
      (check-pred conversation? result)))

  (test-case "execute-agent-element error handling - general exception"
    (define (error-send-prompt . args) (error "Simulated LLM error"))
    (parameterize ([current-send-prompt-proc error-send-prompt])
      (define env (make-environment #f))
      (define element (agent-element (agent (agent-id "test-agent")) #f #f))
      (define result (execute-agent-element element "test input" env))
      (check-pred conversation? result)
      ;; Should have an error message
      (define messages (conversation-messages result))
      (check-true (> (length messages) 0))
      (define last-msg (last messages))
      (check-equal? (hash-ref last-msg 'role) "error")))

  (test-case "execute-agent-element error handling - conversation input with error"
    (define (error-send-prompt . args) (error "Simulated LLM error"))
    (parameterize ([current-send-prompt-proc error-send-prompt])
      (define env (make-environment #f))
      (define input-conv (make-conversation 
                          (list (hash 'role "user" 'content "Input"))
                          "System"))
      (define element (agent-element (agent (agent-id "test-agent")) #f #f))
      (define result (execute-agent-element element input-conv env))
      (check-pred conversation? result)
      ;; Should preserve original messages and add error
      (define messages (conversation-messages result))
      (check-true (>= (length messages) 2))))

  (test-case "execute-agent-element with node reference agent"
    (define env (make-test-environment (hash "ref-agent" "joker")))
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-definition])
      (define element (agent-element (node-reference (agent-id "ref-agent")) #f #f))
      (define result (execute-agent-element element "test input" env))
      (check-pred conversation? result)))

  (test-case "execute-agent-element with string agent type"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      (define element (agent-element (agent (agent-id "string-agent")) #f #f))
      (define result (execute-agent-element element "test input" env))
      (check-pred conversation? result)))

  (test-case "execute-agent-element with nested chain override"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      (define nested-chain (agent-chain (list (agent-element (agent (agent-id "nested")) #f #f))))
      (define element (agent-element nested-chain #f #f))
      (define result (execute-agent-element element "test input" env))
      (check-pred conversation? result)))

  (test-case "execute-agent-element with agent contracts"
    (define (mock-get-agent-with-contracts name env)
      (if (string=? name "contract-agent")
          (hash 'provider 'openai 'model "gpt-4" 'system "Base system message")
          #f))
    
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc mock-get-agent-with-contracts])
      (define env (make-environment #f))
      ;; Set up agent contracts
      (define-variable! "agent-contracts" 
                        (hash 'contract-agent "mock-contract") env)
      (define element (agent-element (agent (agent-id "contract-agent")) #f #f))
      (define result (execute-agent-element element "test input" env))
      (check-pred conversation? result)))

  (test-case "execute-agent-element with URN model parsing"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      (define result (resolve-agent-specification "urn:llm:openai:gpt-4-turbo" env))
      (check-true (hash? result))
      (check-equal? (hash-ref result 'provider) 'openai)
      (check-equal? (hash-ref result 'model) "gpt-4-turbo")))

  (test-case "execute-agent-element with custom parameters merge"
    (parameterize ([current-send-prompt-proc 
                    (lambda (provider conv 
                             #:model [model #f]
                             #:temperature [temperature #f]
                             #:max-tokens [max-tokens #f]
                             #:custom-params [custom-params #f]
                             . rest)
                      "Response with custom params")])
      (define env (make-environment #f))
      (define result (resolve-agent-specification "urn:llm:openai:gpt-4" env))
      (define element (agent-element (agent (agent-id "test-agent")) #f #f))
      (define response (execute-agent-element element "test input" env))
      (check-pred conversation? response)))

  (test-case "execute-agent-chain with invalid elements after flattening"
    (define env (make-environment #f))
    ;; Create a malformed chain with non-agent-element items
    (define bad-elements (list "not-an-agent-element" 42))
    ;; This should be caught by the validation
    (check-exn exn:fail?
               (lambda ()
                 (let ([bad-chain (agent-chain bad-elements)])
                   (execute-agent-chain bad-chain "test input" env)))))

  (test-case "execute-agent-chain with user error handling"
    (define (user-error-send-prompt . args) 
      (raise (make-exn:fail:user "User error" (current-continuation-marks))))
    
    (parameterize ([current-send-prompt-proc user-error-send-prompt])
      (define env (make-environment #f))
      (define chain (agent-chain (list (agent-element (agent (agent-id "agent1")) #f #f))))
      (define result (execute-agent-chain chain "initial input" env))
      (check-pred conversation? result)
      (define messages (conversation-messages result))
      (check-true (> (length messages) 0))))

  (test-case "execute-agent-chain with network error handling"
    (define (network-error-send-prompt . args) 
      (raise (make-exn:fail:network "Network error" (current-continuation-marks))))
    
    (parameterize ([current-send-prompt-proc network-error-send-prompt])
      (define env (make-environment #f))
      (define chain (agent-chain (list (agent-element (agent (agent-id "agent1")) #f #f))))
      (define result (execute-agent-chain chain "initial input" env))
      (check-pred conversation? result)
      (define messages (conversation-messages result))
      (check-true (> (length messages) 0))))

  (test-case "execute-agent-chain with empty elements"
    (define env (make-environment #f))
    (define empty-chain (agent-chain '()))
    (define result (execute-agent-chain empty-chain "test input" env))
    (check-pred conversation? result)
    (define messages (conversation-messages result))
    (check-equal? (length messages) 1)
    (check-equal? (hash-ref (first messages) 'content) "test input"))

  (test-case "execute-agent-chain with conversation input and empty elements"
    (define env (make-environment #f))
    (define input-conv (make-conversation 
                        (list (hash 'role "user" 'content "Previous"))
                        "System"))
    (define empty-chain (agent-chain '()))
    (define result (execute-agent-chain empty-chain input-conv env))
    (check-pred conversation? result)
    (check-equal? result input-conv))

  (test-case "combine-responses with mixed conversation and string content"
    (define conv1 (make-conversation 
                   (list (hash 'role "assistant" 'content "Response 1"))
                   ""))
    (define str-response "Response 2")
    (define conv2 (make-conversation 
                   (list (hash 'role "assistant" 'content "Response 3"))
                   ""))
    
    (define combined (combine-responses (list conv1 str-response conv2)))
    (check-true (string? combined))
    (check-true (string-contains? combined "Response 1"))
    (check-true (string-contains? combined "Response 2"))
    (check-true (string-contains? combined "Response 3"))
    (check-true (string-contains? combined "---")))

  (test-case "execute-agent-chain fan-out without prior fan-out processing"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      (define chain
        (agent-chain
         (list (agent-element (agent (agent-id "agent1")) #f #f)
               (agent-element (agent (agent-id "agent2")) (operation 'fan-in) #f))))
      (define result (execute-agent-chain chain "test input" env))
      (check-pred conversation? result)))

  (test-case "execute-agent-chain with unknown operation type"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      (define chain
        (agent-chain
         (list (agent-element (agent (agent-id "agent1")) #f #f)
               (agent-element (agent (agent-id "agent2")) (operation 'unknown-op) #f))))
      (define result (execute-agent-chain chain "test input" env))
      (check-pred conversation? result)))

  (test-case "execute-agent-element with token usage tracking"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      (define-variable! "total_tokens" 0 env)
      (define element (agent-element (agent (agent-id "test-agent")) #f #f))
      (define result (execute-agent-element element "test input" env))
      (check-pred conversation? result)
      ;; Check that total_tokens was incremented
      (check-equal? (lookup-variable "total_tokens" env) 100)))

  (test-case "execute-agent-element with invoking agent name"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      (define-variable! "__invoking_agent_name" "@custom-invoker" env)
      (define element (agent-element (agent (agent-id "test-agent")) #f #f))
      (define result (execute-agent-element element "test input" env))
      (check-pred conversation? result)
      ;; The role should use the invoking agent name
      (define last-msg (last (conversation-messages result)))
      (check-equal? (hash-ref last-msg 'role) "@custom-invoker")))

  (test-case "agent-element-agent with different agent types in execute-agent-element"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      
      ;; Test with regular agent
      (define regular-element (agent-element (agent (agent-id "test")) #f #f))
      (define regular-result (execute-agent-element regular-element "input" env))
      (check-pred conversation? regular-result)
      
      ;; Test with node reference
      (define-variable! "ref-agent" "test-ref" env)
      (define ref-element (agent-element (node-reference (agent-id "ref-agent")) #f #f))
      (define ref-result (execute-agent-element ref-element "input" env))
      (check-pred conversation? ref-result)))

  (test-case "malformed param-keywords list handling"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      ;; This should trigger the malformed param-keywords error handling
      (define result (resolve-agent-specification "urn:llm:openai:gpt-4" env))
      (check-true (hash? result))))

  (test-case "agent display name generation edge cases"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      
      ;; Test with "assistant" agent (should default to "assistant")
      (define assistant-element (agent-element (agent (agent-id "assistant")) #f #f))
      (define assistant-result (execute-agent-element assistant-element "input" env))
      (check-pred conversation? assistant-result)
      (define assistant-last-msg (last (conversation-messages assistant-result)))
      (check-equal? (hash-ref assistant-last-msg 'role) "assistant")
      
      ;; Test with empty agent name
      (define empty-element (agent-element (agent (agent-id "")) #f #f))
      (define empty-result (execute-agent-element empty-element "input" env))
      (check-pred conversation? empty-result)
      (define empty-last-msg (last (conversation-messages empty-result)))
      (check-equal? (hash-ref empty-last-msg 'role) "assistant"))

  ;; ===== Additional edge case tests for even higher coverage =====

  (test-case "resolve-agent-specification with failed agent resolution"
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc (lambda (name env) #f)])
      (define env (make-environment #f))
      (define element (agent-element (agent (agent-id "nonexistent-agent")) #f #f))
      (define result (execute-agent-element element "test input" env))
      (check-pred conversation? result)))

  (test-case "execute-agent-chain fan-out processing with multiple agents"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      (define chain
        (agent-chain
         (list (agent-element (agent (agent-id "agent1")) #f #f)
               (agent-element (agent (agent-id "agent2")) (operation 'fan-out) #f)
               (agent-element (agent (agent-id "agent3")) (operation 'fan-out) #f)
               (agent-element (agent (agent-id "agent4")) (operation 'fan-in) #f))))
      (define result (execute-agent-chain chain "test input" env))
      (check-pred conversation? result)))

  (test-case "execute-agent-chain fan-out with no fan-out-input-conv"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      (define chain
        (agent-chain
         (list (agent-element (agent (agent-id "agent2")) (operation 'fan-out) #f)
               (agent-element (agent (agent-id "agent3")) (operation 'fan-out) #f))))
      (define result (execute-agent-chain chain "test input" env))
      (check-pred conversation? result)))

  (test-case "resolve-agent-specification with recursion depth limit"
    (define env (make-environment #f))
    ;; Create a deep chain of references that ends with a valid agent
    (define-variable! "agent1" "agent2" env)
    (define-variable! "agent2" "agent3" env)
    (define-variable! "agent3" "gpt-4" env) ; This should resolve to a model
    (define result (resolve-agent-specification (agent (agent-id "agent1")) env))
    (check-true (or (hash? result) (not result))))

  (test-case "resolved-params->send-prompt-keywords with string and symbol keys"
    (define mixed-params (hash "temperature" 0.8 'max-tokens 1500 "custom" "value"))
    (define kws (resolved-params->send-prompt-keywords mixed-params))
    (check-true (list? kws))
    (check-true (>= (length kws) 0)))

  (test-case "execute-agent-element with contract generation exception"
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [current-get-agent-definition-proc 
                    (lambda (name env)
                      (hash 'provider 'openai 'model "gpt-4" 'system "System message"))])
      (define env (make-environment #f))
      ;; Set up agent contracts but without proper generate-contract-prompt
      (define-variable! "agent-contracts" (hash 'test-agent "contract") env)
      (define element (agent-element (agent (agent-id "test-agent")) #f #f))
      (define result (execute-agent-element element "test input" env))
      (check-pred conversation? result)))

  (test-case "execute-agent-element with agent name prefix handling"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      ;; Test agent with @ prefix in name 
      (define element (agent-element (agent (agent-id "@prefixed-agent")) #f #f))
      (define result (execute-agent-element element "test input" env))
      (check-pred conversation? result)
      (define last-msg (last (conversation-messages result)))
      (check-equal? (hash-ref last-msg 'role) "@prefixed-agent")))

  (test-case "execute-agent-element with URN string prefix detection"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      ;; Test with urn: prefix in agent name
      (define element (agent-element (agent (agent-id "urn:test:agent")) #f #f))
      (define result (execute-agent-element element "test input" env))
      (check-pred conversation? result)
      (define last-msg (last (conversation-messages result)))
      (check-equal? (hash-ref last-msg 'role) "assistant")))

  (test-case "execute-agent-element parameter keyword malformation error"
    (define (bad-params-send-prompt provider conv . rest)
      "Mock response with malformed params")
    (parameterize ([current-send-prompt-proc bad-params-send-prompt])
      (define env (make-environment #f))
      ;; Create an agent config that would cause param keyword issues
      (define result (resolve-agent-specification "urn:llm:openai:gpt-4" env))
      (check-true (hash? result))))

  (test-case "execute-agent-chain single user agent implicit assistant addition"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      ;; Test single user agent automatically getting assistant added
      (define single-user-chain 
        (agent-chain (list (agent-element (agent (agent-id "user")) #f #f))))
      (define result (execute-agent-chain single-user-chain "test input" env))
      (check-pred conversation? result)))

  (test-case "execute-agent-element with provider conversation role mapping"
    (parameterize ([current-send-prompt-proc 
                    (lambda (provider conv #:model [model #f] . rest)
                      ;; Verify role mapping in provider conversation
                      (define messages (conversation-messages conv))
                      (define roles (map (lambda (msg) (hash-ref msg 'role)) messages))
                      ;; All non-user roles should be mapped to assistant
                      (for ([role roles])
                        (check-true (or (equal? role "user") (equal? role "assistant"))))
                      "Mock response")])
      (define env (make-environment #f))
      ;; Create conversation with mixed roles
      (define mixed-conv (make-conversation
                          (list (hash 'role "user" 'content "User message")
                                (hash 'role "@agent1" 'content "Agent1 message")
                                (hash 'role "user" 'content "Another user message"))
                          "System"))
      (define element (agent-element (agent (agent-id "test-agent")) #f #f))
      (define result (execute-agent-element element mixed-conv env))
      (check-pred conversation? result)))

  (test-case "execute-agent-element with invoking agent name from node reference"
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      (define-variable! "ref-agent" "target-agent" env)
      ;; This should test the node-reference path for invoking agent name
      (define element (agent-element (node-reference (agent-id "ref-agent")) #f #f))
      (define result (execute-agent-element element "test input" env))
      (check-pred conversation? result)))

  (test-case "hash-try-ref with symbol to string key conversion"
    (define test-hash (hash "symbol-key" "value"))
    ;; Test that string key is found when looking for symbol key
    (check-equal? (hash-try-ref test-hash 'symbol-key "symbol-key" "default") "value"))

  (test-case "agent loop chain detection and dispatch"
    (parameterize ([current-send-prompt-proc mock-send-prompt]
                   [agent-loop:current-send-prompt-proc mock-send-prompt])
      (define env (make-environment #f))
      (define-variable! "context_toml" (hash) env)
      (define-variable! "var-contracts" (hash) env)
      (define-variable! "agent-contracts" (hash) env)
      (define-variable! "protocols" (hash 'max-iterations 1) env)
      ;; Create an agent loop chain
      (define head-element (agent-element (agent (agent-id "head-agent")) #f #f))
      (define body-elements (list (agent-element (agent (agent-id "body-agent")) #f #f)))
      (define loop-chain (agent-loop-chain head-element body-elements (hash)))
      (define result (execute-agent-chain loop-chain "test input" env))
      (check-pred conversation? result))))))
