### context >>>
lang = "llm-md"
system = "You are an expert command line interface designer and racket lang programmer"
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
parameters = { temperature = 1, max_tokens = 32000, thinking = { type = "enabled", budget_tokens = 8000 } }
cli-guide = "llm-md/corpus/CLI-GUIDE.md"
dsl-guide = "llm-md/corpus/DSL-GUIDE.md"
llm-md-docs = "docs/llm-md.txt"
racket-guide = "llm-md/corpus/RACKET-GUIDE.md"
main-app = "./main.rkt"
cli = "./cli.rkt"
man-page = "man/llm-md.1.md"
readme = "README.md"
user-docs = "pollen/user-docs.html.pm"
tech-docs =  "scribblings/index.scrbl"
main-docs = "docs/tech-docs.md"
make-docs = "scripts/make-docs.sh"
parser = "src/parser/parser.rkt"
root-dir = "../"
context = "llm-md/corpus/context.md"
info  = "./info.rkt"
llm-md-module = "./llm-md.rkt"
llm-md-bnf = "scribblings/llm-md-bnf.scrbl"

### user >>>

Your task is to create a plan to support agent-chains.

An agent chain should specify how to send messages to ai agents.

To begin with, lets consider defining an agent with our urn syntax, currently our default model is;

```
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
```

however we want to support multiple agents;

```
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
opus = ""urn:llm:anthropic:claude-3-opus-20240229"
```

and specify which model to send the conversation to for a response based on our agent-chain syntax;

```
## user >>>

hi claude 
...

(send to default model)
```


or 

```
## user >>> opus

hi opus

...

(send to opus)

```

Here is our grammar;

{{@llm-md-bnf}}

Here is our cli code;

{{@cli}}

Here is our full src code;

{{@src}}



### Assistant >>>

```thinking

I'm tasked with creating a plan to support agent-chains in the llm-md system. The goal is to specify how to send messages to AI agents using a custom syntax, allowing users to choose which model should receive and respond to a message.

Let's break down the requirements and current code:

1. Current system:
   - Uses URN syntax to specify a default model: `model ="urn:llm:anthropic:claude-3-7-sonnet-20250219"`
   - We need to extend this to support multiple agents/models: `opus ="urn:llm:anthropic:claude-3-opus-20240229"`

2. Desired behavior:
   - Enable users to specify which model handles a specific message
   - Default format should send to the default model: `## user >>> message...`
   - Named agent format should send to that specific model: `## user >>> opus message...`

The codebase is extensive, but I'll focus on understanding the relevant parts for this feature:

1. Parser and AST definitions that handle the message syntax
2. The message handling and routing code
3. The CLI code that processes commands and files

Looking at the code:

- `src/parser/ast.rkt` defines the abstract syntax tree structures
- `src/parser/parser.rkt` handles parsing the LLM-MD format
- `src/interpreter/evaluation.rkt` evaluates messages and manages conversations
- `cli.rkt` is the main command-line interface

The key insight from the provided examples is that we need to extend the parser to understand an optional agent identifier after the user/agent marker, and then route the message to the appropriate model based on that identifier.

Let me create a plan:

## Implementation Plan for Agent Chains Feature

1. **Modify the AST Definition**:
   - Extend `agent-message` to include an optional agent target field
   - This would represent the name of the agent/model the message should be sent to

2. **Update Parser Logic**:
   - Modify `parse-agent-chain` function to extract the agent target name
   - Parse agent identifiers like `opus` to match them to the model URNs

3. **Update Evaluation Logic in `evaluation.rkt`**:
   - Modify `process-llm-md-ast` to handle agent targets
   - When processing messages, check if an agent target is specified
   - If so, look up the corresponding model URN and use it for that message

4. **Update Message Routing in `api.rkt`**:
   - Modify the `send-prompt` function to accept a specific model override per message
   - Route each message to the appropriate model based on the agent target

5. **CLI Updates**:
   - Update the CLI interface to support the new agent-chain syntax
   - Modify the command processing to handle agent routing

