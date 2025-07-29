#lang racket

;; @title MCP Commands Integration
;; @description Integrates MCP functionality with llm-md's command system
;; @author Anuna Research
;; @version 0.1.0-alpha

(require racket/contract
         racket/match
         racket/hash
         racket/format
         racket/string
         racket/list
         json
         "../logging.rkt"
         "../parser/ast.rkt"
         "../interpreter/environment.rkt"
         "../interpreter/types.rkt"
         "../interpreter/utils.rkt"
         "types.rkt"
         "client.rkt"
         "config.rkt")

;; MCP command interpretation
(provide (contract-out [interpret-mcp-command (-> string? string? boolean? environment? string?)]
                       [is-mcp-command? (-> string? boolean?)]
                       ;; MCP shell command support
                       [handle-mcp-shell-command (-> shell-command? boolean? environment? string?)]
                       ;; Client management
                       [ensure-mcp-client! (-> environment? void?)]
                       [get-mcp-client (-> environment? (or/c mcp-client? #f))]
                       [shutdown-mcp-client! (-> environment? void?)]
                       ;; Command parsers
                       [parse-mcp-command (-> string? (values string? jsexpr?))]
                       [format-mcp-result (-> jsexpr? string?)]))

;; Global MCP client state
(define current-mcp-client (make-parameter #f))

;; @function is-mcp-command?
;; @description Checks if a shell command is an MCP command
;; @param shell [string?] Shell identifier
;; @return [boolean?] True if it's an MCP command (starts with @)
(define/contract (is-mcp-command? shell)
  (-> string? boolean?)
  (and (string? shell) (> (string-length shell) 1) (string-prefix? shell "@")))

;; @function get-mcp-server-name
;; @description Extracts the MCP server name from a shell identifier
;; @param shell [string?] Shell identifier (e.g., "@file-server")
;; @return [string?] Server name (e.g., "file-server")
(define (get-mcp-server-name shell)
  (if (is-mcp-command? shell)
      (substring shell 1)
      shell))

;; @function handle-mcp-shell-command
;; @description Handles MCP shell commands in the llm-md interpreter
;; @param cmd [shell-command?] Shell command to process
;; @param force? [boolean?] Whether the command is forced (!!)
;; @param env [environment?] Current environment
;; @return [string?] Command result
(define/contract (handle-mcp-shell-command cmd force? env)
  (-> shell-command? boolean? environment? string?)
  (match-define (shell-command shell command) cmd)

  (unless (is-mcp-command? shell)
    (error 'handle-mcp-shell-command "Not an MCP command: ~a" shell))

  (define server-name (get-mcp-server-name shell))

  (log-debug "Handling MCP command: server=~a, command=~a, force=~a" server-name command force?)

  ;; Ensure MCP client is initialized
  (ensure-mcp-client! env)

  (define client (get-mcp-client env))
  (unless client
    (error 'handle-mcp-shell-command "MCP client not available"))

  (unless (mcp-client-initialized? client)
    (error 'handle-mcp-shell-command "MCP client not initialized"))

  ;; Execute the MCP command
  (interpret-mcp-command server-name command force? env))

;; @function interpret-mcp-command
;; @description Interprets and executes an MCP command
;; @param server-name [string?] Name of the MCP server
;; @param command [string?] Command to execute
;; @param force? [boolean?] Whether execution is forced
;; @param env [environment?] Current environment
;; @return [string?] Command result
(define/contract (interpret-mcp-command server-name command force? env)
  (-> string? string? boolean? environment? string?)
  (log-debug "Interpreting MCP command: ~a $ ~a" server-name command)

  (define client (get-mcp-client env))
  (unless client
    (error 'interpret-mcp-command "MCP client not available"))

  ;; Check if server is available
  (define available-servers (mcp-client-list-servers client))
  (unless (member server-name available-servers)
    (error 'interpret-mcp-command "MCP server not available: ~a" server-name))

  ;; Parse the command
  (define-values (operation args) (parse-mcp-command command))

  (log-debug "Parsed MCP command: operation=~a, args=~a" operation args)

  ;; Execute based on operation type
  (define result
    (with-handlers ([exn:fail? (λ (e)
                                 (log-error "MCP command failed: ~a" (exn-message e))
                                 (hash 'error (exn-message e)))])
      (match operation
        ["list-resources" (execute-list-resources client server-name)]
        ["read-resource" (execute-read-resource client server-name args)]
        ["list-tools" (execute-list-tools client server-name)]
        ["call-tool" (execute-call-tool client server-name args)]
        ["list-prompts" (execute-list-prompts client server-name)]
        ["get-prompt" (execute-get-prompt client server-name args)]
        [else (hash 'error (format "Unknown MCP operation: ~a" operation))])))

  ;; Format and return result
  (format-mcp-result result))

;; @function execute-list-resources
;; @description Executes a list-resources operation
;; @param client [mcp-client?] MCP client
;; @param server-name [string?] Server name
;; @return [jsexpr?] Resources list
(define (execute-list-resources client server-name)
  (define resources (mcp-client-list-resources client server-name))
  (hash 'resources
        (for/list ([resource resources])
          (hash 'uri
                (mcp-resource-uri resource)
                'name
                (mcp-resource-name resource)
                'description
                (mcp-resource-description resource)
                'mimeType
                (mcp-resource-mime-type resource)))))

;; @function execute-read-resource
;; @description Executes a read-resource operation
;; @param client [mcp-client?] MCP client
;; @param server-name [string?] Server name
;; @param args [jsexpr?] Command arguments
;; @return [jsexpr?] Resource content
(define (execute-read-resource client server-name args)
  (define uri
    (cond
      [(string? args) args]
      [(hash? args) (hash-ref args 'uri)]
      [(list? args) (first args)]
      [else (error 'execute-read-resource "Invalid URI argument: ~a" args)]))

  (mcp-client-read-resource client server-name uri))

;; @function execute-list-tools
;; @description Executes a list-tools operation
;; @param client [mcp-client?] MCP client
;; @param server-name [string?] Server name
;; @return [jsexpr?] Tools list
(define (execute-list-tools client server-name)
  (define tools (mcp-client-list-tools client server-name))
  (hash 'tools
        (for/list ([tool tools])
          (hash 'name
                (mcp-tool-name tool)
                'description
                (mcp-tool-description tool)
                'inputSchema
                (mcp-tool-input-schema tool)))))

;; @function execute-call-tool
;; @description Executes a call-tool operation
;; @param client [mcp-client?] MCP client
;; @param server-name [string?] Server name
;; @param args [jsexpr?] Command arguments
;; @return [jsexpr?] Tool result
(define (execute-call-tool client server-name args)
  (define tool-name
    (cond
      [(string? args) args]
      [(hash? args) (hash-ref args 'name)]
      [(list? args) (first args)]
      [else (error 'execute-call-tool "Invalid tool name argument: ~a" args)]))

  (define tool-args
    (cond
      [(hash? args) (hash-ref args 'arguments (hash))]
      [(list? args)
       (if (> (length args) 1)
           (second args)
           (hash))]
      [else (hash)]))

  (mcp-client-call-tool client server-name tool-name tool-args))

;; @function execute-list-prompts
;; @description Executes a list-prompts operation
;; @param client [mcp-client?] MCP client
;; @param server-name [string?] Server name
;; @return [jsexpr?] Prompts list
(define (execute-list-prompts client server-name)
  (define prompts (mcp-client-list-prompts client server-name))
  (hash 'prompts
        (for/list ([prompt prompts])
          (hash 'name
                (mcp-prompt-name prompt)
                'description
                (mcp-prompt-description prompt)
                'arguments
                (mcp-prompt-arguments prompt)))))

;; @function execute-get-prompt
;; @description Executes a get-prompt operation
;; @param client [mcp-client?] MCP client
;; @param server-name [string?] Server name
;; @param args [jsexpr?] Command arguments
;; @return [jsexpr?] Prompt result
(define (execute-get-prompt client server-name args)
  (define prompt-name
    (cond
      [(string? args) args]
      [(hash? args) (hash-ref args 'name)]
      [(list? args) (first args)]
      [else (error 'execute-get-prompt "Invalid prompt name argument: ~a" args)]))

  (define prompt-args
    (cond
      [(hash? args) (hash-ref args 'arguments (hash))]
      [(list? args)
       (if (> (length args) 1)
           (second args)
           (hash))]
      [else (hash)]))

  (mcp-client-get-prompt client server-name prompt-name prompt-args))

;; @function parse-mcp-command
;; @description Parses an MCP command string into operation and arguments
;; @param command [string?] Command string to parse
;; @return [values string? jsexpr?] Operation name and arguments
(define/contract (parse-mcp-command command)
  (-> string? (values string? jsexpr?))
  (define trimmed (string-trim command))
  (define parts (string-split trimmed))

  (if (empty? parts)
      (values "list-resources" (hash))
      (let ([operation (first parts)]
            [args (rest parts)])
        (values operation
                (cond
                  [(empty? args) (hash)]
                  [(= (length args) 1) (first args)]
                  [else args])))))

;; @function format-mcp-result
;; @description Formats MCP command results for display
;; @param result [jsexpr?] Result data from MCP operation
;; @return [string?] Formatted result string
(define/contract (format-mcp-result result)
  (-> jsexpr? string?)
  (cond
    [(hash-has-key? result 'error) (format "MCP Error: ~a" (hash-ref result 'error))]

    [(hash-has-key? result 'resources)
     (define resources (hash-ref result 'resources))
     (if (empty? resources)
         "No resources available"
         (string-join
          (for/list ([resource resources])
            (format "- ~a (~a)" (hash-ref resource 'uri) (or (hash-ref resource 'name) "Unnamed")))
          "\n"))]

    [(hash-has-key? result 'tools)
     (define tools (hash-ref result 'tools))
     (if (empty? tools)
         "No tools available"
         (string-join (for/list ([tool tools])
                        (format "- ~a: ~a"
                                (hash-ref tool 'name)
                                (or (hash-ref tool 'description) "No description")))
                      "\n"))]

    [(hash-has-key? result 'prompts)
     (define prompts (hash-ref result 'prompts))
     (if (empty? prompts)
         "No prompts available"
         (string-join (for/list ([prompt prompts])
                        (format "- ~a: ~a"
                                (hash-ref prompt 'name)
                                (or (hash-ref prompt 'description) "No description")))
                      "\n"))]

    [(hash-has-key? result 'content)
     (define content (hash-ref result 'content))
     (if (list? content)
         (string-join (for/list ([item content])
                        (if (hash? item)
                            (hash-ref item 'text (format "~a" item))
                            (format "~a" item)))
                      "\n")
         (format "~a" content))]

    [else (jsexpr->string result)]))

;; @function ensure-mcp-client!
;; @description Ensures MCP client is initialized in the environment
;; @param env [environment?] Environment to check/initialize
(define/contract (ensure-mcp-client! env)
  (-> environment? void?)
  (unless (current-mcp-client)
    (log-debug "Initializing MCP client from environment")

    ;; Load MCP configuration from multiple sources
    (define global-config
      (load-mcp-config-from-file (build-path (find-system-path 'home-dir) ".llmmdrc")))
    (define env-config (load-mcp-config-from-environment env))
    (define context-config (default-mcp-config)) ; Would be loaded from context

    ;; Merge configurations
    (define final-config (merge-mcp-config-sources global-config context-config env-config))

    ;; Create and initialize client if enabled
    (when (mcp-config-enabled final-config)
      (define client (make-mcp-client final-config))
      (mcp-client-initialize! client)
      (current-mcp-client client)
      (log-info "MCP client initialized with ~a servers"
                (length (mcp-config-servers final-config))))))

;; @function get-mcp-client
;; @description Gets the current MCP client
;; @param env [environment?] Environment (for future use)
;; @return [mcp-client?] Current MCP client or #f if not initialized
(define/contract (get-mcp-client env)
  (-> environment? (or/c mcp-client? #f))
  (current-mcp-client))

;; @function shutdown-mcp-client!
;; @description Shuts down the MCP client
;; @param env [environment?] Environment (for future use)
(define/contract (shutdown-mcp-client! env)
  (-> environment? void?)
  (when (current-mcp-client)
    (log-info "Shutting down MCP client")
    (mcp-client-shutdown! (current-mcp-client))
    (current-mcp-client #f)))

(module+ test
  (require rackunit)
  (require "../interpreter/environment.rkt")

  ;; Test MCP command detection
  (test-case "is-mcp-command?"
    (check-true (is-mcp-command? "@file-server"))
    (check-true (is-mcp-command? "@git"))
    (check-false (is-mcp-command? "bash"))
    (check-false (is-mcp-command? "@"))
    (check-false (is-mcp-command? "")))

  ;; Test server name extraction
  (test-case "get-mcp-server-name"
    (check-equal? (get-mcp-server-name "@file-server") "file-server")
    (check-equal? (get-mcp-server-name "@git-server") "git-server")
    (check-equal? (get-mcp-server-name "bash") "bash"))

  ;; Test command parsing
  (test-case "parse-mcp-command"
    (define-values (op1 args1) (parse-mcp-command "list-resources"))
    (check-equal? op1 "list-resources")
    (check-equal? args1 (hash))

    (define-values (op2 args2) (parse-mcp-command "read-resource file:///test.txt"))
    (check-equal? op2 "read-resource")
    (check-equal? args2 "file:///test.txt")

    (define-values (op3 args3) (parse-mcp-command "call-tool grep pattern file.txt"))
    (check-equal? op3 "call-tool")
    (check-equal? args3 '("grep" "pattern" "file.txt")))

  ;; Test result formatting
  (test-case "format-mcp-result"
    (define error-result (hash 'error "Connection failed"))
    (check-true (string-contains? (format-mcp-result error-result) "MCP Error"))

    (define resources-result (hash 'resources '()))
    (check-equal? (format-mcp-result resources-result) "No resources available")

    (define content-result (hash 'content "Hello world"))
    (check-equal? (format-mcp-result content-result) "Hello world"))

  ;; Test client management functions
  (test-case "client-management"
    (define env (make-environment #f))

    ;; Initially no client
    (check-false (get-mcp-client env))

    ;; Ensure client creates one (though it may fail due to no config)
    (check-not-exn (λ () (ensure-mcp-client! env)))

    ;; Shutdown should not throw
    (check-not-exn (λ () (shutdown-mcp-client! env))))

  ;; Test shell command validation
  (test-case "shell-command-validation"
    (define env (make-environment #f))
    (define mcp-cmd (shell-command "@test-server" "list-resources"))
    (define regular-cmd (shell-command "bash" "echo hello"))

    ;; MCP command should be detected as MCP
    (check-true (is-mcp-command? (shell-command-shell mcp-cmd)))

    ;; Regular command should not be MCP
    (check-false (is-mcp-command? (shell-command-shell regular-cmd))))

  ;; Test command parsing edge cases
  (test-case "parse-command-edge-cases"
    ;; Single word command
    (define-values (op2 args2) (parse-mcp-command "help"))
    (check-equal? op2 "help")
    (check-equal? args2 (hash))

    ;; Command with multiple arguments
    (define-values (op3 args3) (parse-mcp-command "complex command with many args"))
    (check-equal? op3 "complex")
    (check-equal? args3 '("command" "with" "many" "args")))

  ;; Test result formatting edge cases
  (test-case "format-result-edge-cases"
    ;; Empty hash result
    (check-equal? (format-mcp-result (hash)) "{}")

    ;; Result with tools (check basic formatting, not specific content)
    (define tools-result (hash 'tools (list (hash 'name "grep" 'description "Search tool"))))
    (check-pred string? (format-mcp-result tools-result))

    ;; Result with resources containing items
    (define resources-with-items
      (hash 'resources (list (hash 'uri "file:///test.txt" 'name "Test file"))))
    (check-pred string? (format-mcp-result resources-with-items))

    ;; Result with simple content hash
    (check-equal? (format-mcp-result (hash 'content "simple string")) "simple string")))
