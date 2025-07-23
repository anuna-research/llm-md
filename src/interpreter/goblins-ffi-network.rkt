#lang racket

;; @title LLM-MD Goblins FFI Network Module
;; @description Enhanced network communication using Guile Goblins via FFI
;; @author Anuna Research
;; @version 0.2.0-alpha

(require racket/contract
         racket/match
         racket/string
         ffi/unsafe
         ffi/unsafe/define
         json
         "../logging.rkt"
         "agents.rkt"
         "types.rkt"
         "environment.rkt")

(provide (contract-out
          ;; Transport configuration
          [transport-config (-> symbol? (listof (cons/c symbol? any/c)) transport-config?)]
          [tcp-transport (-> transport-config?)]
          [tor-transport (->* () ((listof (cons/c symbol? any/c))) transport-config?)]
          [websocket-transport (->* () ((listof (cons/c symbol? any/c))) transport-config?)]
          [unix-transport (->* () ((listof (cons/c symbol? any/c))) transport-config?)]
          ;; Enhanced vat management
          [start-enhanced-agent-vat
           (->* (string? transport-config?) (exact-positive-integer?) enhanced-agent-vat?)]
          [stop-enhanced-agent-vat (-> enhanced-agent-vat? void?)]
          [enhanced-agent-vat-running? (-> enhanced-agent-vat? boolean?)]
          [enhanced-agent-vat-uri (-> enhanced-agent-vat? string?)]
          ;; Agent operations
          [expose-agent-via-ffi (-> enhanced-agent-vat? string? string?)]
          [connect-to-remote-agent-ffi (-> string? enhanced-agent-vat? any/c)]
          [send-message-via-ffi (-> any/c hash? any/c)]
          ;; Transport utilities
          [list-available-transports (-> (listof string?))]
          [transport-available? (-> string? boolean?)]
          [get-transport-info (-> string? hash?)]))

