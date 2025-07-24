
# MCP Integration for llm-md

I'll implement support for the Model Context Protocol (MCP) in llm-md, allowing users to connect to any MCP-compatible server.

## Implementation Plan

1. Create a new `mcp.rkt` module for MCP client functionality
2. Add MCP provider configuration to the providers system
3. Update the CLI to accept MCP-specific options
4. Enhance context evaluation to handle MCP-specific settings


## 1. First, I'll create `src/llms/mcp.rkt`:

```racket
#lang racket

;; @title MCP (Model Context Protocol) Client
;; @description Implements the Model Context Protocol for standardized LLM communication
;; @author Anuna Research
;; @version 0.1.0

(require racket/contract
         racket/match
         racket/string
         racket/port
         racket/hash
         json
         net/url
         net/http-client
         "../logging.rkt"
         "types.rkt"
         "utils.rkt")

(provide (contract-out 
          [mcp-request (-> string? hash? (or/c string? #f) hash?)]
          [mcp-format-messages (-> (listof hash?) string? string? hash?)]
          [mcp-parse-response (-> hash? string?)]
          [mcp-get-models (-> string? (listof string?))]
          [mcp-get-server-info (-> string? hash?)]))

;; MCP API version supported by this client
(define mcp-api-version "2025-03-26")

;; @function mcp-request
;; @description Sends a request to an MCP server
;; @param endpoint [string?] The MCP server endpoint URL
;; @param payload [hash?] The MCP request payload
;; @param api-key [or/c string? #f] Optional API key for authentication
;; @return [hash?] The server response
(define/contract (mcp-request endpoint payload api-key)
  (-> string? hash? (or/c string? #f) hash?)
  
  (log-debug "Sending MCP request to: ~a" endpoint)
  (log-debug "MCP payload: ~a" payload)
  
  (define headers 
    (append 
     (list "Content-Type: application/json"
           (format "MCP-Version: ~a" mcp-api-version))
     (if api-key
         (list (format "Authorization: Bearer ~a" api-key))
         '())))
  
  (define endpoint-url (string->url endpoint))
  (define host (url-host endpoint-url))
  (define path-string
    (string-join (map path/param-path (url-path endpoint-url)) "/" #:before-first "/"))
  
  (define request-body (jsexpr->string payload))
  
  (define-values (status headers-list in)
    (http-sendrecv host
                   path-string
                   #:ssl? #t
                   #:method "POST"
                   #:headers headers
                   #:data request-body))
  
  (define response-body (port->string in))
  
  (log-debug "MCP response status: ~a" status)
  
  (if (< (string->number (substring status 0 3)) 400)
      (string->jsexpr response-body)
      (raise-user-error 'mcp-request "MCP request failed (~a): ~a" status response-body)))

;; @function mcp-format-messages
;; @description Formats messages for MCP protocol
;; @param messages [listof hash?] List of message hashes with role and content
;; @param system-message [string?] System prompt for the conversation
;; @param model [string?] Model ID or reference
;; @return [hash?] MCP formatted request
(define/contract (mcp-format-messages messages system-message model)
  (-> (listof hash?) string? string? hash?)
  
  (define formatted-messages
    (cons 
     (hash 'role "system" 'content system-message)
     (for/list ([msg messages])
       ;; Convert content based on type for multimodal support
       (define content (hash-ref msg 'content))
       (define role (hash-ref msg 'role))
       
       (hash 'role role
             'content (if (list? content)
                          ;; Format multimodal content for MCP
                          (for/list ([item content])
                            (cond
                              ;; Handle SXML image format
                              [(and (list? item) (eq? (car item) 'image))
                               (let* ([attrs (cadr item)]
                                      [url (cadr (assoc 'url attrs))]
                                      [alt (or (cadr (assoc 'alt attrs #f)) "Image")])
                                 (hash 'type "image" 'source (hash 'type "url" 'url url)))]
                              
                              ;; Handle string content
                              [(string? item)
                               (hash 'type "text" 'text item)]
                              
                              ;; Pass through other content
                              [else item]))
                          ;; Simple text content
                          content)))))
  
  (hash 'model model
        'messages formatted-messages
        'stream #f
        'max_tokens 4096))

;; @function mcp-parse-response
;; @description Parses a response from an MCP server
;; @param response [hash?] The MCP response
;; @return [string?] The extracted text response
(define/contract (mcp-parse-response response)
  (-> hash? string?)
  
  (cond
    ;; Standard MCP format
    [(hash-has-key? response 'content)
     (define content (hash-ref response 'content))
     (cond
       [(string? content) content]
       [(hash? content) (hash-ref content 'text "")]
       [(list? content)
        (string-join 
         (for/list ([part content]
                    #:when (and (hash? part) 
                                (hash-has-key? part 'type)
                                (equal? (hash-ref part 'type) "text")))
           (hash-ref part 'text ""))
         "\n")]
       [else ""])]
    
    ;; Legacy or custom format
    [(hash-has-key? response 'message)
     (define message (hash-ref response 'message))
     (cond
       [(string? message) message]
       [(hash? message) (hash-ref message 'content "")]
       [else ""])]
    
    ;; Fallback
    [else (format "~a" response)]))

;; @function mcp-get-models
;; @description Gets available models from an MCP server
;; @param endpoint [string?] The MCP server endpoint URL
;; @return [listof string?] List of available model IDs
(define/contract (mcp-get-models endpoint)
  (-> string? (listof string?))
  
  (define models-endpoint 
    (string-append 
     (string-trim-right endpoint "/")
     "/models"))
  
  (define models-url (string->url models-endpoint))
  (define host (url-host models-url))
  (define path-string
    (string-join (map path/param-path (url-path models-url)) "/" #:before-first "/"))
  
  (with-handlers ([exn:fail? 
                   (λ (e) 
                     (log-error "Failed to get MCP models: ~a" (exn-message e))
                     '())])
    (define-values (status headers in)
      (http-sendrecv host
                     path-string
                     #:ssl? #t
                     #:method "GET"
                     #:headers (list (format "MCP-Version: ~a" mcp-api-version))))
    
    (define response-body (port->string in))
    (define response-data (string->jsexpr response-body))
    
    (if (hash-has-key? response-data 'models)
        (map (λ (model-obj) (hash-ref model-obj 'id))
             (hash-ref response-data 'models))
        '())))

;; @function mcp-get-server-info
;; @description Gets server information from an MCP server
;; @param endpoint [string?] The MCP server endpoint URL
;; @return [hash?] Server information
(define/contract (mcp-get-server-info endpoint)
  (-> string? hash?)
  
  (define info-endpoint 
    (string-append 
     (string-trim-right endpoint "/")
     "/server-info"))
  
  (define info-url (string->url info-endpoint))
  (define host (url-host info-url))
  (define path-string
    (string-join (map path/param-path (url-path info-url)) "/" #:before-first "/"))
  
  (with-handlers ([exn:fail? 
                   (λ (e) 
                     (log-error "Failed to get MCP server info: ~a" (exn-message e))
                     (hash))])
    (define-values (status headers in)
      (http-sendrecv host
                     path-string
                     #:ssl? #t
                     #:method "GET"
                     #:headers (list (format "MCP-Version: ~a" mcp-api-version))))
    
    (define response-body (port->string in))
    (string->jsexpr response-body)))

(module+ test
  (require rackunit)
  
  (test-case "MCP Message Formatting"
    (define messages (list (hash 'role "user" 'content "Hello")))
    (define system "You are a helpful assistant.")
    (define model "test-model")
    
    (define formatted (mcp-format-messages messages system model))
    
    (check-equal? (hash-ref formatted 'model) "test-model")
    (check-equal? (length (hash-ref formatted 'messages)) 2) ; system + user
    (check-equal? (hash-ref (car (hash-ref formatted 'messages)) 'role) "system"))
  
  (test-case "MCP Response Parsing"
    (define simple-response (hash 'content "Hello, world!"))
    (check-equal? (mcp-parse-response simple-response) "Hello, world!")
    
    (define complex-response 
      (hash 'content 
            (list (hash 'type "text" 'text "Part 1")
                  (hash 'type "text" 'text "Part 2"))))
    (check-equal? (mcp-parse-response complex-response) "Part 1\nPart 2")))
```

