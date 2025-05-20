# Implementation Plan for LLM-MD Agent Support

This implementation plan outlines how to enhance our CLI tool to support sending messages to agents from within an LLM-MD file. We'll focus on local agents in this initial implementation, with remote agents planned for a future version.

## 1. Overview of Agent Types

An agent in our system can be:
- A model and provider defined in the context of the current LLM-MD file
- An LLM-MD URN (urn:llm:provider:model)
- An OCAPN URI (future version)
- A URL that resolves to a valid LLM-MD file
- The default model (specified as "assistant" or left blank)
- A variable reference to one of the above

## 2. Core Components

### 2.1. Agent Resolution

```racket
;; @function interpret-agent
;; @description Interprets an agent reference to determine its target
;; @param agent The agent to interpret
;; @param env The current environment
;; @return The agent identifier as a string
(define (interpret-agent agent env)
  (match agent
    [(? agent? a)
     (define agent-id-obj (agent-identifier a))
     (define agent-name (agent-id-name agent-id-obj))
     (log-debug "Interpreting agent: ~a" agent-name)
     agent-name]
    [(? node-reference? ref)
     (define ref-id-obj (node-reference-identifier ref))
     (define ref-name (agent-id-name ref-id-obj))
     (or (lookup-variable ref-name env)
         (error 'interpret-agent "Undefined agent reference: ~a" ref-name))]
    [_ (error 'interpret-agent "Invalid agent type: ~a" agent)]))
```

### 2.2. Agent Chain Analysis

```racket
;; @function extract-target-agent
;; @description Extracts the target agent from an agent chain
;; @param agent-chain The agent chain to analyze
;; @param env The current environment
;; @return The target agent identifier
(define (extract-target-agent agent-chain env)
  (define elements (agent-chain-elements agent-chain))
  (if (pair? elements)
      (let* ([last-element (last elements)]
             [agent-obj (agent-element-agent last-element)])
        (interpret-agent agent-obj env))
      (error 'extract-target-agent "Empty agent chain")))
```

## 3. Modifications to process-llm-md-ast

