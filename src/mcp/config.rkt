#lang racket

;; @title MCP Configuration Integration
;; @description Integrates MCP configuration with llm-md's configuration system
;; @author Anuna Research
;; @version 0.1.0-alpha

(require racket/contract
         racket/match
         racket/hash
         racket/format
         racket/file
         racket/path
         json
         (prefix-in toml: toml)
         "../logging.rkt"
         "../interpreter/environment.rkt"
         "../interpreter/types.rkt"
         "types.rkt")

(provide ;; Configuration loading
         (contract-out [load-mcp-config-from-toml (-> jsexpr? mcp-config?)]
                       [load-mcp-config-from-environment (-> environment? mcp-config?)]
                       [load-mcp-config-from-file (-> path-string? mcp-config?)]
                       ;; Configuration merging
                       [merge-mcp-config-sources (-> mcp-config? mcp-config? mcp-config? mcp-config?)]
                       ;; Environment integration
                       [apply-mcp-config-to-environment! (-> mcp-config? environment? void?)]
                       [get-mcp-config-from-environment (-> environment? mcp-config?)]))

;; @function load-mcp-config-from-toml
;; @description Loads MCP configuration from TOML data
;; @param toml-data [jsexpr?] TOML data containing MCP configuration
;; @return [mcp-config?] Parsed MCP configuration
(define/contract (load-mcp-config-from-toml toml-data)
  (-> jsexpr? mcp-config?)
  (log-debug "Loading MCP config from TOML data")

  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Error parsing MCP config from TOML: ~a" (exn-message e))
                               (default-mcp-config))])
    (parse-mcp-config toml-data)))

