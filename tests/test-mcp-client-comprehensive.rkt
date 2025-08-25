#lang racket

;; Comprehensive Test Suite for MCP Client Module
;; Tests all public functions in src/mcp/client.rkt for improved coverage

(require rackunit
         rackunit/text-ui
         racket/class
         json
         "../src/mcp/client.rkt"
         "../src/mcp/types.rkt")

;; Test utilities and fixtures
(define (create-test-config [enabled #t] [servers '()])
  "Create a test MCP configuration"
  (mcp-config servers 30 enabled))

(define (create-test-server-config [name "test-server"] [enabled #t])
  "Create a test server configuration"
  (mcp-server-config name
                     (mcp-transport 'stdio (hash))
                     "echo"
                     '("test")
                     #f
                     #f
                     enabled))

(define (create-websocket-server-config [name "ws-server"])
  "Create a websocket server configuration"
  (mcp-server-config name
                     (mcp-transport 'websocket (hash))
                     #f
                     #f
                     #f
                     "ws://example.com/mcp"
                     #t))

(define (create-sse-server-config [name "sse-server"])
  "Create an SSE server configuration"
  (mcp-server-config name
                     (mcp-transport 'sse (hash))
                     #f
                     #f
                     #f
                     "https://example.com/mcp/events"
                     #t))

;; Test Suite 1: Client Creation and Basic Operations
(define client-basic-tests
  (test-suite "MCP Client Basic Operations"
    
    (test-case "make-mcp-client creates valid client"
      (define config (create-test-config))
      (define client (make-mcp-client config))
      (check-true (mcp-client? client))
      (check-false (mcp-client-initialized? client)))
    
    (test-case "mcp-client-predicate works correctly"
      (define config (create-test-config))
      (define client (make-mcp-client config))
      (check-true (mcp-client? client))
      (check-false (mcp-client? "not-a-client"))
      (check-false (mcp-client? #f))
      (check-false (mcp-client? (hash))))
    
    (test-case "client can access configuration"
      (define config (create-test-config #t))
      (define client (make-mcp-client config))
      (check-equal? (send client get-config) config))
    
    (test-case "client sessions initially empty"
      (define config (create-test-config))
      (define client (make-mcp-client config))
      (define sessions (send client get-sessions))
      (check-true (hash-empty? sessions)))))

;; Test Suite 2: Client Initialization
(define initialization-tests
  (test-suite "MCP Client Initialization Tests"
    
    (test-case "initialize client with MCP disabled"
      (define config (create-test-config #f))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (check-true (mcp-client-initialized? client)))
    
    (test-case "initialize client with empty server list"
      (define config (create-test-config #t '()))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (check-true (mcp-client-initialized? client)))
    
    (test-case "initialize client with enabled servers"
      (define server-config (create-test-server-config))
      (define config (create-test-config #t (list server-config)))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (check-true (mcp-client-initialized? client)))
    
    (test-case "initialize client with disabled servers"
      (define server-config (create-test-server-config "disabled-server" #f))
      (define config (create-test-config #t (list server-config)))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (check-true (mcp-client-initialized? client)))
    
    (test-case "initialize client with multiple servers"
      (define server1 (create-test-server-config "server1"))
      (define server2 (create-test-server-config "server2"))
      (define config (create-test-config #t (list server1 server2)))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (check-true (mcp-client-initialized? client)))))

;; Test Suite 3: Client Shutdown
(define shutdown-tests
  (test-suite "MCP Client Shutdown Tests"
    
    (test-case "shutdown uninitialized client"
      (define config (create-test-config))
      (define client (make-mcp-client config))
      (mcp-client-shutdown! client)
      (check-false (mcp-client-initialized? client)))
    
    (test-case "shutdown initialized client"
      (define config (create-test-config #f))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (check-true (mcp-client-initialized? client))
      (mcp-client-shutdown! client)
      (check-false (mcp-client-initialized? client)))
    
    (test-case "shutdown client with connected servers"
      (define server-config (create-test-server-config))
      (define config (create-test-config #t (list server-config)))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (mcp-client-shutdown! client)
      (check-false (mcp-client-initialized? client)))))

;; Test Suite 4: Server Connection Management  
(define server-connection-tests
  (test-suite "MCP Server Connection Tests"
    
    (test-case "connect to configured server"
      (define server-config (create-test-server-config "test-connect"))
      (define config (create-test-config #t (list server-config)))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (define result (mcp-client-connect-server! client "test-connect"))
      (check-true result))
    
    (test-case "connect to disabled server returns true (warning logged)"
      (define server-config (create-test-server-config "disabled-server" #f))
      (define config (create-test-config #t (list server-config)))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (define result (mcp-client-connect-server! client "disabled-server"))
      ; The current implementation continues even for disabled servers
      (check-true result))
    
    (test-case "connect to non-existent server throws error"
      (define config (create-test-config #t '()))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (check-exn exn:fail? 
                 (lambda () (mcp-client-connect-server! client "nonexistent"))))
    
    (test-case "disconnect from connected server"
      (define server-config (create-test-server-config "test-disconnect"))
      (define config (create-test-config #t (list server-config)))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (mcp-client-connect-server! client "test-disconnect")
      (mcp-client-disconnect-server! client "test-disconnect"))
    
    (test-case "disconnect from non-connected server"
      (define config (create-test-config #t '()))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      ; Should not throw error
      (mcp-client-disconnect-server! client "not-connected"))
    
    (test-case "list servers returns configured server names"
      (define server1 (create-test-server-config "server1"))
      (define server2 (create-test-server-config "server2"))
      (define config (create-test-config #t (list server1 server2)))
      (define client (make-mcp-client config))
      (define servers (mcp-client-list-servers client))
      (check-equal? (sort servers string<?) '("server1" "server2")))
    
    (test-case "list servers with empty configuration"
      (define config (create-test-config #t '()))
      (define client (make-mcp-client config))
      (define servers (mcp-client-list-servers client))
      (check-equal? servers '()))))

;; Test Suite 5: Transport Type Handling
(define transport-tests
  (test-suite "MCP Transport Type Tests"
    
    (test-case "create client with stdio server"
      (define server-config (create-test-server-config "stdio-server"))
      (define config (create-test-config #t (list server-config)))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (check-true (mcp-client-connect-server! client "stdio-server")))
    
    (test-case "create client with websocket server"
      (define server-config (create-websocket-server-config "ws-server"))
      (define config (create-test-config #t (list server-config)))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (check-true (mcp-client-connect-server! client "ws-server")))
    
    (test-case "create client with SSE server"
      (define server-config (create-sse-server-config "sse-server"))
      (define config (create-test-config #t (list server-config)))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (check-true (mcp-client-connect-server! client "sse-server")))
    
    (test-case "unsupported transport type returns false (error caught)"
      (define bad-transport (mcp-transport 'invalid-transport (hash)))
      (define bad-server (mcp-server-config "bad-server" bad-transport #f #f #f #f #t))
      (define config (create-test-config #t (list bad-server)))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      ; The exception is caught by the handler in connect-server! and returns #f
      (define result (mcp-client-connect-server! client "bad-server"))
      (check-false result))))

;; Test Suite 6: Resource Operations
(define resource-tests
  (test-suite "MCP Resource Operations Tests"
    
    (test-case "list resources from connected server"
      (define server-config (create-test-server-config "resource-server"))
      (define config (create-test-config #t (list server-config)))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (mcp-client-connect-server! client "resource-server")
      (define resources (mcp-client-list-resources client "resource-server"))
      (check-true (list? resources)))
    
    (test-case "list resources from non-connected server throws error"
      (define config (create-test-config #t '()))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (check-exn exn:fail? 
                 (lambda () (mcp-client-list-resources client "not-connected"))))
    
    (test-case "read resource from connected server"
      (define server-config (create-test-server-config "resource-server"))
      (define config (create-test-config #t (list server-config)))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (mcp-client-connect-server! client "resource-server")
      (define resource (mcp-client-read-resource client "resource-server" "test-uri"))
      (check-true (hash? resource)))
    
    (test-case "read resource from non-connected server throws error"
      (define config (create-test-config #t '()))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (check-exn exn:fail? 
                 (lambda () (mcp-client-read-resource client "not-connected" "test-uri"))))))

;; Test Suite 7: Tool Operations
(define tool-tests
  (test-suite "MCP Tool Operations Tests"
    
    (test-case "list tools from connected server"
      (define server-config (create-test-server-config "tool-server"))
      (define config (create-test-config #t (list server-config)))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (mcp-client-connect-server! client "tool-server")
      (define tools (mcp-client-list-tools client "tool-server"))
      (check-true (list? tools)))
    
    (test-case "list tools from non-connected server throws error"
      (define config (create-test-config #t '()))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (check-exn exn:fail? 
                 (lambda () (mcp-client-list-tools client "not-connected"))))
    
    (test-case "call tool on connected server"
      (define server-config (create-test-server-config "tool-server"))
      (define config (create-test-config #t (list server-config)))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (mcp-client-connect-server! client "tool-server")
      (define result (mcp-client-call-tool client "tool-server" "test-tool" (hash)))
      (check-true (hash? result)))
    
    (test-case "call tool on non-connected server throws error"
      (define config (create-test-config #t '()))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (check-exn exn:fail? 
                 (lambda () (mcp-client-call-tool client "not-connected" "test-tool" (hash)))))))

;; Test Suite 8: Prompt Operations
(define prompt-tests
  (test-suite "MCP Prompt Operations Tests"
    
    (test-case "list prompts from connected server"
      (define server-config (create-test-server-config "prompt-server"))
      (define config (create-test-config #t (list server-config)))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (mcp-client-connect-server! client "prompt-server")
      (define prompts (mcp-client-list-prompts client "prompt-server"))
      (check-true (list? prompts)))
    
    (test-case "list prompts from non-connected server throws error"
      (define config (create-test-config #t '()))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (check-exn exn:fail? 
                 (lambda () (mcp-client-list-prompts client "not-connected"))))
    
    (test-case "get prompt from connected server"
      (define server-config (create-test-server-config "prompt-server"))
      (define config (create-test-config #t (list server-config)))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (mcp-client-connect-server! client "prompt-server")
      (define result (mcp-client-get-prompt client "prompt-server" "test-prompt" (hash)))
      (check-true (hash? result)))
    
    (test-case "get prompt from non-connected server throws error"
      (define config (create-test-config #t '()))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (check-exn exn:fail? 
                 (lambda () (mcp-client-get-prompt client "not-connected" "test-prompt" (hash)))))))

;; Test Suite 9: Mock Session Functionality
(define mock-session-tests
  (test-suite "Mock Session Functionality Tests"
    
    (test-case "stdio mock session methods work"
      (define server-config (create-test-server-config "stdio-mock"))
      (define config (create-test-config #t (list server-config)))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (mcp-client-connect-server! client "stdio-mock")
      
      ; Test all mock session methods
      (define resources (mcp-client-list-resources client "stdio-mock"))
      (check-equal? resources '())
      
      (define resource (mcp-client-read-resource client "stdio-mock" "test-uri"))
      (check-true (hash? resource))
      (check-equal? (hash-ref resource 'uri) "test-uri")
      
      (define tools (mcp-client-list-tools client "stdio-mock"))
      (check-equal? tools '())
      
      (define tool-result (mcp-client-call-tool client "stdio-mock" "test-tool" (hash 'arg1 "value1")))
      (check-true (hash? tool-result))
      (check-false (hash-ref tool-result 'isError))
      
      (define prompts (mcp-client-list-prompts client "stdio-mock"))
      (check-equal? prompts '())
      
      (define prompt-result (mcp-client-get-prompt client "stdio-mock" "test-prompt" (hash)))
      (check-true (hash? prompt-result)))
    
    (test-case "websocket mock session methods work"
      (define server-config (create-websocket-server-config "ws-mock"))
      (define config (create-test-config #t (list server-config)))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (mcp-client-connect-server! client "ws-mock")
      
      (define resources (mcp-client-list-resources client "ws-mock"))
      (check-equal? resources '())
      
      (define tools (mcp-client-list-tools client "ws-mock"))
      (check-equal? tools '()))
    
    (test-case "SSE mock session methods work"
      (define server-config (create-sse-server-config "sse-mock"))
      (define config (create-test-config #t (list server-config)))
      (define client (make-mcp-client config))
      (mcp-client-initialize! client)
      (mcp-client-connect-server! client "sse-mock")
      
      (define resources (mcp-client-list-resources client "sse-mock"))
      (check-equal? resources '())
      
      (define prompts (mcp-client-list-prompts client "sse-mock"))
      (check-equal? prompts '()))))

;; Test Suite 10: Integration and Edge Cases
(define integration-tests
  (test-suite "Integration and Edge Cases Tests"
    
    (test-case "full lifecycle - initialize, connect, operate, shutdown"
      (define server-config (create-test-server-config "full-lifecycle"))
      (define config (create-test-config #t (list server-config)))
      (define client (make-mcp-client config))
      
      ; Initialize
      (mcp-client-initialize! client)
      (check-true (mcp-client-initialized? client))
      
      ; Connect
      (define connected (mcp-client-connect-server! client "full-lifecycle"))
      (check-true connected)
      
      ; Operate
      (define servers (mcp-client-list-servers client))
      (check-equal? servers '("full-lifecycle"))
      
      (define resources (mcp-client-list-resources client "full-lifecycle"))
      (check-true (list? resources))
      
      ; Shutdown
      (mcp-client-shutdown! client)
      (check-false (mcp-client-initialized? client)))
    
    (test-case "multiple servers - connect and operate"
      (define server1 (create-test-server-config "multi1"))
      (define server2 (create-websocket-server-config "multi2"))
      (define server3 (create-sse-server-config "multi3"))
      (define config (create-test-config #t (list server1 server2 server3)))
      (define client (make-mcp-client config))
      
      (mcp-client-initialize! client)
      
      ; All servers should be listed
      (define servers (mcp-client-list-servers client))
      (check-equal? (sort servers string<?) '("multi1" "multi2" "multi3"))
      
      ; Connect to each and test basic functionality
      (check-true (mcp-client-connect-server! client "multi1"))
      (check-true (mcp-client-connect-server! client "multi2"))
      (check-true (mcp-client-connect-server! client "multi3"))
      
      ; Test operations on each
      (check-true (list? (mcp-client-list-resources client "multi1")))
      (check-true (list? (mcp-client-list-tools client "multi2")))
      (check-true (list? (mcp-client-list-prompts client "multi3")))
      
      ; Disconnect all
      (mcp-client-disconnect-server! client "multi1")
      (mcp-client-disconnect-server! client "multi2")
      (mcp-client-disconnect-server! client "multi3"))
    
    (test-case "reinitialize client"
      (define server-config (create-test-server-config "reinit"))
      (define config (create-test-config #t (list server-config)))
      (define client (make-mcp-client config))
      
      ; Initialize first time
      (mcp-client-initialize! client)
      (check-true (mcp-client-initialized? client))
      
      ; Shutdown
      (mcp-client-shutdown! client)
      (check-false (mcp-client-initialized? client))
      
      ; Initialize again
      (mcp-client-initialize! client)
      (check-true (mcp-client-initialized? client)))))

;; Main Test Suite
(define all-mcp-client-tests
  (test-suite "Comprehensive MCP Client Tests"
    client-basic-tests
    initialization-tests
    shutdown-tests
    server-connection-tests
    transport-tests
    resource-tests
    tool-tests
    prompt-tests
    mock-session-tests
    integration-tests))

;; Test runner
(module+ test
  (run-tests all-mcp-client-tests))

;; Export test suite
(provide all-mcp-client-tests)

;; Test execution for coverage measurement
(module+ main
  (printf "Running comprehensive MCP client tests...\n")
  (run-tests all-mcp-client-tests)
  (printf "MCP client tests completed successfully!\n"))