```racket
(define/contract (process-llm-md-ast ast
                                     [provider 'anthropic]
                                     [model #f]
                                     #:splice-content [splice-content #f]
                                     #:last-messages [last-messages #f])
  (->* (llm-md-file?)
       (symbol? (or/c #f string?)
                #:splice-content (or/c #f string?)
                #:last-messages (or/c #f exact-nonnegative-integer?))
       conversation?)

  ;; Create environment and evaluate the AST
  (define env (make-environment))

  ;; Set the splice content in the environment if provided
  (when splice-content
    (set-variable! "input" splice-content env))

  ;; Set the provider and model in the environment
  (set-variable! "llm-provider" (symbol->string provider) env)
  (when model
    (set-variable! "llm-model" model env))

  ;; Filter messages if last-messages is specified
  (define filtered-ast
    (if last-messages
        (let* ([all-messages (llm-md-file-messages ast)]
               ;; Always include context message if present
               [context-msg (let ([contexts (filter context-message? all-messages)])
                              (and (pair? contexts) (first contexts)))]
               ;; Get non-context messages
               [content-messages (filter (λ (msg) (not (context-message? msg))) all-messages)]
               ;; Take the last N messages
               [last-content-messages (take-right content-messages
                                                  (min last-messages (length content-messages)))]
               ;; Combine context message (if present) with last N content messages
               [filtered-messages (if context-msg
                                      (cons context-msg last-content-messages)
                                      last-content-messages)])
          (llm-md-file filtered-messages))
        ;; No filtering
        ast))

  ;; Evaluate the (possibly filtered) AST to get a conversation
  (define conv (evaluate-llm-md filtered-ast env #:input-content splice-content))

  ;; Try to extract model from TOML context data
  (define context-msg
    (let ([contexts (filter context-message? (llm-md-file-messages ast))])
      (and (pair? contexts) (first contexts))))

  (define context-model
    (if context-msg
        (get-hash-value (context-message-toml-data context-msg) "model" #f)
        #f))

  ;; Parse URN if present and extract both provider and model
  (define-values (extracted-provider extracted-model)
    (if (and context-model (string? context-model) (string-prefix? context-model "urn:llm:"))
        (let ([parsed-urn (parse-llm-urn context-model)])
          ;; Return both provider and model from URN
          (values (llm-urn-provider parsed-urn) (llm-urn-model parsed-urn)))
        (values provider context-model)))

  ;; Command-line provider takes precedence over extracted provider
  (define effective-provider
    (if (not (eq? provider 'anthropic)) ; Only override if not default
        provider
        extracted-provider))

  ;; Command-line model takes precedence over context model
  (define effective-model
    (cond
      [model model]
      [extracted-model extracted-model]
      [else
       (case provider
         [(anthropic) "claude-3-7-sonnet-20250219"]
         [(openai) "o3-mini-2025-01-31"]
         [else #f])]))

  ;; Get the last agent message to determine the target agent
  (define last-agent-msg 
    (let ([msgs (filter agent-message? (llm-md-file-messages filtered-ast))])
      (and (pair? msgs) (last msgs))))
  
  ;; Send the conversation to the appropriate agent and get a response
  (define response
    (with-handlers ([exn:fail? (λ (e)
                                 (log-error "Error routing message: ~a" (exn-message e))
                                 ;; Fall back to default provider/model
                                 (if effective-model
                                     (send-prompt effective-provider conv #:model effective-model)
                                     (send-prompt effective-provider conv)))])
      (if last-agent-msg
          (let* ([agent-chain (agent-message-agent-chain last-agent-msg)]
                 [target-agent-str (extract-target-agent agent-chain env)])
            
            (cond
              ;; Default agent (assistant or empty string)
              [(or (equal? target-agent-str "")
                   (equal? target-agent-str "assistant"))
               (log-info "Using default agent: ~a/~a" effective-provider effective-model)
               (if effective-model
                   (send-prompt effective-provider conv #:model effective-model)
                   (send-prompt effective-provider conv))]
              
              ;; LLM-MD URN
              [(string-prefix? target-agent-str "urn:llm:")
               (let ([parsed-urn (parse-llm-urn target-agent-str)])
                 (log-info "Using agent from URN: ~a/~a" 
                           (llm-urn-provider parsed-urn)
                           (llm-urn-model parsed-urn))
                 (send-prompt (llm-urn-provider parsed-urn)
                              conv
                              #:model (llm-urn-model parsed-urn)))]
              
              ;; URL (future implementation)
              [(regexp-match? #rx"^https?://" target-agent-str)
               (log-warning "URL-based agents not yet implemented")
               (if effective-model
                   (send-prompt effective-provider conv #:model effective-model)
                   (send-prompt effective-provider conv))]
              
              ;; Treat as model name
              [else
               (log-info "Using specified model: ~a/~a" effective-provider target-agent-str)
               (send-prompt effective-provider conv #:model target-agent-str)]))
          
          ;; No agent message, use default
          (begin
            (log-info "No agent message, using default: ~a/~a" 
                      effective-provider effective-model)
            (if effective-model
                (send-prompt effective-provider conv #:model effective-model)
                (send-prompt effective-provider conv))))))

  ;; Add the response to the conversation and return it
  (make-conversation (append (conversation-messages conv)
                           (list (hash 'role "assistant" 'content response)))
                   (conversation-system-message conv)))
```

## 4. Handling Sandboxing & Resource Management

### 4.1. Sandboxing
For local agents, we'll use environment isolation:

```racket
;; @function with-sandboxed-environment
;; @description Creates a sandboxed environment for evaluating an untrusted LLM-MD file
;; @param thunk The function to execute in the sandboxed environment
;; @return The result of the thunk
(define (with-sandboxed-environment thunk)
  (parameterize ([current-custodian (make-custodian)]
                 [current-namespace (make-base-namespace)])
    (dynamic-wind
      void
      thunk
      (λ () 
        (custodian-shutdown-all (current-custodian))))))
```

### 4.2. Resource Management
We'll implement rate limiting and timeout handling:

```racket
;; @function with-resource-limits
;; @description Executes a thunk with resource limits
;; @param thunk The function to execute
;; @param timeout-seconds Maximum execution time in seconds
;; @return The result of the thunk or an error
(define (with-resource-limits thunk #:timeout-seconds [timeout-seconds 30])
  (define result-channel (make-channel))
  
  (define worker-thread
    (thread 
     (λ () 
       (with-handlers ([exn:fail? (λ (e) (channel-put result-channel (cons 'error e)))])
         (define result (thunk))
         (channel-put result-channel (cons 'success result))))))
  
  (define timeout-thread
    (thread 
     (λ ()
       (sleep timeout-seconds)
       (channel-put result-channel (cons 'timeout "Operation timed out")))))
  
  (define result (channel-get result-channel))
  (kill-thread timeout-thread)
  (kill-thread worker-thread)
  
  (match result
    [(cons 'success value) value]
    [(cons 'error e) (raise e)]
    [(cons 'timeout msg) (error 'with-resource-limits "~a" msg)]))
```