## 2. Add MCP to the provider-configs hash in `src/llms/providers.rkt`:

```racket
;; Add to the provider-configs hash:

'mcp
(provider-config
 ;; We'll set the endpoint at runtime from context or CLI args
 "https://mcp.example.org/v1/chat"
 "MCP_API_KEY"
 ;; Headers function
 (λ (api-key)
   (list "Content-Type: application/json"
         (format "MCP-Version: 2025-03-26")
         (format "Authorization: Bearer ~a" api-key)))
 ;; Request formatting function
 (λ (messages system-message model)
   (mcp-format-messages messages system-message model))
 ;; Response parsing function
 (λ (response) (mcp-parse-response response))
 ;; Supported types
 '(text-to-text image-to-text multimodal)
 ;; API version
 "2025-03-26"
 ;; Rate limits - defaults, will be updated from server-info
 (provider-rate-limits 5000 300000 100)
 ;; Streaming support
 #t
 ;; Token counter
 (λ (text) (* (string-length text) 4))
 ;; Features
 '(streaming vision))
```

## 3. Update the CLI in `cli.rkt`:

```racket
;; Add these new imports at the top of cli.rkt
(require "./src/llms/mcp.rkt")

;; Add these new state variables after the other state variables
(define mcp-server #f)
(define mcp-list-models? #f)

;; Add these new command-line options in the process-args function:
[(or (equal? arg "--mcp-server") (equal? arg "--mcp"))
 (when (null? rest)
   (error 'llm-md "Missing value for ~a option" arg))
 (set! mcp-server (car rest))
 (set! provider 'mcp) ; Automatically set provider to MCP when server specified
 (loop (cdr rest))]

[(equal? arg "--mcp-api-key")
 (when (null? rest)
   (error 'llm-md "Missing value for ~a option" arg))
 (putenv "MCP_API_KEY" (car rest))
 (loop (cdr rest))]

[(equal? arg "--mcp-list-models")
 (set! mcp-list-models? #t)
 (loop rest)]

;; And add this in the main execution code after command parsing:
(when mcp-list-models?
  (if mcp-server
      (begin
        (printf "Available models on MCP server ~a:\n" mcp-server)
        (for ([model (mcp-get-models mcp-server)])
          (printf "  ~a\n" model))
        (exit 0))
      (begin
        (log-error "Error: --mcp-server must be specified when using --mcp-list-models")
        (exit 1))))

;; Also add this modification to handle MCP server endpoint when MCP is selected:
(when (and (eq? provider 'mcp) mcp-server)
  ;; Update the provider config with the specified MCP server
  (define original-config (get-provider-config 'mcp))
  (define updated-config
    (struct-copy provider-config original-config
                [endpoint mcp-server]))
  (hash-set! provider-configs 'mcp updated-config))
```

