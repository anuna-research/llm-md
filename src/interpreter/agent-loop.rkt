#lang racket

#|
 @title{Agent Loop Interpreter}
 @author{Anuna Research}
 @date{2025-07-18}

 This module provides functionality for executing agent loops (!>>),
 which represent iterative execution of agent chains with state management.
|#

(require racket/contract
         racket/control
         "environment.rkt"
         "contracts.rkt"
         "../llms/api.rkt"
         "../llms/utils.rkt"
         "../llms/types.rkt"
         "../parser/ast.rkt"
         "../logging.rkt"
         "evaluation.rkt"
         "utils.rkt"
         "interpreter.rkt"
         "types.rkt"
         "commands.rkt"
         "../parser/parser.rkt"
         "agent-definitions.rkt"
         "constants.rkt"
         racket/exn
         racket/hash
         racket/string
         net/url)

(provide (contract-out [execute-agent-loop
                         (-> agent-loop-chain? any/c environment? procedure? (or/c symbol? any/c))]
                        [extract-variables-for-agent (-> string? hash? hash? environment? hash?)]
                        [generate-variable-prompt (-> string? hash? hash? string? string?)]
                        [parse-variable-assignments (-> string? hash?)]
                        [update-environment-with-variables (-> hash? environment? void?)]
                        [extract-assignments-from-ast (-> any/c hash?)]
                        [current-send-prompt-proc
                         (parameter/c (-> symbol? conversation? #:model any/c string?))]))

;; ===== Parameters for Testing =====

;; Parameters allow tests to mock external dependencies
(define current-send-prompt-proc (make-parameter send-prompt))

;; ===== Helper functions copied from agent-chain.rkt to avoid circular dependency =====

;; @function{hash-try-ref}
;; @description{Tries to retrieve a value from a hash table using either a symbol or string key}
(define (hash-try-ref h key-sym key-str default)
  (hash-ref h key-sym (hash-ref h key-str default)))

;; @function{resolved-params->send-prompt-keywords}
;; @description{Converts a parameters hash to keyword arguments for send-prompt}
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

;; This function contains the core logic for executing an agent call
;; using a pre-resolved configuration hash.

;; @function{execute-agent-with-config}
;; @description{Executes a single agent using its resolved configuration hash.}
(define (execute-agent-with-config agent-config input-str agent-name)
  (let* ([agent-provider (hash-ref agent-config 'provider)]
         [agent-model (hash-ref agent-config 'model)]
         [parsed-model (if (and (string? agent-model) (string-prefix? agent-model "urn:llm:"))
                           (llm-urn-model (parse-llm-urn agent-model))
                           agent-model)]
         [agent-system-prompt (hash-ref agent-config 'system)]
         [agent-parameters (hash-ref agent-config 'parameters (make-hash))]
         ;; Create a simple conversation from the input string for this single call
         [base-conversation
          (make-conversation (list (hash 'role "user" 'content (content->string input-str))) "")]
         [display-conversation (make-conversation (conversation-messages base-conversation)
                                                  agent-system-prompt)]
         [agent-display-name (format "@~a" agent-name)]
         ;; Map roles for the provider API
         [provider-conversation
          (let* ([llm-messages (map (lambda (msg)
                                      (define role (hash-ref msg 'role))
                                      (define new-role (if (equal? role "user") "user" "assistant"))
                                      (if (equal? role new-role)
                                          msg
                                          (hash 'role new-role 'content (hash-ref msg 'content))))
                                    (conversation-messages display-conversation))])
            (make-conversation llm-messages agent-system-prompt))]
         [param-keywords (resolved-params->send-prompt-keywords agent-parameters)])

    (log-info "Sending prompt to agent: ~a (~a/~a) with effective params: ~s"
              agent-name
              agent-provider
              parsed-model
              agent-parameters)

    ;; Convert agent parameters to a hash for manipulation
    (define agent-params-hash (apply hash param-keywords))
    (define default-params-hash (hash '#:model parsed-model))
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
            (lambda (i j) (keyword<? (list-ref final-kw-list i) (list-ref final-kw-list j)))))
    (define sorted-kw-list (map (lambda (i) (list-ref final-kw-list i)) sorted-kw-indices))
    (define sorted-val-list (map (lambda (i) (list-ref final-val-list i)) sorted-kw-indices))

    ;; Call the provider via the send-prompt parameter
    (let ([result (keyword-apply (current-send-prompt-proc)
                                 sorted-kw-list
                                 sorted-val-list
                                 (list agent-provider provider-conversation))])
      ;; Return an updated conversation with the agent's response
      (make-conversation (append (conversation-messages display-conversation)
                                 (list (hash 'role agent-display-name 'content result)))
                         agent-system-prompt))))

;; ===== Agent Variable Handling =====

;; @function{extract-variables-for-agent}
;; @description{Extracts required variables from environment for a specific agent}
;; @param[agent-name]{string?} The name of the agent
;; @param[agent-contracts]{hash?} Hash of agent contracts
;; @param[var-contracts]{hash?} Hash of variable contracts
;; @param[env]{environment?} The environment to extract variables from
;; @returns{hash?} A hash of variable name to value mappings
(define (extract-variables-for-agent agent-name agent-contracts var-contracts env)
  (define agent-contract (hash-ref agent-contracts (string->symbol agent-name) #f))
  (log-debug "Extracting variables for agent '~a': contract found: ~a"
             agent-name
             (if agent-contract "yes" "no"))
  (if agent-contract
      (let ([required-vars (agent-contract-requires agent-contract)])
        (log-debug "Agent '~a' requires variables: ~a" agent-name required-vars)
        (for/hash ([var-name required-vars])
          (define var-value (lookup-variable/default (symbol->string var-name) env #f))
          (log-debug "Variable '~a' value: ~a" var-name var-value)
          (values var-name var-value)))
      (hash)))

;; @function{generate-variable-prompt}
;; @description{Generates a prompt with variable values and instructions}
;; @param[agent-name]{string?} The name of the agent
;; @param[variables]{hash?} Hash of variable name to value mappings
;; @param[agent-contracts]{hash?} Hash of agent contracts
;; @param[initial-input]{string?} The initial input message
;; @returns{string?} The formatted prompt
(define (generate-variable-prompt agent-name variables agent-contracts initial-input)
  (define agent-contract (hash-ref agent-contracts (string->symbol agent-name) #f))
  (define variable-section
    (if (hash-empty? variables)
        ""
        (string-append "Variables available to you:\n"
                       (string-join (for/list ([(var-name var-value) (in-hash variables)])
                                      (format "- @~a = ~s" var-name var-value))
                                    "\n")
                       "\n\n")))

  (define provides-section
    (if (and agent-contract (not (null? (agent-contract-provides agent-contract))))
        (string-append "You should set these variables using the assignment operator:\n"
                       (string-join (for/list ([var-name (agent-contract-provides agent-contract)])
                                      (format "- Use {{@~a = value}} to set ~a" var-name var-name))
                                    "\n")
                       "\n\n")
        ""))

  (string-append variable-section provides-section initial-input))

;; @function{parse-variable-assignments}
;; @description{Extracts variable assignments from parsed LLM-MD AST}
;; @param[response]{string?} The LLM response
;; @returns{hash?} A hash of variable name to value mappings
(define (parse-variable-assignments response)
  ;; Parse the response as LLM-MD content
  (define parsed-content
    (with-handlers ([exn:fail? (lambda (e)
                                 (log-info "Failed to parse response as LLM-MD: ~a" (exn-message e))
                                 '())])
      (define-values (result start-pos end-pos) (parse-llm-md (open-input-string response)))
      (log-info "Successfully parsed response, got result: ~a" result)
      result))
  
  ;; Extract assignments from the AST
  (define assignments (extract-assignments-from-ast parsed-content))
  (log-info "Variable assignment parsing: found ~a assignments in response" (hash-count assignments))
  
  ;; Log each assignment
  (for ([(var-name var-value) (in-hash assignments)])
    (log-info "Parsed variable: @~a = ~s" var-name var-value))
  
  assignments)

;; @function{extract-assignments-from-ast}
;; @description{Recursively extracts variable assignments from LLM-MD AST}
;; @param[ast]{any/c} The AST to search
;; @returns{hash?} A hash of variable name to value mappings
(define (extract-assignments-from-ast ast)
  (define assignments (make-hash))
  
  ;; Recursive function to traverse AST
  (define (traverse node)
    (cond
      ;; Handle assignment nodes
      [(assignment? node)
       (define var (assignment-variable node))
       (define value (assignment-value node))
       (when (variable? var)
         (define var-name (string->symbol (variable-id var)))
         (define var-value (extract-value-from-ast value))
         (hash-set! assignments var-name var-value)
         (log-debug "Found assignment: @~a = ~s" var-name var-value))]
      
      ;; Handle LLM-MD command nodes
      [(llm-md-command? node)
       (traverse (llm-md-command-content node))]
      
      ;; Handle lists (traverse each element)
      [(list? node)
       (for-each traverse node)]
      
      ;; Handle other structured nodes by traversing their contents
      [(agent-message? node)
       (traverse (agent-message-content node))]
      
      ;; Handle llm-md-file nodes
      [(llm-md-file? node)
       (for-each traverse (llm-md-file-messages node))]
      
      ;; Handle escaped-text nodes by parsing their content as LLM-MD
      [(escaped-text? node)
       (define text-content (escaped-text-text node))
       (log-debug "Processing escaped text content for assignments: ~s" text-content)
       (with-handlers ([exn:fail? (lambda (e)
                                    (log-debug "Failed to parse escaped text as LLM-MD: ~a" (exn-message e)))])
         (define-values (parsed-ast start-pos end-pos) 
           (parse-llm-md (open-input-string text-content)))
         (when parsed-ast
           (traverse parsed-ast)))]
      
      ;; Ignore other node types
      [else (void)]))
  
  (traverse ast)
  assignments)

;; @function{extract-value-from-ast}
;; @description{Extracts the actual value from an AST value node}
;; @param[value-node]{any/c} The AST value node
;; @returns{any/c} The extracted value
(define (extract-value-from-ast value-node)
  (cond
    [(string-text? value-node) (string-text-text value-node)]
    [(text-content? value-node) (text-content-text value-node)]
    [(number? value-node) value-node]
    [(boolean? value-node) value-node]
    [(string? value-node) value-node]
    [else (format "~a" value-node)]))  ; Convert to string as fallback

;; @function{update-environment-with-variables}
;; @description{Updates environment with variable assignments}
;; @param[assignments]{hash?} Hash of variable name to value mappings
;; @param[env]{environment?} The environment to update
;; @returns{void?}
(define (update-environment-with-variables assignments env)
  (for ([(var-name var-value) (in-hash assignments)])
    (set-variable! (symbol->string var-name) var-value env)))

;; ===== Agent Loop Execution =====

;; @function{execute-agent-loop}
;; @description{Executes an agent loop (`!>>`) operation.}
;; @param[loop-ast]{agent-loop-chain?} The AST node for the loop.
;; @param[initial-input]{any/c} The input to the first iteration's HEAD.
;; @param[parent-env]{environment?} The environment in which the loop is executed.
;; @returns{conversation?} The final conversation from the loop execution.
(define (execute-agent-loop loop-ast initial-input parent-env exec-agent-element)
  (log-info "Executing agent loop (!>>)")

  ;; Create a unique prompt tag for this loop instance. This defines the boundary
  ;; for non-local exits like 'break, 'return, or budget exhaustion.
  (define loop-prompt-tag (make-continuation-prompt-tag 'agent-loop))

  ;; Store the initial conversation to track the full history, and a box for the final state
  (define initial-input-str (content->string initial-input))
  (define initial-conversation
    (make-conversation (list (hash 'role "user" 'content initial-input-str)) ""))

  (define final-conversation-state (box initial-conversation))

  ;; `call-with-continuation-prompt` establishes the control boundary.
  ;; Any `abort-current-continuation` call targeting `loop-prompt-tag`
  ;; will immediately jump here and return the aborted value.
  (define loop-result
    (call-with-continuation-prompt
     (lambda ()
       (log-debug "Agent loop prompt set.")

       ;; 1. Initialization with contracts
       (define loop-env-L (make-environment parent-env))

       ;; 1.1 Extract and parse contracts from TOML data in the parent environment
       (define toml-data (lookup-variable/default "context_toml" parent-env (hash)))
       (log-debug "Agent loop: TOML data keys: ~a" (hash-keys toml-data))
       (define var-contracts (parse-variable-contracts toml-data))
       (define agent-contracts (parse-agent-contracts toml-data))
       (log-debug "Agent loop: Parsed ~a variable contracts, ~a agent contracts"
                  (hash-count var-contracts)
                  (hash-count agent-contracts))
       (define protocols
         (cond
           ;; Try different possible locations for protocols
           [(hash-ref toml-data 'contracts.protocols #f)]
           [(hash-ref toml-data "contracts.protocols" #f)]
           [(and (hash-ref toml-data 'contracts #f)
                 (hash-ref (hash-ref toml-data 'contracts) 'protocols #f))]
           [(and (hash-ref toml-data "contracts" #f)
                 (hash-ref (hash-ref toml-data "contracts") "protocols" #f))]
           [else (hash)]))

       ;; 1.2 Store contracts in loop environment for later access
       (define-variable! "var-contracts" var-contracts loop-env-L)
       (define-variable! "agent-contracts" agent-contracts loop-env-L)
       (define-variable! "protocols" protocols loop-env-L)

       ;; 1.2a Try to inherit contracts from parent environment if not found in TOML
       (when (and (hash-empty? var-contracts) (hash-empty? agent-contracts))
         (log-debug "No contracts found in TOML, trying to inherit from parent environment")
         (define parent-var-contracts (lookup-variable/default "var-contracts" parent-env (hash)))
         (define parent-agent-contracts (lookup-variable/default "agent-contracts" parent-env (hash)))
         (when (not (hash-empty? parent-var-contracts))
           (set! var-contracts parent-var-contracts)
           (define-variable! "var-contracts" var-contracts loop-env-L)
           (log-debug "Inherited ~a variable contracts from parent" (hash-count var-contracts)))
         (when (not (hash-empty? parent-agent-contracts))
           (set! agent-contracts parent-agent-contracts)
           (define-variable! "agent-contracts" agent-contracts loop-env-L)
           (log-debug "Inherited ~a agent contracts from parent" (hash-count agent-contracts))))

       ;; 1.3 Initialize shared variables according to contracts
       (initialize-variables-from-contracts var-contracts loop-env-L)

       ;; 1.4 Pre-resolve agent configurations for the loop
       (define head-element (agent-loop-chain-head loop-ast))
       (define tail-elements (agent-loop-chain-body loop-ast))
       (define all-loop-elements (cons head-element tail-elements))

       ;; Resolve each agent specification once using the parent environment
       (define resolved-agent-configs (make-hash))
       (for ([element all-loop-elements])
         (define agent-ast (agent-element-agent element))
         (define agent-name
         (cond
         [(agent? agent-ast) (agent-id-name (agent-identifier agent-ast))]
         [(node-reference? agent-ast) (agent-id-name (node-reference-identifier agent-ast))]
         [else "assistant"]))
         (define agent-config (resolve-agent-specification agent-ast loop-env-L))
         (when agent-config
           (hash-set! resolved-agent-configs agent-name agent-config)
           (log-debug "Agent loop: Pre-resolved agent '~a' with model '~a'"
                      agent-name
                      (hash-ref agent-config 'model "unknown"))))

       (log-debug "Agent loop: Pre-resolved ~a agent configurations"
                  (hash-count resolved-agent-configs))

       ;; 1.4 Set up auto-variables for tracking
       (define-variable! "iteration_count" 0 loop-env-L)
       (define-variable! "total_tokens" 0 loop-env-L)
       (define loop-budget
         ;; Try to get from protocols
         (or (hash-ref protocols 'max-iterations (hash-ref protocols "max-iterations" #f))
             ;; Fall back to loop constraints
             (let ([constraints (agent-loop-chain-constraints loop-ast)])
               (cond
                 [(hash? constraints) (hash-ref constraints 'loop-budget 100)]
                 [(not constraints) 100] ; Handle #f constraints
                 [else 100])))) ; Default fallback

       (log-debug "Loop budget set to: ~a" loop-budget)

       ;; Recursive helper function to handle each iteration.
       (let run-iteration ([k 0]
                           [current-input initial-input-str])
         (log-info "Loop iteration ~a/~a" (+ k 1) loop-budget)

         ;; Check budget before starting the iteration.
         (when (>= k loop-budget)
           (log-warning "Loop budget exhausted. Terminating.")
           (abort-current-continuation loop-prompt-tag 'budget-exhausted))

         ;; 2. Create the ephemeral iteration environment `Ik`.
         (define iter-env-Ik (make-environment loop-env-L))
         ;; Initialize the command queue for `eval!`.
         (define-variable! "__eval_queue" '() iter-env-Ik)

         ;; Ensure contract-related functions are available with defaults
         (define (safe-enhance-system-prompts-with-contracts contracts env)
           (with-handlers ([exn:fail? (lambda (e)
                                        (log-debug "Contract enhancement failed: ~a"
                                                   (exn-message e)))])
             (enhance-system-prompts-with-contracts contracts env)))

         (define (safe-initialize-loop-scoped-variables contracts env)
           (with-handlers ([exn:fail? (lambda (e)
                                        (log-debug "Loop variable initialization failed: ~a"
                                                   (exn-message e)))])
             (initialize-loop-scoped-variables contracts env)))

         (define (safe-check-protocol-condition protocols condition env)
           (with-handlers ([exn:fail? (lambda (e)
                                        (log-debug "Protocol condition check failed: ~a"
                                                   (exn-message e))
                                        #f)])
             (check-protocol-condition protocols condition env)))

         (define (safe-update-total-tokens! env)
           (with-handlers ([exn:fail? (lambda (e)
                                        (log-debug "Token update failed: ~a" (exn-message e)))])
             (update-total-tokens! env)))

         ;; Initialize loop-scoped variables for this iteration
         (safe-initialize-loop-scoped-variables var-contracts iter-env-Ik)

         ;; Enhance system prompts with contract information
         (safe-enhance-system-prompts-with-contracts agent-contracts iter-env-Ik)

         (log-debug "Created iteration environment Ik for k=~a" k)

         ;; i. Execute HEAD in `Ik` with contract-based variable passing.
         (define head-agent (agent-element-agent head-element))
         (define head-agent-name
           (cond
             [(agent? head-agent) (agent-id-name (agent-identifier head-agent))]
             [(node-reference? head-agent) (agent-id-name (node-reference-identifier head-agent))]
             [else "unknown"]))
         (define head-agent-config (hash-ref resolved-agent-configs head-agent-name #f))

         (log-debug "Loop iteration ~a - executing HEAD agent: ~a" k head-agent-name)

         ;; Extract variables required by HEAD agent
         (define head-variables
           (extract-variables-for-agent head-agent-name agent-contracts var-contracts iter-env-Ik))

         ;; Generate prompt with variables
         (define head-prompt
           (generate-variable-prompt head-agent-name head-variables agent-contracts current-input))

         ;; Execute HEAD agent with variable-based input
         (define head-result-conv
           (if head-agent-config
               (execute-agent-with-config head-agent-config head-prompt head-agent-name)
               (exec-agent-element head-element head-prompt iter-env-Ik)))

         ;; Extract variable assignments from HEAD response
         (define head-response (hash-ref (last (conversation-messages head-result-conv)) 'content))
         (define head-assignments (parse-variable-assignments head-response))

         ;; Update environment with new variables
         (update-environment-with-variables head-assignments iter-env-Ik)

         (log-debug "HEAD executed. Variable assignments: ~a" head-assignments)

         ;; ii. Check for loop termination signals from HEAD's output.
         (when (regexp-match? #rx"\\{\\{@(break|return|eof)\\}\\}" head-response)
           (log-info "Loop terminating with signal from HEAD")
           (abort-current-continuation loop-prompt-tag 'terminated))

         ;; iii. Execute TAIL agents in `Ik`, using contract-based variable passing.
         (define tail-responses '())

         ;; Execute each tail agent
         (for ([tail-element tail-elements])
           (define tail-agent (agent-element-agent tail-element))
           (define tail-agent-name
             (cond
               [(agent? tail-agent) (agent-id-name (agent-identifier tail-agent))]
               [(node-reference? tail-agent) (agent-id-name (node-reference-identifier tail-agent))]
               [else "unknown"]))
           (define tail-agent-config (hash-ref resolved-agent-configs tail-agent-name #f))

           (log-debug "Loop iteration ~a - executing TAIL agent: ~a" k tail-agent-name)

           ;; Extract variables required by TAIL agent from the potentially updated environment
           (define tail-variables
             (extract-variables-for-agent tail-agent-name agent-contracts var-contracts iter-env-Ik))

           ;; Generate prompt with variables only (no base input)
           (define tail-prompt
             (generate-variable-prompt tail-agent-name tail-variables agent-contracts ""))

           ;; Execute TAIL agent with variable-based input
           (define tail-result-conv
             (if tail-agent-config
                 (execute-agent-with-config tail-agent-config tail-prompt tail-agent-name)
                 (exec-agent-element tail-element tail-prompt iter-env-Ik)))

           ;; Extract variable assignments from TAIL response
           (define tail-response (hash-ref (last (conversation-messages tail-result-conv)) 'content))
           (define tail-assignments (parse-variable-assignments tail-response))

           ;; Update environment with new variables
           (update-environment-with-variables tail-assignments iter-env-Ik)

           (set! tail-responses (cons tail-response tail-responses))

           (log-debug "TAIL agent ~a executed. Variable assignments: ~a"
                      tail-agent-name
                      tail-assignments))

         ;; Update the final conversation state with all responses
         (define current-messages (conversation-messages (unbox final-conversation-state)))
         (define new-messages
           (append (list (hash 'role (format "@~a" head-agent-name) 'content head-response))
                   (for/list ([resp (reverse tail-responses)]
                              [tail-element tail-elements])
                     (define tail-agent (agent-element-agent tail-element))
                     (define tail-agent-name
                       (cond
                         [(agent? tail-agent) (agent-id-name (agent-identifier tail-agent))]
                         [(node-reference? tail-agent)
                          (agent-id-name (node-reference-identifier tail-agent))]
                         [else "unknown"]))
                     (hash 'role (format "@~a" tail-agent-name) 'content resp))))
         (define updated-conv (make-conversation (append current-messages new-messages) ""))
         (set-box! final-conversation-state updated-conv)

         ;; Update auto-managed variables after iteration
         (set-variable! "iteration_count" (+ k 1) loop-env-L)
         (safe-update-total-tokens! loop-env-L)

         ;; Check if we've reached the budget after this iteration
         (when (>= (add1 k) loop-budget)
           (log-info "Loop completed after ~a iterations (budget: ~a)" (+ k 1) loop-budget)
           (abort-current-continuation loop-prompt-tag 'completed))

         ;; Check success/stop conditions from protocols
         (when (safe-check-protocol-condition protocols 'success-condition iter-env-Ik)
           (log-info "Success condition met. Terminating loop.")
           (abort-current-continuation loop-prompt-tag 'success))

         (when (safe-check-protocol-condition protocols 'stop-condition iter-env-Ik)
           (log-info "Stop condition met. Terminating loop.")
           (abort-current-continuation loop-prompt-tag 'stop))

         ;; The current input remains the same for the next iteration
         ;; (variables are passed through the environment)
         (run-iteration (+ k 1) current-input)))
     loop-prompt-tag
     (lambda (aborted-value) aborted-value))) ; Handler function for aborted values

  ;; Return the final conversation state from the box.
  (let ([final-conv (unbox final-conversation-state)])
    (log-debug "Agent loop completed. Final conversation has ~a messages."
               (length (conversation-messages final-conv)))
    final-conv))
