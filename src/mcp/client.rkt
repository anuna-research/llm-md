#lang racket

;; @title MCP Client
;; @description Core MCP client functionality for llm-md
;; @author Anuna Research
;; @version 0.1.0-alpha

(require racket/contract
         racket/match
         racket/hash
         racket/async-channel
         racket/class
         racket/format
         racket/string
         racket/system
         racket/port
         json
         "../logging.rkt"
         "types.rkt")

(provide ;; Client management
         (contract-out [make-mcp-client (-> mcp-config? mcp-client?)]
                       [mcp-client-initialize! (-> mcp-client? void?)]
                       [mcp-client-shutdown! (-> mcp-client? void?)]
                       [mcp-client-initialized? (-> mcp-client? boolean?)]
                       ;; Server operations
                       [mcp-client-connect-server! (-> mcp-client? string? boolean?)]
                       [mcp-client-disconnect-server! (-> mcp-client? string? void?)]
                       [mcp-client-list-servers (-> mcp-client? (listof string?))]
                       ;; Resource operations
                       [mcp-client-list-resources (-> mcp-client? string? (listof mcp-resource?))]
                       [mcp-client-read-resource (-> mcp-client? string? string? jsexpr?)]
                       ;; Tool operations
                       [mcp-client-list-tools (-> mcp-client? string? (listof mcp-tool?))]
                       [mcp-client-call-tool (-> mcp-client? string? string? jsexpr? jsexpr?)]
                       ;; Prompt operations
                       [mcp-client-list-prompts (-> mcp-client? string? (listof mcp-prompt?))]
                       [mcp-client-get-prompt (-> mcp-client? string? string? jsexpr? jsexpr?)]
                       ;; Client predicate
                       [mcp-client? (-> any/c boolean?)]))