;; @function load-mcp-config-from-environment
;; @description Loads MCP configuration from an llm-md environment
;; @param env [environment?] Environment to load configuration from
;; @return [mcp-config?] MCP configuration from environment variables
(define/contract (load-mcp-config-from-environment env)
  (-> environment? mcp-config?)
  (log-debug "Loading MCP config from environment")

  ;; Check for MCP configuration variables in the environment
  (define mcp-enabled (lookup-variable/default "mcp-enabled" env #f))
  (define mcp-timeout (lookup-variable/default "mcp-timeout" env 30))
  (define mcp-servers (lookup-variable/default "mcp-servers" env #f))

  (if (and mcp-enabled mcp-servers)
      (let ([servers-config (parse-servers-from-string mcp-servers)])
        (mcp-config servers-config mcp-timeout #t))
      (default-mcp-config)))

;; @function parse-servers-from-string
;; @description Parses server configuration from a string representation
;; @param servers-str [string?] String representation of servers config
;; @return [listof mcp-server-config?] List of server configurations
(define (parse-servers-from-string servers-str)
  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Error parsing MCP servers from string: ~a" (exn-message e))
                               '())])
    (if (string? servers-str)
        (let ([servers-data (string->jsexpr servers-str)])
          (if (hash? servers-data)
              (for/list ([(name server-data) (in-hash servers-data)])
                (parse-server-config (if (symbol? name)
                                         (symbol->string name)
                                         name)
                                     server-data))
              '()))
        '())))

;; @function load-mcp-config-from-file
;; @description Loads MCP configuration from a TOML file
;; @param file-path [path-string?] Path to the TOML file
;; @return [mcp-config?] MCP configuration from file
(define/contract (load-mcp-config-from-file file-path)
  (-> path-string? mcp-config?)
  (log-debug "Loading MCP config from file: ~a" file-path)

  (if (file-exists? file-path)
      (with-handlers ([exn:fail? (λ (e)
                                   (log-error "Error loading MCP config from file ~a: ~a"
                                              file-path
                                              (exn-message e))
                                   (default-mcp-config))])
        (define toml-data
          (with-input-from-file file-path (λ () (toml:parse-toml (current-input-port)))))
        (load-mcp-config-from-toml toml-data))
      (begin
        (log-debug "MCP config file not found: ~a" file-path)
        (default-mcp-config))))

;; @function merge-mcp-config-sources
;; @description Merges MCP configuration from multiple sources
;; @param global-config [mcp-config?] Global configuration (from .llmmdrc)
;; @param context-config [mcp-config?] Context configuration (from context message)
;; @param env-config [mcp-config?] Environment configuration (from variables)
;; @return [mcp-config?] Merged configuration with precedence: env > context > global
(define/contract (merge-mcp-config-sources global-config context-config env-config)
  (-> mcp-config? mcp-config? mcp-config? mcp-config?)
  (log-debug "Merging MCP configurations from multiple sources")

  ;; Merge with precedence: environment > context > global
  (define global-context-merged (merge-mcp-configs global-config context-config))
  (define final-config (merge-mcp-configs global-context-merged env-config))

  (log-info "Final MCP config: enabled=~a, servers=~a, timeout=~a"
            (mcp-config-enabled final-config)
            (length (mcp-config-servers final-config))
            (mcp-config-timeout final-config))

  final-config)

;; @function apply-mcp-config-to-environment!
;; @description Applies MCP configuration to an environment as variables
;; @param config [mcp-config?] MCP configuration to apply
;; @param env [environment?] Environment to modify
(define/contract (apply-mcp-config-to-environment! config env)
  (-> mcp-config? environment? void?)
  (log-debug "Applying MCP config to environment")

  ;; Set MCP configuration variables
  (set-variable! "mcp-enabled" (mcp-config-enabled config) env)
  (set-variable! "mcp-timeout" (mcp-config-timeout config) env)

  ;; Set server information
  (define server-names (map mcp-server-config-name (mcp-config-servers config)))
  (set-variable! "mcp-servers-list" server-names env)

  ;; Set detailed server configurations as JSON strings for access
  (define servers-json
    (jsexpr->string
     (for/hash ([server (mcp-config-servers config)])
       (values (mcp-server-config-name server)
               (hash 'transport
                     (symbol->string (mcp-transport-type (mcp-server-config-transport server)))
                     'enabled
                     (mcp-server-config-enabled server)
                     'command
                     (mcp-server-config-command server)
                     'args
                     (mcp-server-config-args server)
                     'url
                     (mcp-server-config-url server))))))

  (set-variable! "mcp-servers-config" servers-json env))

;; @function get-mcp-config-from-environment
;; @description Gets MCP configuration from environment variables
;; @param env [environment?] Environment to read from
;; @return [mcp-config?] MCP configuration
(define/contract (get-mcp-config-from-environment env)
  (-> environment? mcp-config?)
  (log-debug "Getting MCP config from environment")

  (define enabled (lookup-variable/default "mcp-enabled" env #f))
  (define timeout (lookup-variable/default "mcp-timeout" env 30))
  (define servers-config-str (lookup-variable/default "mcp-servers-config" env "{}"))

  (define servers
    (with-handlers ([exn:fail? (λ (e)
                                 (log-error "Error parsing servers config: ~a" (exn-message e))
                                 '())])
      (if (string? servers-config-str)
          (let ([servers-data (string->jsexpr servers-config-str)])
            (if (hash? servers-data)
                (for/list ([(name server-data) (in-hash servers-data)])
                  (parse-server-config (if (symbol? name)
                                           (symbol->string name)
                                           name)
                                       server-data))
                '()))
          '())))

  (mcp-config servers timeout enabled))

;; @function create-sample-mcp-config
;; @description Creates a sample MCP configuration for documentation
;; @return [hash?] Sample configuration hash
(define (create-sample-mcp-config)
  (hash
   'mcp
   (hash
    'enabled
    #t
    'timeout
    30
    'servers
    (hash 'file-server
          (hash 'transport
                (hash 'type "stdio")
                'command
                "npx"
                'args
                '("@modelcontextprotocol/server-filesystem" "/path/to/files")
                'enabled
                #t)
          'git-server
          (hash 'transport
                (hash 'type "stdio")
                'command
                "npx"
                'args
                '("@modelcontextprotocol/server-git" "--repository" "/path/to/repo")
                'enabled
                #t)
          'web-server
          (hash 'transport (hash 'type "websocket") 'url "ws://localhost:3000/mcp" 'enabled #f)))))

(module+ test
  (require rackunit)

  ;; Test TOML configuration loading
  (test-case "load-mcp-config-from-toml"
    (define sample-toml (create-sample-mcp-config))
    (define config (load-mcp-config-from-toml sample-toml))
    (check-true (mcp-config? config))
    (check-true (mcp-config-enabled config))
    (check-equal? (mcp-config-timeout config) 30)
    (check-equal? (length (mcp-config-servers config)) 3))

  ;; Test environment configuration
  (test-case "load-mcp-config-from-environment"
    (define env (make-environment))
    (set-variable! "mcp-enabled" #t env)
    (set-variable! "mcp-timeout" 60 env)
    (set-variable! "mcp-servers"
                   (jsexpr->string (hash 'test-server
                                         (hash 'command "echo" 'transport (hash 'type "stdio"))))
                   env)

    (define config (load-mcp-config-from-environment env))
    (check-true (mcp-config? config))
    (check-true (mcp-config-enabled config))
    (check-equal? (mcp-config-timeout config) 60)
    (check-equal? (length (mcp-config-servers config)) 1))

  ;; Test configuration merging
  (test-case "merge-mcp-config-sources"
    (define global (mcp-config '() 30 #f))
    (define context (mcp-config '() 60 #t))
    (define env (mcp-config '() 45 #f))

    (define merged (merge-mcp-config-sources global context env))
    (check-equal? (mcp-config-timeout merged) 45) ; env wins
    (check-true (mcp-config-enabled merged))) ; context wins over global

  ;; Test environment application
  (test-case "apply-mcp-config-to-environment!"
    (define env (make-environment))
    (define config (mcp-config '() 30 #t))

    (apply-mcp-config-to-environment! config env)

    (check-true (lookup-variable/default "mcp-enabled" env #f))
    (check-equal? (lookup-variable/default "mcp-timeout" env 0) 30)))