## 5. Error Handling Strategy

We'll implement comprehensive error handling:

```racket
;; @function handle-agent-errors
;; @description Handles errors during agent processing
;; @param agent-id The agent identifier
;; @param thunk The function to execute
;; @return The result of the thunk or a default response
(define (handle-agent-errors agent-id thunk)
  (with-handlers 
      ([(λ (e) (and (exn:fail? e) (regexp-match? #rx"rate.*limit" (exn-message e))))
        (λ (e)
          (log-error "Rate limit exceeded for agent ~a: ~a" agent-id (exn-message e))
          "I'm currently experiencing high demand. Please try again in a moment.")]
       
       [(λ (e) (and (exn:fail? e) (regexp-match? #rx"timeout" (exn-message e))))
        (λ (e)
          (log-error "Timeout for agent ~a: ~a" agent-id (exn-message e))
          "Sorry, it's taking me longer than expected to respond. Please try again with a simpler query.")]
       
       [exn:fail? 
        (λ (e)
          (log-error "Error processing agent ~a: ~a" agent-id (exn-message e))
          "I encountered an error processing your request. Please try again.")])
    (thunk)))
```

## 6. Concurrency Management

For handling multiple agent requests efficiently:

```racket
;; @function process-agents-concurrently
;; @description Processes multiple agents concurrently with resource management
;; @param agents List of agent IDs to process
;; @param process-fn Function to process each agent
;; @return List of results in the same order as agents
(define (process-agents-concurrently agents process-fn)
  (define results (make-vector (length agents) #f))
  (define semaphore (make-semaphore 5)) ; Limit concurrent processing
  
  (define threads
    (for/list ([agent (in-list agents)]
               [i (in-naturals)])
      (thread
       (λ ()
         (semaphore-wait semaphore)
         (with-handlers ([exn:fail? (λ (e) 
                                      (vector-set! results i (cons 'error e)))])
           (define result (process-fn agent))
           (vector-set! results i (cons 'success result)))
         (semaphore-post semaphore)))))
  
  ;; Wait for all threads to complete
  (for ([t threads]) (thread-wait t))
  
  ;; Process results
  (for/list ([r (in-vector results)])
    (match r
      [(cons 'success value) value]
      [(cons 'error e) (raise e)]
      [_ (error "Unexpected result format")])))
```

## 7. Future Considerations for Remote Agents

For the future implementation with Spritely Goblins:

```racket
;; @function send-to-remote-agent
;; @description Sends a message to a remote agent using OCAPN
;; @param uri OCAPN URI for the remote agent
;; @param message The message to send
;; @return The agent's response
;; @note This is a placeholder for future implementation
(define (send-to-remote-agent uri message)
  (error 'send-to-remote-agent 
         "Remote agents are not supported in this version. Planned for future implementation with Spritely Goblins."))
```

## 8. Conclusion

This implementation plan provides a comprehensive approach to supporting agent chains in our LLM-MD CLI tool. It handles the various agent types, provides proper error handling and resource management, and lays the groundwork for future expansion to remote agents using Spritely Goblins. The changes focus on modifying `process-llm-md-ast` in `cli.rkt` to examine the last message's agent chain and route messages accordingly.


# Enhanced Agent-Chains Implementation Plan with LLM-MD File Support

## Overview

Building on the initial agent-chains implementation, I'll add support for using LLM-MD files as agents, allowing for modular, reusable agent definitions both locally and remotely.

## Extended Agent Types

An agent can now be any one of:

1. A model/provider defined in the context (e.g., `opus = "urn:llm:anthropic:claude-3-opus-20240229"`)
2. A LLM-MD URN (e.g., `"urn:llm:anthropic:claude-3-7-sonnet-20250219"`)
3. A URL resolving to a valid LLM-MD file (e.g., `"https://example.com/agents/researcher.md"`)
4. A local path to a valid LLM-MD file (e.g., `"./agents/researcher.md"`)
5. The default model (specified as `assistant` or left blank)
6. A variable reference to one of the above (e.g., `@expert_agent`)

## Implementation Approach

### 1. Enhanced Agent Detection and Resolution

Modify the agent resolution system to detect different agent types:

```racket
(define (resolve-agent agent-ref env)
  (cond
    ;; Variable reference (e.g., @expert)
    [(variable-reference? agent-ref)
     (resolve-agent (lookup-variable (variable-name agent-ref) env) env)]
    
    ;; Direct URN (e.g., urn:llm:anthropic:claude-3-opus)
    [(llm-urn-string? agent-ref) 
     (make-model-agent agent-ref)]
    
    ;; Local file path (e.g., ./agents/researcher.md)
    [(local-file-path? agent-ref)
     (make-file-agent agent-ref #:local? #t)]
    
    ;; URL (e.g., https://example.com/agents/researcher.md)
    [(url-string? agent-ref)
     (make-file-agent agent-ref #:local? #f)]
    
    ;; Named agent from context (resolve from environment)
    [(string? agent-ref)
     (resolve-agent (lookup-variable (format "agent:~a" agent-ref) env '()) env)]
    
    ;; Default fallback
    [else (make-model-agent (lookup-variable "model" env))]))
```

### 2. File-Based Agent Processing

Add support for processing LLM-MD files as agents:

```racket
(define (process-file-agent agent-path conversation)
  (define file-content
    (if (local-file-path? agent-path)
        (file->string (resolve-file-path agent-path))
        (fetch-url-content agent-path)))
  
  ;; Format conversation for splicing
  (define conversation-text 
    (format-conversation-for-splice conversation))
  
  ;; Process the agent file with the conversation as input
  (process-llm-md-string file-content #:splice-content conversation-text))
```

### 3. Message Splicing Implementation

Create a function to format the conversation for splicing into agent files:

```racket
(define (format-conversation-for-splice conversation)
  (string-join
   (for/list ([msg (conversation-messages conversation)])
     (format "### ~a >>>\n\n~a"
             (string-titlecase (hash-ref msg 'role))
             (format-mixed-content (hash-ref msg 'content))))
   "\n\n"))
```

### 4. Agent Chain Processing with File Support

Update the sequential chain processing to handle file-based agents:

```racket
(define (process-sequential-chain agents conversation env)
  (let loop ([remaining-agents agents]
             [current-conv conversation])
    (if (null? remaining-agents)
        current-conv  ;; Final result
        (let* ([agent (car remaining-agents)]
               [resolved-agent (resolve-agent agent env)]
               [next-conv 
                (cond
                  [(file-agent? resolved-agent)
                   (process-file-agent 
                     (file-agent-path resolved-agent) 
                     current-conv)]
                  [(model-agent? resolved-agent)
                   (process-model-agent 
                     (model-agent-urn resolved-agent) 
                     current-conv)]
                  [else current-conv])])
          (loop (cdr remaining-agents) next-conv)))))
```

### 5. Context and Variable Handling

Implement a mechanism to handle context variables when processing file-based agents:

- By default, file-based agents have their own isolated context
- Add an option to pass specific variables from the parent context:

```racket
;; In context.toml
[agent_context_options]
pass_variables = ["api_key", "system_defaults", "user_preferences"]
```

### 6. Security Considerations

Add security measures for remote file processing:

```racket
(define (fetch-url-content url)
  (with-handlers ([exn:fail:network? 
                   (λ (e) 
                     (log-error "Failed to fetch agent URL: ~a" url)
                     (raise e))])
    (define timeout-seconds 10)
    (define port (with-timeout timeout-seconds (get-pure-port (string->url url))))
    (define content (port->string port))
    (close-input-port port)
    content))
```

## Implementation Into Existing Code

### Agent Definition in Context

```toml
# Default model
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"

# Model-based agents
opus = "urn:llm:anthropic:claude-3-opus-20240229"
gpt4 = "urn:llm:openai:gpt-4"

# File-based agents
researcher = "./agents/researcher.md"
coder = "https://example.com/agents/coder.md"
```

### Message Syntax Examples

```
## user >>> researcher
Research quantum computing advances in 2024.

## user >>> researcher >>> opus
Research quantum computing, then have Claude Opus analyze the findings.

## user >>> (researcher >>> coder)
Research quantum computing, then have the result passed to the coding agent.
```

## Testing Strategy

Add test cases for:
1. Local file-based agents
2. Remote URL-based agents
3. Mixed chains with model and file agents
4. Error handling for missing or invalid agent files

## Conclusion

This enhanced implementation plan provides a powerful mechanism for creating modular, reusable agents using LLM-MD files. By supporting local files and remote URLs, users can create a library of specialized agents that can be composed into complex chains, enabling sophisticated conversation flows and agent collaboration.