;; @class mcp-client%
;; @description Main MCP client class
(define mcp-client%
  (class object%
    (init-field config)

    (field [sessions (make-hash)]
           [initialized? #f])

    (super-new)

    ;; @method get-config
    ;; @description Gets the client configuration
    ;; @return [mcp-config?] Client configuration
    (define/public (get-config) config)

    ;; @method is-initialized?
    ;; @description Checks if the client is initialized
    ;; @return [boolean?] True if initialized
    (define/public (is-initialized?) initialized?)

    ;; @method get-sessions
    ;; @description Gets all active sessions
    ;; @return [hash?] Hash of active sessions
    (define/public (get-sessions) sessions)

    ;; @method initialize!
    ;; @description Initializes the MCP client
    (define/public (initialize!)
      (log-info "Initializing MCP client")
      (unless (mcp-config-enabled config)
        (log-debug "MCP is disabled in configuration")
        (set! initialized? #t)
        (void))

      (log-info "MCP client enabled, connecting to ~a servers" (length (mcp-config-servers config)))

      ;; Connect to all enabled servers
      (for ([server-config (mcp-config-servers config)])
        (when (mcp-server-config-enabled server-config)
          (connect-server! (mcp-server-config-name server-config))))

      (set! initialized? #t)
      (log-info "MCP client initialization complete"))

    ;; @method shutdown!
    ;; @description Shuts down the MCP client
    (define/public (shutdown!)
      (log-info "Shutting down MCP client")

      ;; Disconnect from all servers
      (for ([server-name (hash-keys sessions)])
        (disconnect-server! server-name))

      (set! initialized? #f)
      (log-info "MCP client shutdown complete"))

    ;; @method connect-server!
    ;; @description Connects to a specific MCP server
    ;; @param server-name [string?] Name of the server to connect to
    ;; @return [boolean?] True if connection successful
    (define/public (connect-server! server-name)
      (log-info "Connecting to MCP server: ~a" server-name)

      ;; Find server configuration
      (define server-config
        (findf (λ (config) (string=? (mcp-server-config-name config) server-name))
               (mcp-config-servers config)))

      (unless server-config
        (log-error "Server configuration not found: ~a" server-name)
        (error 'connect-server! "Server configuration not found: ~a" server-name))

      (unless (mcp-server-config-enabled server-config)
        (log-warning "Server is disabled: ~a" server-name)
        #f)

      (with-handlers ([exn:fail?
                       (λ (e)
                         (log-error "Failed to connect to server ~a: ~a" server-name (exn-message e))
                         #f)])
        ;; Create session based on transport type
        (define session (create-session server-config))
        (hash-set! sessions server-name session)

        ;; Initialize the session
        (send session initialize)

        (log-info "Successfully connected to MCP server: ~a" server-name)
        #t))

    ;; @method disconnect-server!
    ;; @description Disconnects from a specific MCP server
    ;; @param server-name [string?] Name of the server to disconnect from
    (define/public (disconnect-server! server-name)
      (log-info "Disconnecting from MCP server: ~a" server-name)

      (when (hash-has-key? sessions server-name)
        (define session (hash-ref sessions server-name))
        ;; In a real implementation, we would properly close the session
        (hash-remove! sessions server-name)
        (log-info "Disconnected from MCP server: ~a" server-name)))

    ;; @method list-servers
    ;; @description Lists all configured servers
    ;; @return [listof string?] List of server names
    (define/public (list-servers) (map mcp-server-config-name (mcp-config-servers config)))

    ;; @method list-resources
    ;; @description Lists resources from a specific server
    ;; @param server-name [string?] Name of the server
    ;; @return [listof mcp-resource?] List of resources
    (define/public (list-resources server-name)
      (unless (hash-has-key? sessions server-name)
        (error 'list-resources "Server not connected: ~a" server-name))

      (define session (hash-ref sessions server-name))
      (define result (send session list-resources))

      ;; Parse resources from result
      (define resources-data (hash-ref result 'resources '()))
      (for/list ([resource-data resources-data])
        (mcp-resource (hash-ref resource-data 'uri)
                      (hash-ref resource-data 'name #f)
                      (hash-ref resource-data 'description #f)
                      (hash-ref resource-data 'mimeType #f))))

    ;; @method read-resource
    ;; @description Reads a resource from a specific server
    ;; @param server-name [string?] Name of the server
    ;; @param uri [string?] URI of the resource
    ;; @return [jsexpr?] Resource content
    (define/public (read-resource server-name uri)
      (unless (hash-has-key? sessions server-name)
        (error 'read-resource "Server not connected: ~a" server-name))

      (define session (hash-ref sessions server-name))
      (send session read-resource uri))

    ;; @method list-tools
    ;; @description Lists tools from a specific server
    ;; @param server-name [string?] Name of the server
    ;; @return [listof mcp-tool?] List of tools
    (define/public (list-tools server-name)
      (unless (hash-has-key? sessions server-name)
        (error 'list-tools "Server not connected: ~a" server-name))

      (define session (hash-ref sessions server-name))
      (define result (send session list-tools))

      ;; Parse tools from result
      (define tools-data (hash-ref result 'tools '()))
      (for/list ([tool-data tools-data])
        (mcp-tool (hash-ref tool-data 'name)
                  (hash-ref tool-data 'description #f)
                  (hash-ref tool-data 'inputSchema #f))))

    ;; @method call-tool
    ;; @description Calls a tool on a specific server
    ;; @param server-name [string?] Name of the server
    ;; @param tool-name [string?] Name of the tool
    ;; @param arguments [jsexpr?] Tool arguments
    ;; @return [jsexpr?] Tool result
    (define/public (call-tool server-name tool-name arguments)
      (unless (hash-has-key? sessions server-name)
        (error 'call-tool "Server not connected: ~a" server-name))

      (define session (hash-ref sessions server-name))
      (send session call-tool tool-name arguments))

    ;; @method list-prompts
    ;; @description Lists prompts from a specific server
    ;; @param server-name [string?] Name of the server
    ;; @return [listof mcp-prompt?] List of prompts
    (define/public (list-prompts server-name)
      (unless (hash-has-key? sessions server-name)
        (error 'list-prompts "Server not connected: ~a" server-name))

      (define session (hash-ref sessions server-name))
      (define result (send session list-prompts))

      ;; Parse prompts from result
      (define prompts-data (hash-ref result 'prompts '()))
      (for/list ([prompt-data prompts-data])
        (mcp-prompt (hash-ref prompt-data 'name)
                    (hash-ref prompt-data 'description #f)
                    (hash-ref prompt-data 'arguments #f))))

    ;; @method get-prompt
    ;; @description Gets a prompt from a specific server
    ;; @param server-name [string?] Name of the server
    ;; @param prompt-name [string?] Name of the prompt
    ;; @param arguments [jsexpr?] Prompt arguments
    ;; @return [jsexpr?] Prompt result
    (define/public (get-prompt server-name prompt-name arguments)
      (unless (hash-has-key? sessions server-name)
        (error 'get-prompt "Server not connected: ~a" server-name))

      (define session (hash-ref sessions server-name))
      (send session get-prompt prompt-name arguments))

    ;; @method create-session
    ;; @description Creates a session for a server configuration
    ;; @param server-config [mcp-server-config?] Server configuration
    ;; @return [any/c] Session object (type depends on transport)
    (define/private (create-session server-config)
      (define transport (mcp-server-config-transport server-config))
      (define transport-type (mcp-transport-type transport))

      (match transport-type
        ['stdio (create-stdio-session server-config)]
        ['websocket (create-websocket-session server-config)]
        ['sse (create-sse-session server-config)]
        [else (error 'create-session "Unsupported transport type: ~a" transport-type)]))

    ;; @method create-stdio-session
    ;; @description Creates a stdio session
    ;; @param server-config [mcp-server-config?] Server configuration
    ;; @return [any/c] Stdio session object
    (define/private (create-stdio-session server-config)
      (log-debug "Creating stdio session for: ~a" (mcp-server-config-name server-config))

      ;; For now, return a mock session object
      ;; In a real implementation, this would create a proper stdio transport
      (new stdio-mock-session%
           [server-name (mcp-server-config-name server-config)]
           [command (mcp-server-config-command server-config)]
           [args (mcp-server-config-args server-config)]))

    ;; @method create-websocket-session
    ;; @description Creates a websocket session
    ;; @param server-config [mcp-server-config?] Server configuration
    ;; @return [any/c] WebSocket session object
    (define/private (create-websocket-session server-config)
      (log-debug "Creating websocket session for: ~a" (mcp-server-config-name server-config))

      ;; For now, return a mock session object
      (new websocket-mock-session%
           [server-name (mcp-server-config-name server-config)]
           [url (mcp-server-config-url server-config)]))

    ;; @method create-sse-session
    ;; @description Creates an SSE session
    ;; @param server-config [mcp-server-config?] Server configuration
    ;; @return [any/c] SSE session object
    (define/private (create-sse-session server-config)
      (log-debug "Creating SSE session for: ~a" (mcp-server-config-name server-config))

      ;; For now, return a mock session object
      (new sse-mock-session%
           [server-name (mcp-server-config-name server-config)]
           [url (mcp-server-config-url server-config)]))))

;; Mock session classes for testing
;; In a real implementation, these would be replaced with actual transport implementations

(define stdio-mock-session%
  (class object%
    (init-field server-name command args)
    (super-new)

    (define/public (initialize) (log-debug "Mock stdio session initialized for: ~a" server-name))

    (define/public (list-resources) (hash 'resources '()))

    (define/public (read-resource uri) (hash 'contents '() 'uri uri))

    (define/public (list-tools) (hash 'tools '()))

    (define/public (call-tool name arguments) (hash 'content '() 'isError #f))

    (define/public (list-prompts) (hash 'prompts '()))

    (define/public (get-prompt name arguments) (hash 'messages '() 'description ""))))

(define websocket-mock-session%
  (class object%
    (init-field server-name url)
    (super-new)

    (define/public (initialize) (log-debug "Mock websocket session initialized for: ~a" server-name))

    (define/public (list-resources) (hash 'resources '()))
    (define/public (read-resource uri) (hash 'contents '() 'uri uri))
    (define/public (list-tools) (hash 'tools '()))
    (define/public (call-tool name arguments) (hash 'content '() 'isError #f))
    (define/public (list-prompts) (hash 'prompts '()))
    (define/public (get-prompt name arguments) (hash 'messages '() 'description ""))))

(define sse-mock-session%
  (class object%
    (init-field server-name url)
    (super-new)

    (define/public (initialize) (log-debug "Mock SSE session initialized for: ~a" server-name))

    (define/public (list-resources) (hash 'resources '()))
    (define/public (read-resource uri) (hash 'contents '() 'uri uri))
    (define/public (list-tools) (hash 'tools '()))
    (define/public (call-tool name arguments) (hash 'content '() 'isError #f))
    (define/public (list-prompts) (hash 'prompts '()))
    (define/public (get-prompt name arguments) (hash 'messages '() 'description ""))))

;; @function mcp-client?
;; @description Predicate for MCP client objects
;; @param obj [any/c] Object to test
;; @return [boolean?] True if object is an MCP client
(define/contract (mcp-client? obj)
  (-> any/c boolean?)
  (is-a? obj mcp-client%))

;; @function make-mcp-client
;; @description Creates a new MCP client
;; @param config [mcp-config?] MCP configuration
;; @return [mcp-client?] New MCP client
(define/contract (make-mcp-client config)
  (-> mcp-config? mcp-client?)
  (new mcp-client% [config config]))

;; Client interface functions
(define/contract (mcp-client-initialize! client)
  (-> mcp-client? void?)
  (send client initialize!))

(define/contract (mcp-client-shutdown! client)
  (-> mcp-client? void?)
  (send client shutdown!))

(define/contract (mcp-client-initialized? client)
  (-> mcp-client? boolean?)
  (send client is-initialized?))

(define/contract (mcp-client-connect-server! client server-name)
  (-> mcp-client? string? boolean?)
  (send client connect-server! server-name))

(define/contract (mcp-client-disconnect-server! client server-name)
  (-> mcp-client? string? void?)
  (send client disconnect-server! server-name))

(define/contract (mcp-client-list-servers client)
  (-> mcp-client? (listof string?))
  (send client list-servers))

(define/contract (mcp-client-list-resources client server-name)
  (-> mcp-client? string? (listof mcp-resource?))
  (send client list-resources server-name))

(define/contract (mcp-client-read-resource client server-name uri)
  (-> mcp-client? string? string? jsexpr?)
  (send client read-resource server-name uri))

(define/contract (mcp-client-list-tools client server-name)
  (-> mcp-client? string? (listof mcp-tool?))
  (send client list-tools server-name))

(define/contract (mcp-client-call-tool client server-name tool-name arguments)
  (-> mcp-client? string? string? jsexpr? jsexpr?)
  (send client call-tool server-name tool-name arguments))

(define/contract (mcp-client-list-prompts client server-name)
  (-> mcp-client? string? (listof mcp-prompt?))
  (send client list-prompts server-name))

(define/contract (mcp-client-get-prompt client server-name prompt-name arguments)
  (-> mcp-client? string? string? jsexpr? jsexpr?)
  (send client get-prompt server-name prompt-name arguments))

(module+ test
  (require rackunit)

  ;; Test client creation
  (test-case "make-mcp-client"
    (define config (default-mcp-config))
    (define client (make-mcp-client config))
    (check-true (mcp-client? client))
    (check-false (mcp-client-initialized? client)))

  ;; Test client initialization
  (test-case "mcp-client-initialize!"
    (define config (default-mcp-config))
    (define client (make-mcp-client config))
    (mcp-client-initialize! client)
    (check-true (mcp-client-initialized? client)))

  ;; Test server listing
  (test-case "mcp-client-list-servers"
    (define server-config
      (mcp-server-config "test" (mcp-transport 'stdio (hash)) "echo" '() #f #f #t))
    (define config (mcp-config (list server-config) 30 #t))
    (define client (make-mcp-client config))
    (check-equal? (mcp-client-list-servers client) '("test"))))
