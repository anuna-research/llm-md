#lang racket

;; @title MCP Types and Structures
;; @description Defines types and structures for Model Context Protocol integration
;; @author Anuna Research
;; @version 0.1.0-alpha

(require racket/contract
         racket/match
         racket/hash
         json)

(provide (contract-out
          ;; Configuration types
          (struct mcp-server-config
                  ([name string?] [transport mcp-transport?]
                                  [command (or/c #f string?)]
                                  [args (or/c #f (listof string?))]
                                  [env (or/c #f hash?)]
                                  [url (or/c #f string?)]
                                  [enabled boolean?]))
          (struct mcp-transport ([type symbol?] [options hash?]))
          (struct mcp-config
                  ([servers (listof mcp-server-config?)] [timeout exact-positive-integer?]
                                                         [enabled boolean?]))
          ;; MCP message types
          (struct mcp-resource
                  ([uri string?] [name (or/c #f string?)]
                                 [description (or/c #f string?)]
                                 [mime-type (or/c #f string?)]))
          (struct mcp-tool
                  ([name string?] [description (or/c #f string?)] [input-schema (or/c #f jsexpr?)]))
          (struct mcp-prompt
                  ([name string?] [description (or/c #f string?)]
                                  [arguments (or/c #f (listof jsexpr?))]))
          ;; Client state
          (struct mcp-client-state ([config mcp-config?] [sessions hash?] [initialized? boolean?]))
          ;; Note: Predicates are automatically provided by struct definitions
          ;; Configuration parsing
          [parse-mcp-config (-> jsexpr? mcp-config?)]
          [parse-server-config (-> string? jsexpr? mcp-server-config?)]
          [default-mcp-config (-> mcp-config?)]
          [merge-mcp-configs (-> mcp-config? mcp-config? mcp-config?)]))

;; @struct mcp-transport
;; @description Represents an MCP transport configuration
;; @field type Transport type (stdio, websocket, sse)
;; @field options Transport-specific options
(struct mcp-transport (type options) #:transparent)

;; @struct mcp-server-config
;; @description Configuration for an MCP server connection
;; @field name Unique name for the server
;; @field transport Transport configuration
;; @field command Command to execute (for stdio transport)
;; @field args Command arguments (for stdio transport)
;; @field env Environment variables (for stdio transport)
;; @field url URL for network transports
;; @field enabled Whether this server is enabled
(struct mcp-server-config (name transport command args env url enabled) #:transparent)

;; @struct mcp-config
;; @description Main MCP configuration structure
;; @field servers List of server configurations
;; @field timeout Connection timeout in seconds
;; @field enabled Whether MCP is globally enabled
(struct mcp-config (servers timeout enabled) #:transparent)

;; @struct mcp-resource
;; @description Represents an MCP resource
;; @field uri Resource URI
;; @field name Resource name
;; @field description Resource description
;; @field mime-type MIME type of the resource
(struct mcp-resource (uri name description mime-type) #:transparent)

;; @struct mcp-tool
;; @description Represents an MCP tool
;; @field name Tool name
;; @field description Tool description
;; @field input-schema JSON schema for tool input
(struct mcp-tool (name description input-schema) #:transparent)

;; @struct mcp-prompt
;; @description Represents an MCP prompt
;; @field name Prompt name
;; @field description Prompt description
;; @field arguments List of prompt arguments
(struct mcp-prompt (name description arguments) #:transparent)

;; @struct mcp-client-state
;; @description Represents the current state of the MCP client
;; @field config MCP configuration
;; @field sessions Hash of active sessions
;; @field initialized? Whether the client is initialized
(struct mcp-client-state (config sessions initialized?) #:transparent)

;; @function default-mcp-config
;; @description Creates a default MCP configuration
;; @return [mcp-config?] Default configuration
(define/contract (default-mcp-config)
  (-> mcp-config?)
  (mcp-config '() 30 #f))

;; @function parse-transport-config
;; @description Parses transport configuration from TOML data
;; @param transport-data [jsexpr?] Transport configuration data
;; @return [mcp-transport?] Parsed transport configuration
(define (parse-transport-config transport-data)
  (define transport-type (string->symbol (hash-ref transport-data 'type "stdio")))
  (define options (hash-copy (hash-remove transport-data 'type)))
  (mcp-transport transport-type options))

;; @function parse-server-config
;; @description Parses server configuration from TOML data
;; @param name [string?] Server name
;; @param server-data [jsexpr?] Server configuration data
;; @return [mcp-server-config?] Parsed server configuration
(define (parse-server-config name server-data)
  (define transport-data (hash-ref server-data 'transport (hash 'type "stdio")))
  (define transport (parse-transport-config transport-data))

  (mcp-server-config name
                     transport
                     (hash-ref server-data 'command #f)
                     (hash-ref server-data 'args #f)
                     (hash-ref server-data 'env #f)
                     (hash-ref server-data 'url #f)
                     (hash-ref server-data 'enabled #t)))

;; @function parse-mcp-config
;; @description Parses MCP configuration from TOML data
;; @param config-data [jsexpr?] Configuration data from TOML
;; @return [mcp-config?] Parsed MCP configuration
(define/contract (parse-mcp-config config-data)
  (-> jsexpr? mcp-config?)
  (define mcp-data (hash-ref config-data 'mcp (hash)))

  (define servers-data (hash-ref mcp-data 'servers (hash)))
  (define servers
    (for/list ([(name server-data) (in-hash servers-data)])
      (parse-server-config (if (symbol? name)
                               (symbol->string name)
                               name)
                           server-data)))

  (define timeout (hash-ref mcp-data 'timeout 30))
  (define enabled (hash-ref mcp-data 'enabled #f))

  (mcp-config servers timeout enabled))

;; @function merge-mcp-configs
;; @description Merges two MCP configurations, with the second taking precedence
;; @param base [mcp-config?] Base configuration
;; @param override [mcp-config?] Override configuration
;; @return [mcp-config?] Merged configuration
(define/contract (merge-mcp-configs base override)
  (-> mcp-config? mcp-config? mcp-config?)
  (define base-servers (mcp-config-servers base))
  (define override-servers (mcp-config-servers override))

  ;; Create a hash of base servers by name
  (define base-server-hash
    (for/hash ([server base-servers])
      (values (mcp-server-config-name server) server)))

  ;; Merge servers, with override servers taking precedence
  (define merged-servers
    ;; Include all override servers
    (append override-servers
            ;; Include base servers that aren't overridden
            (filter (λ (server)
                      (not (ormap (λ (override-server)
                                    (string=? (mcp-server-config-name server)
                                              (mcp-server-config-name override-server)))
                                  override-servers)))
                    base-servers)))

  (mcp-config merged-servers
              (if (> (mcp-config-timeout override) 0)
                  (mcp-config-timeout override)
                  (mcp-config-timeout base))
              (or (mcp-config-enabled override) (mcp-config-enabled base))))

(module+ test
  (require rackunit)

  ;; Test default configuration
  (test-case "default-mcp-config"
    (define config (default-mcp-config))
    (check-true (mcp-config? config))
    (check-equal? (mcp-config-servers config) '())
    (check-equal? (mcp-config-timeout config) 30)
    (check-false (mcp-config-enabled config)))

  ;; Test transport parsing
  (test-case "parse-transport-config"
    (define stdio-config (parse-transport-config (hash 'type "stdio")))
    (check-true (mcp-transport? stdio-config))
    (check-equal? (mcp-transport-type stdio-config) 'stdio)

    (define ws-config (parse-transport-config (hash 'type "websocket" 'url "ws://example.com")))
    (check-equal? (mcp-transport-type ws-config) 'websocket)
    (check-equal? (hash-ref (mcp-transport-options ws-config) 'url) "ws://example.com"))

  ;; Test server configuration parsing
  (test-case "parse-server-config"
    (define server-data
      (hash 'command "node" 'args '("server.js") 'enabled #t 'transport (hash 'type "stdio")))
    (define config (parse-server-config "test-server" server-data))
    (check-true (mcp-server-config? config))
    (check-equal? (mcp-server-config-name config) "test-server")
    (check-equal? (mcp-server-config-command config) "node")
    (check-true (mcp-server-config-enabled config)))

  ;; Test MCP configuration parsing
  (test-case "parse-mcp-config"
    (define config-data
      (hash
       'mcp
       (hash
        'enabled
        #t
        'timeout
        60
        'servers
        (hash
         'file-server
         (hash 'command "file-server" 'args '("--port" "3000") 'transport (hash 'type "stdio"))))))
    (define config (parse-mcp-config config-data))
    (check-true (mcp-config? config))
    (check-true (mcp-config-enabled config))
    (check-equal? (mcp-config-timeout config) 60)
    (check-equal? (length (mcp-config-servers config)) 1))

  ;; Test configuration merging
  (test-case "merge-mcp-configs"
    (define base (mcp-config '() 30 #f))
    (define override (mcp-config '() 60 #t))
    (define merged (merge-mcp-configs base override))
    (check-equal? (mcp-config-timeout merged) 60)
    (check-true (mcp-config-enabled merged))))
