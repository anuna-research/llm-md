#lang racket

;; @title MCP Integration Module
;; @description Main module for Model Context Protocol integration with llm-md
;; @author Anuna Research
;; @version 0.1.0-alpha

(require racket/contract
         json
         "../logging.rkt"
         "types.rkt"
         "client.rkt"
         "config.rkt"
         "commands.rkt")

(provide ;; Re-export core types
         (contract-out (struct mcp-config
                               ([servers (listof mcp-server-config?)] [timeout
                                                                       exact-positive-integer?]
                                                                      [enabled boolean?]))
                       (struct mcp-server-config
                               ([name string?] [transport mcp-transport?]
                                               [command (or/c #f string?)]
                                               [args (or/c #f (listof string?))]
                                               [env (or/c #f hash?)]
                                               [url (or/c #f string?)]
                                               [enabled boolean?]))
                       (struct mcp-transport ([type symbol?] [options hash?]))
                       ;; Configuration functions
                       [default-mcp-config (-> mcp-config?)]
                       [parse-mcp-config (-> jsexpr? mcp-config?)]
                       [load-mcp-config-from-toml (-> jsexpr? mcp-config?)]
                       [load-mcp-config-from-environment (-> environment? mcp-config?)]
                       [merge-mcp-config-sources (-> mcp-config? mcp-config? mcp-config? mcp-config?)]
                       [apply-mcp-config-to-environment! (-> mcp-config? environment? void?)]
                       ;; Client functions
                       [make-mcp-client (-> mcp-config? mcp-client?)]
                       [mcp-client? (-> any/c boolean?)]
                       [mcp-client-initialize! (-> mcp-client? void?)]
                       [mcp-client-shutdown! (-> mcp-client? void?)]
                       ;; Command functions
                       [is-mcp-command? (-> string? boolean?)]
                       [handle-mcp-shell-command (-> shell-command? boolean? environment? string?)]
                       [ensure-mcp-client! (-> environment? void?)]
                       [get-mcp-client (-> environment? (or/c mcp-client? #f))]
                       [shutdown-mcp-client! (-> environment? void?)]
                       ;; Utility functions
                       [mcp-enabled? (-> environment? boolean?)]
                       [create-sample-mcp-configuration (-> string?)]))

;; Re-export environment type from interpreter
(require "../interpreter/environment.rkt")
(require "../interpreter/types.rkt")
(require "../parser/ast.rkt") ; For shell-command?

;; @function mcp-enabled?
;; @description Checks if MCP is enabled in the given environment
;; @param env [environment?] Environment to check
;; @return [boolean?] True if MCP is enabled
(define/contract (mcp-enabled? env)
  (-> environment? boolean?)
  (define mcp-config (load-mcp-config-from-environment env))
  (mcp-config-enabled mcp-config))

;; @function create-sample-mcp-configuration
;; @description Creates a sample MCP configuration in TOML format
;; @return [string?] Sample configuration as TOML string
(define/contract (create-sample-mcp-configuration)
  (-> string?)
  (string-append
   "# MCP (Model Context Protocol) Configuration\n"
   "[mcp]\n"
   "enabled = true\n"
   "timeout = 30\n"
   "\n"
   "# File system server\n"
   "[mcp.servers.file-server]\n"
   "enabled = true\n"
   "command = \"npx\"\n"
   "args = [\"@modelcontextprotocol/server-filesystem\", \"/path/to/files\"]\n"
   "\n"
   "[mcp.servers.file-server.transport]\n"
   "type = \"stdio\"\n"
   "\n"
   "# Git repository server\n"
   "[mcp.servers.git-server]\n"
   "enabled = true\n"
   "command = \"npx\"\n"
   "args = [\"@modelcontextprotocol/server-git\", \"--repository\", \"/path/to/repo\"]\n"
   "\n"
   "[mcp.servers.git-server.transport]\n"
   "type = \"stdio\"\n"
   "\n"
   "# Web server (disabled by default)\n"
   "[mcp.servers.web-server]\n"
   "enabled = false\n"
   "url = \"ws://localhost:3000/mcp\"\n"
   "\n"
   "[mcp.servers.web-server.transport]\n"
   "type = \"websocket\"\n"))

;; Initialize logging for MCP
(log-info "MCP module loaded")

(module+ test
  (require rackunit)
  (require "../interpreter/environment.rkt")

  ;; Test MCP enablement check
  (test-case "mcp-enabled?"
    (define env (make-environment))
    (check-false (mcp-enabled? env))

    ;; MCP needs both enabled and servers config to be considered enabled
    (set-variable! "mcp-enabled" #t env)
    (set-variable! "mcp-servers"
                   (jsexpr->string (hash 'test-server
                                         (hash 'command "echo" 'transport (hash 'type "stdio"))))
                   env)
    (check-true (mcp-enabled? env)))

  ;; Test sample configuration generation
  (test-case "create-sample-mcp-configuration"
    (define config-str (create-sample-mcp-configuration))
    (check-true (string-contains? config-str "[mcp]"))
    (check-true (string-contains? config-str "file-server"))
    (check-true (string-contains? config-str "git-server")))

  ;; Test integration with existing types
  (test-case "type-integration"
    (define config (default-mcp-config))
    (check-true (mcp-config? config))
    (check-false (mcp-config-enabled config))

    (define client (make-mcp-client config))
    (check-true (mcp-client? client))))
