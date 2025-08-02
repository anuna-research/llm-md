#lang racket

;; @title LLM-MD Goblins Network Module
;; @description Network-based agent communication using Spritely Goblins
;; @author Anuna Research
;; @version 0.1.0-alpha

(require racket/contract
         racket/match
         racket/string
         racket/async-channel
         goblins
         "../../logging.rkt"
         "../../interpreter/agents.rkt"
         "../../interpreter/types.rkt"
         "../../interpreter/environment.rkt"
         "../../interpreter/context.rkt")

(provide (contract-out [start-agent-vat (->* (string?) (exact-positive-integer?) agent-vat?)]
                       [stop-agent-vat (-> agent-vat? void?)]
                       [expose-agent-over-network (-> agent-vat? string? string?)]
                       [connect-to-remote-agent (-> string? agent-vat? any/c)]
                       [send-message-to-agent (-> any/c hash? any/c)]
                       [create-agent-actor (-> string? environment? any/c)]
                       [agent-vat-running? (-> agent-vat? boolean?)]
                       [agent-vat-uri (-> agent-vat? string? (or/c string? #f))]
                       [list-exposed-agents (-> agent-vat? (listof string?))]
                       [agent-vat-port (-> agent-vat? exact-positive-integer?)]))

;; Agent vat structure for managing network-enabled agents
(struct agent-vat
        (vat port
             exposed-agents ; hash: agent-id -> actor-ref
             running?)
  #:mutable)

;; @function start-agent-vat
;; @description Starts a new Goblins vat for hosting agents over the network
;; @param vat-id Unique identifier for this vat
;; @param port Optional port number (default: random available port)
;; @return A new agent-vat instance
(define/contract (start-agent-vat vat-id [port 0])
  (->* (string?) (exact-positive-integer?) agent-vat?)
  (log-info "Starting agent vat: ~a on port ~a" vat-id port)

  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Failed to start agent vat: ~a" (exn-message e))
                               (raise e))])
    ;; Create vat - for now we'll create a simple mock vat
    ;; In a full implementation, this would use the actual Goblins networking
    (define vat (box 'vat-placeholder))

    ;; Use a default port for now
    (define actual-port (if (= port 0) 8000 port))

    (log-info "Agent vat ~a started successfully on port ~a" vat-id actual-port)

    (agent-vat vat
               actual-port
               (make-hash) ; exposed-agents
               #t))) ; running?

;; @function stop-agent-vat
;; @description Stops a running agent vat and cleans up resources
;; @param vat The agent vat to stop
;; @return void
(define/contract (stop-agent-vat vat)
  (-> agent-vat? void?)
  (log-info "Stopping agent vat on port ~a" (agent-vat-port vat))

  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Error stopping agent vat: ~a" (exn-message e))
                               #f)])
    ;; Clear exposed agents
    (hash-clear! (agent-vat-exposed-agents vat))

    ;; Mark as not running
    (set-agent-vat-running?! vat #f)

    (log-info "Agent vat stopped successfully")))

;; @function create-agent-actor
;; @description Creates a Goblins actor that wraps an llm-md agent
;; @param agent-id The identifier of the agent to wrap
;; @param env The environment containing agent state
;; @return A Goblins actor reference
(define/contract (create-agent-actor agent-id env)
  (-> string? environment? any/c)
  (log-debug "Creating Goblins actor for agent: ~a" agent-id)

  ;; Get or create the agent state
  (define agent-state (get-agent-state agent-id))

  ;; For now, create a simple procedure that acts as an actor
  ;; In a full implementation, this would use actual Goblins actors
  (define (handle-message method . args)
    (log-debug "Agent ~a received message: ~a ~a" agent-id method args)

    (match method
      ;; Get agent information
      ['get-id agent-id]
      ['get-state (agent-state-context agent-state)]
      ['get-history (agent-state-history agent-state)]

      ;; Update agent context
      ['update-context
       (unless (= (length args) 2)
         (error 'agent-actor "update-context requires key and value"))
       (define key (car args))
       (define value (cadr args))
       (update-agent-context! agent-id key value)
       #t]

      ;; Add to agent history
      ['add-history
       (unless (= (length args) 1)
         (error 'agent-actor "add-history requires one argument"))
       (define entry (car args))
       (add-to-agent-history! agent-id entry)
       #t]

      ;; Process a message (execute agent with given input)
      ['process
       (unless (= (length args) 1)
         (error 'agent-actor "process requires one argument"))
       (define input (car args))
       (log-info "Processing message for agent ~a: ~a" agent-id input)

       ;; For now, just add to history and return a simple response
       ;; In a full implementation, this would integrate with the LLM-MD interpreter
       (add-to-agent-history! agent-id (list 'network-message input (current-seconds)))
       (hash 'agent agent-id 'response (format "Processed: ~a" input) 'timestamp (current-seconds))]

      ;; Send message to another agent (network communication)
      ['send-to
       (unless (= (length args) 2)
         (error 'agent-actor "send-to requires target and message"))
       (define target (car args))
       (define message (cadr args))
       (log-info "Agent ~a sending message to ~a: ~a" agent-id target message)

       ;; This would implement inter-agent communication
       ;; For now, just log and return acknowledgment
       (add-to-agent-history! agent-id (list 'sent-message target message (current-seconds)))
       (hash 'sent-to target 'message message 'from agent-id)]

      ;; Ping for connectivity testing
      ['ping (hash 'agent agent-id 'pong #t 'timestamp (current-seconds))]

      [else (error 'agent-actor "Unknown method: ~a" method)]))

  ;; Return the message handler as the "actor"
  handle-message)

;; @function expose-agent-over-network
;; @description Exposes an agent as a network-accessible Goblins actor
;; @param vat The agent vat to use
;; @param agent-id The identifier of the agent to expose
;; @return The ocap URI for accessing the agent
(define/contract (expose-agent-over-network vat agent-id)
  (-> agent-vat? string? string?)
  (log-info "Exposing agent ~a over network" agent-id)

  (unless (agent-vat-running? vat)
    (error 'expose-agent-over-network "Agent vat is not running"))

  ;; Create environment for the agent
  (define env (make-environment))

  ;; Create the actor
  (define actor-ref (create-agent-actor agent-id env))

  ;; Store the actor reference
  (hash-set! (agent-vat-exposed-agents vat) agent-id actor-ref)

  ;; Generate a mock ocap URI for now
  (define ocap-uri (format "ocap:tcp:localhost:~a/~a" (agent-vat-port vat) agent-id))

  (log-info "Agent ~a exposed at URI: ~a" agent-id ocap-uri)
  ocap-uri)

;; @function connect-to-remote-agent
;; @description Connects to a remote agent using its ocap URI
;; @param ocap-uri The ocap URI of the remote agent
;; @param local-vat The local vat to use for the connection
;; @return A reference to the remote agent actor
(define/contract (connect-to-remote-agent ocap-uri local-vat)
  (-> string? agent-vat? any/c)
  (log-info "Connecting to remote agent: ~a" ocap-uri)

  (unless (agent-vat-running? local-vat)
    (error 'connect-to-remote-agent "Local agent vat is not running"))

  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Failed to connect to remote agent: ~a" (exn-message e))
                               (raise e))])
    ;; For now, create a mock remote actor that just echoes
    ;; In a full implementation, this would use actual CapTP
    (define (mock-remote-actor method . args)
      (hash 'remote-agent ocap-uri 'method method 'args args 'response "Mock remote response"))

    (log-info "Successfully connected to remote agent (mock)")
    mock-remote-actor))

;; @function send-message-to-agent
;; @description Sends a message to an agent (local or remote)
;; @param actor-ref Reference to the agent actor
;; @param message Hash containing the message data
;; @return Promise for the response
(define/contract (send-message-to-agent actor-ref message)
  (-> any/c hash? any/c)
  (define method (hash-ref message 'method 'process))
  (define content (hash-ref message 'content ""))
  (define args (hash-ref message 'args (list content)))

  (log-debug "Sending message with method ~a: ~a" method args)

  ;; Send the message to the actor - for now just call the procedure
  ;; In a full implementation, this would use actual Goblins message sending
  (apply actor-ref method args))

;; Note: agent-vat-running? is already provided by the struct definition above

;; @function agent-vat-uri
;; @description Gets the ocap URI for a specific agent in the vat
;; @param vat The agent vat
;; @param agent-id The agent identifier
;; @return The ocap URI string or #f if agent not found
(define/contract (agent-vat-uri vat agent-id)
  (-> agent-vat? string? (or/c string? #f))
  (define actor-ref (hash-ref (agent-vat-exposed-agents vat) agent-id #f))
  (if actor-ref
      (format "ocap:tcp:localhost:~a/~a" (agent-vat-port vat) agent-id)
      #f))

;; @function list-exposed-agents
;; @description Lists all agents currently exposed in the vat
;; @param vat The agent vat
;; @return List of agent identifiers
(define/contract (list-exposed-agents vat)
  (-> agent-vat? (listof string?))
  (hash-keys (agent-vat-exposed-agents vat)))

;; Note: agent-vat-port is already provided by the struct definition above

(module+ test
  (require rackunit)

  (test-case "Agent Vat Creation and Management"
    ;; Test starting a vat
    (define test-vat (start-agent-vat "test-vat"))
    (check-true (agent-vat? test-vat))
    (check-true (agent-vat-running? test-vat))
    (check-true (exact-positive-integer? (agent-vat-port test-vat)))

    ;; Test stopping the vat
    (stop-agent-vat test-vat)
    (check-false (agent-vat-running? test-vat)))

  (test-case "Agent Exposure and URI Generation"
    (define test-vat (start-agent-vat "test-vat-2"))

    ;; Test exposing an agent
    (define uri (expose-agent-over-network test-vat "test-agent"))
    (check-true (string? uri))
    (check-true (string-contains? uri "ocap:"))

    ;; Test listing exposed agents
    (define exposed (list-exposed-agents test-vat))
    (check-equal? exposed (list "test-agent"))

    ;; Test getting agent URI
    (define retrieved-uri (agent-vat-uri test-vat "test-agent"))
    (check-equal? retrieved-uri uri)

    ;; Test non-existent agent
    (check-false (agent-vat-uri test-vat "non-existent"))

    (stop-agent-vat test-vat))

  (test-case "Agent Actor Message Handling"
    (define env (make-environment))
    (define actor (create-agent-actor "test-actor" env))

    ;; This would require setting up a proper vat context for testing
    ;; For now, just verify the actor is created
    (check-not-false actor)))