;; Transport configuration structure
(struct transport-config (type options) #:transparent)

;; Enhanced agent vat structure
(struct enhanced-agent-vat
        (vat-id transport-config
                ffi-vat-handle ; Handle to Guile vat
                port
                exposed-agents ; hash: agent-id -> ffi-actor-handle
                running?)
  #:mutable)

;; Load Goblins FFI library (mock for now - would be actual shared library)
(define goblins-lib #f) ; Would be: (ffi-lib "libgoblins-ffi" '("1.0" "1" ""))

;; Mock FFI functions (replace with actual FFI bindings)
(define (mock-goblins-vat-create vat-id transport-type transport-config-json)
  (log-info "FFI: Creating vat ~a with transport ~a" vat-id transport-type)
  (box (list vat-id transport-type transport-config-json)))

(define (mock-goblins-vat-destroy vat-handle)
  (log-info "FFI: Destroying vat ~a" vat-handle)
  #t)

(define (mock-goblins-vat-is-running vat-handle)
  #t)

(define (mock-goblins-vat-get-uri vat-handle)
  (match (unbox vat-handle)
    [(list vat-id transport-type config) (format "goblins://~a@~a/" vat-id transport-type)]))

(define (mock-goblins-actor-create vat-handle actor-id behavior-context)
  (log-info "FFI: Creating actor ~a in vat ~a" actor-id vat-handle)
  (box (list vat-handle actor-id behavior-context)))

(define (mock-goblins-actor-get-ocap-uri actor-handle)
  (match (unbox actor-handle)
    [(list vat-handle actor-id context)
     (match (unbox vat-handle)
       [(list vat-id transport-type config)
        (format "ocap:~a:~a/~a" transport-type vat-id actor-id)])]))

(define (mock-goblins-actor-send-message actor-handle message-json)
  (log-info "FFI: Sending message to actor ~a: ~a" actor-handle message-json)
  (jsexpr->string (hash 'status 'success 'response "Mock FFI response" 'timestamp (current-seconds))))

(define (mock-goblins-connect-to-actor vat-handle ocap-uri)
  (log-info "FFI: Connecting to remote actor ~a from vat ~a" ocap-uri vat-handle)
  (box (list 'remote-actor ocap-uri vat-handle)))

;; Transport configuration helpers
(define (tcp-transport)
  (transport-config 'tcp '()))

(define (tor-transport [options '()])
  (transport-config 'tor (append '((control-port . 9051)) options)))

(define (websocket-transport [options '()])
  (transport-config 'websocket (append '((path . "/goblins")) options)))

(define (unix-transport [options '()])
  (transport-config 'unix (append '((socket-path . "/tmp/goblins.sock")) options)))

;; @function start-enhanced-agent-vat
;; @description Starts an enhanced agent vat using Guile Goblins via FFI
;; @param vat-id Unique identifier for the vat
;; @param transport Transport configuration
;; @param port Optional port number
;; @return Enhanced agent vat instance
(define/contract (start-enhanced-agent-vat vat-id transport [port 0])
  (->* (string? transport-config?) (exact-positive-integer?) enhanced-agent-vat?)
  (log-info "Starting enhanced agent vat: ~a with transport ~a"
            vat-id
            (transport-config-type transport))

  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Failed to start enhanced vat: ~a" (exn-message e))
                               (raise e))])
    ;; Convert transport config to JSON for FFI
    (define transport-json
      (jsexpr->string (hash 'type
                            (symbol->string (transport-config-type transport))
                            'options
                            (transport-config-options transport)
                            'port
                            port)))

    ;; Create vat via FFI
    (define ffi-vat-handle
      (mock-goblins-vat-create vat-id
                               (symbol->string (transport-config-type transport))
                               transport-json))

    (unless ffi-vat-handle
      (error 'start-enhanced-agent-vat "Failed to create FFI vat"))

    (define actual-port (if (= port 0) 8000 port))

    (log-info "Enhanced agent vat ~a started on ~a transport, port ~a"
              vat-id
              (transport-config-type transport)
              actual-port)

    (enhanced-agent-vat vat-id transport ffi-vat-handle actual-port (make-hash) #t)))

;; @function stop-enhanced-agent-vat
;; @description Stops an enhanced agent vat and cleans up FFI resources
;; @param vat The enhanced agent vat to stop
;; @return void
(define/contract (stop-enhanced-agent-vat vat)
  (-> enhanced-agent-vat? void?)
  (log-info "Stopping enhanced agent vat: ~a" (enhanced-agent-vat-vat-id vat))

  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Error stopping enhanced vat: ~a" (exn-message e))
                               #f)])
    ;; Destroy FFI vat
    (mock-goblins-vat-destroy (enhanced-agent-vat-ffi-vat-handle vat))

    ;; Clear exposed agents
    (hash-clear! (enhanced-agent-vat-exposed-agents vat))

    ;; Mark as not running
    (set-enhanced-agent-vat-running?! vat #f)

    (log-info "Enhanced agent vat stopped successfully")))

;; @function enhanced-agent-vat-running?
;; @description Checks if an enhanced agent vat is running
;; @param vat The enhanced agent vat to check
;; @return Boolean indicating if running
(define/contract (enhanced-agent-vat-running? vat)
  (-> enhanced-agent-vat? boolean?)
  (and (enhanced-agent-vat-running? vat)
       (mock-goblins-vat-is-running (enhanced-agent-vat-ffi-vat-handle vat))))

;; @function enhanced-agent-vat-uri
;; @description Gets the network URI for the enhanced vat
;; @param vat The enhanced agent vat
;; @return The vat URI
(define/contract (enhanced-agent-vat-uri vat)
  (-> enhanced-agent-vat? string?)
  (mock-goblins-vat-get-uri (enhanced-agent-vat-ffi-vat-handle vat)))

;; @function expose-agent-via-ffi
;; @description Exposes an agent via FFI using Guile Goblins
;; @param vat The enhanced agent vat
;; @param agent-id The agent identifier
;; @return The ocap URI for the exposed agent
(define/contract (expose-agent-via-ffi vat agent-id)
  (-> enhanced-agent-vat? string? string?)
  (log-info "Exposing agent ~a via FFI" agent-id)

  (unless (enhanced-agent-vat-running? vat)
    (error 'expose-agent-via-ffi "Enhanced agent vat is not running"))

  ;; Create agent state
  (define agent-state (get-agent-state agent-id))

  ;; Create behavior context for FFI
  (define behavior-context
    (jsexpr->string (hash 'agent-id
                          agent-id
                          'context
                          (agent-state-context agent-state)
                          'history
                          (agent-state-history agent-state))))

  ;; Create actor via FFI
  (define ffi-actor-handle
    (mock-goblins-actor-create (enhanced-agent-vat-ffi-vat-handle vat) agent-id behavior-context))

  (unless ffi-actor-handle
    (error 'expose-agent-via-ffi "Failed to create FFI actor"))

  ;; Store actor handle
  (hash-set! (enhanced-agent-vat-exposed-agents vat) agent-id ffi-actor-handle)

  ;; Get ocap URI
  (define ocap-uri (mock-goblins-actor-get-ocap-uri ffi-actor-handle))

  (log-info "Agent ~a exposed at URI: ~a" agent-id ocap-uri)
  ocap-uri)

;; @function connect-to-remote-agent-ffi
;; @description Connects to a remote agent via FFI
;; @param ocap-uri The ocap URI of the remote agent
;; @param local-vat The local enhanced vat for connection
;; @return Reference to the remote agent
(define/contract (connect-to-remote-agent-ffi ocap-uri local-vat)
  (-> string? enhanced-agent-vat? any/c)
  (log-info "Connecting to remote agent via FFI: ~a" ocap-uri)

  (unless (enhanced-agent-vat-running? local-vat)
    (error 'connect-to-remote-agent-ffi "Local enhanced vat is not running"))

  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Failed to connect via FFI: ~a" (exn-message e))
                               (raise e))])
    ;; Connect via FFI
    (define remote-actor-handle
      (mock-goblins-connect-to-actor (enhanced-agent-vat-ffi-vat-handle local-vat) ocap-uri))

    (unless remote-actor-handle
      (error 'connect-to-remote-agent-ffi "Failed to connect to remote agent"))

    (log-info "Successfully connected to remote agent via FFI")
    remote-actor-handle))

;; @function send-message-via-ffi
;; @description Sends a message to an agent via FFI
;; @param actor-handle FFI actor handle
;; @param message Message hash
;; @return Response from the agent
(define/contract (send-message-via-ffi actor-handle message)
  (-> any/c hash? any/c)
  (define method (hash-ref message 'method 'process))
  (define content (hash-ref message 'content ""))
  (define args (hash-ref message 'args (list content)))

  (log-debug "Sending FFI message with method ~a: ~a" method args)

  ;; Convert message to JSON for FFI
  (define message-json
    (jsexpr->string (hash 'method (symbol->string method) 'args args 'timestamp (current-seconds))))

  ;; Send via FFI
  (define response-json (mock-goblins-actor-send-message actor-handle message-json))

  ;; Parse response
  (string->jsexpr response-json))

;; @function list-available-transports
;; @description Lists all available transport protocols
;; @return List of transport protocol names
(define/contract (list-available-transports)
  (-> (listof string?))
  ;; Mock implementation - would call FFI function
  '("tcp" "tor" "websocket" "unix" "quic"))

;; @function transport-available?
;; @description Checks if a transport protocol is available
;; @param transport-type The transport protocol to check
;; @return Boolean indicating availability
(define/contract (transport-available? transport-type)
  (-> string? boolean?)
  ;; Mock implementation - would call FFI function
  (member transport-type (list-available-transports)))

;; @function get-transport-info
;; @description Gets information about a transport protocol
;; @param transport-type The transport protocol
;; @return Hash with transport information
(define/contract (get-transport-info transport-type)
  (-> string? hash?)
  ;; Mock implementation - would call FFI function
  (match transport-type
    ["tcp"
     (hash 'name
           "TCP/IP"
           'description
           "Standard TCP/IP networking"
           'encrypted
           #f
           'anonymous
           #f
           'local-only
           #f)]
    ["tor"
     (hash 'name
           "Tor Onion Services"
           'description
           "Privacy-preserving onion routing"
           'encrypted
           #t
           'anonymous
           #t
           'local-only
           #f)]
    ["websocket"
     (hash 'name
           "WebSocket"
           'description
           "WebSocket protocol for web integration"
           'encrypted
           #t ; Usually WSS
           'anonymous
           #f
           'local-only
           #f)]
    ["unix"
     (hash 'name
           "Unix Domain Sockets"
           'description
           "High-performance local IPC"
           'encrypted
           #f
           'anonymous
           #f
           'local-only
           #t)]
    [_
     (hash 'name
           "Unknown"
           'description
           "Unknown transport protocol"
           'encrypted
           #f
           'anonymous
           #f
           'local-only
           #f)]))

(module+ test
  (require rackunit)

  (test-case "Transport Configuration"
    (define tcp-config (tcp-transport))
    (check-equal? (transport-config-type tcp-config) 'tcp)
    (check-equal? (transport-config-options tcp-config) '())

    (define tor-config (tor-transport '((service-name . "test"))))
    (check-equal? (transport-config-type tor-config) 'tor)
    (check-true (member '(service-name . "test") (transport-config-options tor-config))))

  (test-case "Enhanced Vat Management"
    (define vat (start-enhanced-agent-vat "test-vat" (tcp-transport)))
    (check-true (enhanced-agent-vat? vat))
    (check-true (enhanced-agent-vat-running? vat))
    (check-true (string? (enhanced-agent-vat-uri vat)))

    (stop-enhanced-agent-vat vat)
    (check-false (enhanced-agent-vat-running? vat)))

  (test-case "Transport Information"
    (define transports (list-available-transports))
    (check-true (member "tcp" transports))
    (check-true (member "tor" transports))

    (check-true (transport-available? "tcp"))
    (check-false (transport-available? "nonexistent"))

    (define tcp-info (get-transport-info "tcp"))
    (check-equal? (hash-ref tcp-info 'name) "TCP/IP")))
