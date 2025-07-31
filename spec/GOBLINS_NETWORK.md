# LLM-MD Goblins Network Integration

This document describes the new Spritely Goblins-based network communication features added to LLM-MD.

## Overview

The Goblins network integration allows LLM-MD agents to communicate with each other across different machines and processes using the Spritely Goblins actor model framework. Agents can be exposed over the network with object capability (ocap) URIs and accessed securely from remote systems.

## Key Components

### 1. Agent Vat (`agent-vat`)
- A network-enabled container for hosting LLM-MD agents
- Manages network communication and actor lifecycle
- Provides secure isolation between agents

### 2. Network Actor Wrapper
- Wraps existing LLM-MD agents as Goblins actors
- Supports standard agent operations (process, ping, state management)
- Enables cross-network message passing

### 3. Object Capability URIs
- Unique, unforgeable identifiers for network-accessible agents
- Format: `ocap:tcp:host:port/agent-id`
- Enable secure, capability-based access control

## API Reference

### Core Functions

#### `start-agent-vat`
```racket
(start-agent-vat vat-id [port]) -> agent-vat?
```
Starts a new Goblins vat for hosting agents over the network.
- `vat-id`: Unique identifier for this vat
- `port`: Optional port number (default: auto-assign)

#### `expose-agent-over-network`
```racket
(expose-agent-over-network vat agent-id) -> string?
```
Exposes an agent as a network-accessible actor.
- `vat`: The agent vat to use
- `agent-id`: The identifier of the agent to expose
- Returns: ocap URI for accessing the agent

#### `connect-to-remote-agent`
```racket
(connect-to-remote-agent ocap-uri local-vat) -> any/c
```
Connects to a remote agent using its ocap URI.
- `ocap-uri`: The ocap URI of the remote agent
- `local-vat`: The local vat to use for the connection
- Returns: Reference to the remote agent actor

#### `send-message-to-agent`
```racket
(send-message-to-agent actor-ref message) -> any/c
```
Sends a message to an agent (local or remote).
- `actor-ref`: Reference to the agent actor
- `message`: Hash containing method and arguments
- Returns: Response from the agent

### Agent Actor Methods

Agents exposed as network actors support these methods:

- `ping` - Connectivity test, returns pong response
- `process` - Process input and return response
- `get-id` - Get agent identifier
- `get-state` - Get agent context state
- `get-history` - Get agent history
- `update-context` - Update agent context with key/value
- `add-history` - Add entry to agent history
- `send-to` - Send message to another agent

## CLI Commands

### `expose`
Expose agents from an LLM-MD file over the network:
```bash
llm-md expose agents.md --port 8080
```

### `connect`
Connect to a remote agent and send a message:
```bash
llm-md connect ocap:tcp:host:port/agent-id "Hello, remote agent!"
```

## Example Usage

### 1. Basic Agent Exposure
```racket
;; Start a vat
(define vat (start-agent-vat "my-vat" 8080))

;; Expose an agent
(define uri (expose-agent-over-network vat "my-agent"))
;; Returns: "ocap:tcp:localhost:8080/my-agent"

;; Keep server running...
```

### 2. Remote Agent Communication
```racket
;; Connect to remote agent
(define local-vat (start-agent-vat "client-vat"))
(define remote-agent (connect-to-remote-agent 
                      "ocap:tcp:remote-host:8080/agent-id" 
                      local-vat))

;; Send message
(define response (send-message-to-agent 
                  remote-agent 
                  (hash 'method 'process 
                        'content "Analyze this data")))

;; Clean up
(stop-agent-vat local-vat)
```

### 3. LLM-MD Agent Chain Network Distribution
```markdown
# Distributed Agent Chain Example

@agent1 -> @agent2@remote-host:8080 -> @agent3

### user >>>
Process this request across the distributed agent chain.

### @agent1 >>>
I'll handle the initial processing and pass to the remote agent.

### @agent2@remote-host:8080 >>>
Remote processing completed, forwarding to final agent.

### @agent3 >>>
Final processing and compilation of results from the distributed chain.
```

## Security Considerations

1. **Object Capabilities**: Agents are only accessible via their ocap URIs, providing natural access control
2. **Network Isolation**: Each vat provides isolated execution environment
3. **Capability Transfer**: Only explicitly shared capabilities can be accessed remotely
4. **Authentication**: Built into the capability model - no separate auth needed

## Implementation Status

This is currently a prototype implementation with the following characteristics:

- ✅ Basic agent vat management
- ✅ Agent exposure and ocap URI generation
- ✅ Mock remote agent connections
- ✅ Local message passing
- ⚠️ Network transport is mocked (full CapTP implementation pending)
- ⚠️ CLI integration has syntax issues (manual testing works)
- ❌ Full distributed agent chain execution
- ❌ Persistent agent state synchronization

## Future Enhancements

1. **Full CapTP Integration**: Complete Spritely Goblins networking
2. **Agent Chain Distribution**: Automatic distribution of agent chains across vats
3. **State Synchronization**: Keep agent state consistent across network
4. **Discovery Service**: Agent registry and discovery mechanisms
5. **Load Balancing**: Distribute agent workload across multiple vats
6. **Monitoring**: Network health and performance monitoring

## Dependencies

- Spritely Goblins Racket package
- LLM-MD core agent system
- Network transport layer (TCP/IP)

## Related Documentation

- [Spritely Goblins Documentation](https://docs.racket-lang.org/goblins/)
- [LLM-MD Agent Architecture](agents.md)
- [Object Capabilities Model](https://en.wikipedia.org/wiki/Object-capability_model)