## 4. Enhance `src/interpreter/evaluation.rkt`:

```racket
;; Add to the context extraction code in evaluate-llm-md function:

;; Extract MCP server if specified
(define mcp-server (get-hash-value (context-message-toml-data context-msg) "mcp-server" #f))
(when (and mcp-server (string? mcp-server) (not (string=? mcp-server "")))
  (log-info "Using MCP server: ~a" mcp-server)
  ;; Update the provider config with the specified MCP server
  (define original-config (get-provider-config 'mcp))
  (define updated-config
    (struct-copy provider-config original-config
                [endpoint mcp-server]))
  (hash-set! provider-configs 'mcp updated-config)
  
  ;; If no model is explicitly provided, set the provider to MCP
  (when (not (get-hash-value (context-message-toml-data context-msg) "model" #f))
    (set-variable! "llm-provider" "mcp" ctx-env)))
```

## 5. Update the help text in `cli.rkt`:

```racket
;; Add these lines to the show-usage function

(displayln "MCP (Model Context Protocol) Options:")
(displayln "  --mcp-server URL       Specify MCP server URL")
(displayln "  --mcp-api-key KEY      Set MCP API key (alternative to environment variable)")
(displayln "  --mcp-list-models      List available models on the MCP server and exit")
(displayln "")
(displayln "Examples:")
(displayln "  llm-md file.md --mcp-server https://mcp.example.org")
(displayln "  llm-md create --mcp-server https://mcp.example.org --mcp-list-models")
```

## User Documentation

Here's how users can utilize the MCP functionality:

### Command Line Usage

```bash
# Use an MCP server
llm-md file.md --mcp-server https://mcp.example.org

# List available models on an MCP server
llm-md --mcp-server https://mcp.example.org --mcp-list-models

# Specify an MCP API key
llm-md file.md --mcp-server https://mcp.example.org --mcp-api-key your-api-key
```

### Context Block Usage

Users can also configure MCP in their llm-md files directly:

```markdown
### context >>>
system = "You are a helpful assistant specialized in explaining concepts."
mcp-server = "https://mcp.example.org"
# When mcp-server is specified and no explicit model is given, provider defaults to MCP

### user >>>
What is the Model Context Protocol?
```

This implementation provides a seamless way to integrate MCP servers with llm-md, following the same patterns as other providers while maintaining compatibility with the existing codebase.