Let me now outline the specific code changes needed:

### 1. AST Modifications
In `ast.rkt`, we need to extend the agent-message structure to include a target agent field.

### 2. Parser Updates
In `parser.rkt`, modify the message parsing to extract agent targets.

### 3. Evaluation Updates
In `evaluation.rkt`, update the `evaluate-llm-md` function to handle agent targets and model routing.

### 4. API Updates
In `api.rkt`, modify `send-prompt` to route messages to specific models.

Now I'll create a more detailed implementation plan with specific code changes.
```

# Agent Chains Implementation Plan for LLM-MD

## Overview

I'll design a system to support agent-chains in LLM-MD, allowing users to specify different AI models for different messages within a conversation. This will enhance the flexibility of the system, enabling users to leverage different model capabilities within a single conversation flow.

## Current System

Currently, LLM-MD defines a default model in the context section:
```toml
model ="urn:llm:anthropic:claude-3-7-sonnet-20250219"
```

Messages are then sent to this model by default:
```
### user >>>
Hi Claude
```

## Proposed Solution

We'll extend this system to:
1. Support defining multiple named models in the context
2. Allow directing messages to specific models via simple syntax
3. Maintain backward compatibility

## Implementation Plan

### 1. Context Section Extensions

Allow defining multiple models in the context section:

```toml
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"  # Default model
opus = "urn:llm:anthropic:claude-3-opus-20240229"       # Named additional model
gpt4 = "urn:llm:openai:gpt-4"                          # Another named model
```

These would be stored as variables in the environment, making them accessible throughout the conversation.

### 2. Parser Modifications

Extend the parser to recognize agent specification in message headers:

```racket
;; Modify parse-agent-chain in src/parser/parser.rkt
(define (parse-agent-chain header)
  ;; Extract the chain part from the header
  (define chain-part
    (if (regexp-match? #rx"###" header)
        (let ([matches (regexp-match #rx"###\\s*(.*?)\\s*$" header)])
          (if (and matches (>= (length matches) 2))
              (string-trim (cadr matches))
              ""))
        header))
  
  ;; Parse the agent chain including potential model target
  (define input-port (open-input-string chain-part))
  (port-count-lines! input-port)
  
  ;; Use lexer and agent-chain-parser to parse the chain
  (define (lex) ((llm-md-lexer) input-port))
  (define parse-result (agent-chain-parser lex))
  
  ;; Return the parsed agent chain
  (if (agent-chain? parse-result)
      parse-result
      (error 'parse-agent-chain "Parser did not return an agent-chain struct")))
```

Update the agent-chain-parser grammar to handle agent targeting:

```racket
(grammar
 (agent-chain 
  [(agent-elements) (agent-chain $1)]
  [(agent-chain operation agent-elements)
   (agent-chain (append (agent-chain-elements $1)
                        (map (lambda (elem)
                               (struct-copy agent-element elem [operation $2]))
                             $3)))])
 
 (agent-elements 
  [(agent-element) $1]
  [(LEFT-PAREN agent-chain RIGHT-PAREN) (list (agent-element $2 #f #f))])
 
 (agent-element 
  [(TEXT)
   (map (lambda (a)
          (agent-element (agent (agent-id (car a))) ; Agent name
                         #f
                         (if (cdr a) ; Label - this can represent our target model
                             (agent-label (cdr a))
                             #f)))
        (extract-agents $1))]
  [(VARIABLE-NAME) (list (agent-element (node-reference (agent-id $1)) #f #f))]
  [() (list (agent-element (agent (agent-id "")) #f #f))]))
```

### 3. Evaluation Logic Updates

Modify the `evaluate-llm-md` function in `src/interpreter/evaluation.rkt` to handle model targeting:

```racket
;; Process non-context (agent) messages
(define message-hashes
  (for/list ([msg (llm-md-file-messages ast)]
             #:when (not (context-message? msg)))
    (let* ([result (interpret-message msg ctx-env)]
           ;; Extract agent info and content from result
           [agent-part (if (list? result)
                           (first result)
                           result)]
           [content-part (if (and (list? result) (pair? (rest result)))
                             (second result)
                             "")]
           ;; Determine role from agent part
           [role
            (cond
              [(list? agent-part) (string-downcase (car agent-part))]
              [(symbol? agent-part) (string-downcase (symbol->string agent-part))]
              [else (string-downcase (format "~a" agent-part))])]
           
           ;; Extract target model if specified
           [target-model 
            (if (and (list? agent-part) (> (length agent-part) 1) (second agent-part))
                (second agent-part)
                #f)]
           
           ;; Process content
           [processed-content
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
               (string-join 
                (map (lambda (x)
                       (if (string? x)
                           x
                           (format "~a" x)))
                     (flatten content-part))
                " ")]
              [(string? content-part) content-part]
              [else (format "~a" content-part)])])
      
      ;; Create message hash with role, content, and target model
      (hash 'role role 
            'content processed-content
            'target-model target-model))))
```

### 4. Message Routing Updates

Modify `process-llm-md-ast` to handle per-message model targeting:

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
  
  ;; [unchanged code...]
  
  ;; Process each message with its target model if specified
  (define updated-conv (conversation-messages conv))
  (define responses '())
  
  (for ([msg updated-conv])
    (define target-model (hash-ref msg 'target-model #f))
    
    (when target-model
      ;; Look up the model URN from environment variables
      (define model-urn (lookup-variable target-model env))
      
      ;; Create a temporary conversation with just this message
      (define temp-conv 
        (make-conversation (list (hash-remove msg 'target-model)) 
                           (conversation-system-message conv)))
      
      ;; Send to the specified model
      (define response 
        (if model-urn
            (send-prompt provider temp-conv #:model model-urn)
            ;; If model not found, use default
            (send-prompt provider temp-conv #:model effective-model)))
      
      ;; Add response to list
      (set! responses (append responses (list (hash 'role "assistant" 'content response))))))
  
  ;; Combine original conversation with all responses
  (make-conversation 
    (append (conversation-messages conv) responses)
    (conversation-system-message conv)))
```

### 5. CLI Updates

Update the CLI to support the agent-chain syntax:

```racket
;; In cli.rkt, update process-llm-md to handle agent-chains
(define/contract (process-llm-md file-path
                               [output-path #f]
                               [append-to-input? #t]
                               [provider 'anthropic]
                               [model #f]
                               #:splice-content [splice-content #f]
                               #:last-messages [last-messages #f])
  (->* (path-string?)
       ((or/c #f path-string?) boolean?
                               symbol?
                               (or/c #f string?)
                               #:splice-content (or/c #f string?)
                               #:last-messages (or/c #f exact-nonnegative-integer?))
       void?)
  
  ;; [existing code...]
  
  ;; Pass agent chains to process-llm-md-ast
  (define updated-conv
    (process-llm-md-ast ast
                     provider
                     model
                     #:splice-content splice-content
                     #:last-messages last-messages))
  
  ;; [rest of the function...]
)
```

## Usage Examples

With these changes, users could interact with different models like this:

### 1. Define models in context

```
### context >>>
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
opus = "urn:llm:anthropic:claude-3-opus-20240229"
```

### 2. Default model usage

```
### user >>>
Hi Claude, can you help me summarize this article?
```

### 3. Targeted model usage

```
### user >>> opus
Hi Opus, I need a thorough analysis of this research paper.
```

## Testing Plan

1. **Unit Tests**: 
   - Add tests for parsing agent targets in headers
   - Test lookup of model URNs from environment variables
   - Test message routing to correct models

2. **Integration Tests**:
   - Test conversations with mixed model targeting
   - Test fallback to default model when target is invalid

3. **Edge Cases**:
   - Test handling of undefined model names
   - Test with empty or malformed agent chain syntax

This implementation maintains backward compatibility while providing the flexibility to route messages to different models within a single conversation.

### user >>>

