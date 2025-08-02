# LLM-MD Distributed Agents Module

This module provides distributed agent communication capabilities for LLM-MD, enabling agents to communicate, negotiate, and collaborate across network boundaries.

## Architecture

The agents module is organized into focused subdirectories:

### `network/`
Core networking components for agent-to-agent communication:

- **`goblins.rkt`** - Spritely Goblins-based agent networking with object capability (OCapN) protocol
- **`ffi.rkt`** - Enhanced networking using Guile Goblins via FFI with multiple transport protocols

### Future Components

The following subdirectories are planned for future implementation:

- **`capabilities/`** - Object capabilities management and authorization
- **`contracts/`** - CBCL (Common Business Communication Language) protocol for service negotiation
- **`credentials/`** - W3C Verifiable Credentials for trust establishment
- **`economic/`** - Payment systems, escrow, and arbitration mechanisms

## Key Features

### Current Implementation
- **Agent Vat Management**: Network-enabled containers for hosting agents
- **Object Capability URIs**: Secure, unforgeable agent addressing
- **Multi-Transport Support**: TCP, Tor, WebSocket, and Unix domain sockets
- **Mock Network Communication**: Prototype implementation for testing

### Planned Features
- **Distributed Agent Chains**: Execute agent chains across multiple network nodes
- **Service Negotiations**: Structured CBCL-based service agreements
- **Verifiable Credentials**: Tamper-evident reputation and trust system
- **Economic Layer**: Micropayments, escrow contracts, and fair arbitration
- **Secure Execution**: Sandboxed evaluation of remote agent content

## Relationship to Core LLM-MD

This module extends the core interpreter's local agent system (`src/interpreter/agents.rkt`) with distributed capabilities:

- **Local Agents**: Managed by `src/interpreter/agents.rkt` for single-process execution
- **Distributed Agents**: Managed by this module for cross-network collaboration
- **Seamless Integration**: Local and distributed agents can interact transparently

## Usage Examples

### Basic Agent Network Exposure
```racket
;; Start a network vat
(define vat (start-agent-vat "my-vat" 8080))

;; Expose a local agent over the network
(define uri (expose-agent-over-network vat "calculator-agent"))
;; Returns: "ocap:tcp:localhost:8080/calculator-agent"
```

### Remote Agent Communication
```racket
;; Connect to a remote agent
(define remote-vat (start-agent-vat "client-vat"))
(define remote-agent (connect-to-remote-agent 
                      "ocap:tcp:remote-host:8080/service-agent" 
                      remote-vat))

;; Send a message
(define response (send-message-to-agent 
                  remote-agent 
                  (hash 'method 'process 'content "Hello, remote agent!")))
```

### Enhanced FFI Networking with Multiple Transports
```racket
;; Create transport configurations
(define tcp-config (tcp-transport))
(define tor-config (tor-transport '((service-name . "my-agent"))))

;; Start enhanced vat with Tor transport
(define enhanced-vat (start-enhanced-agent-vat "secure-vat" tor-config))

;; Expose agent via FFI
(define secure-uri (expose-agent-via-ffi enhanced-vat "secure-agent"))
```

## Implementation Status

### ✅ Completed
- Basic agent vat management and lifecycle
- Object capability URI generation and parsing
- Mock network communication for testing
- Multi-transport configuration system
- FFI integration foundation

### ⚠️ In Progress
- Full CapTP (Capability Transport Protocol) implementation
- Integration with actual Spritely Goblins networking layer
- CLI command integration for network operations

### ❌ Planned
- CBCL service negotiation protocol
- W3C Verifiable Credentials implementation
- Economic layer with payments and escrow
- Distributed agent chain execution
- Production-ready security and monitoring

## Dependencies

- **Spritely Goblins**: Object capability networking framework
- **Core LLM-MD**: Parser, interpreter, and LLM integration modules
- **Racket FFI**: For integration with external Goblins implementations
- **JSON**: For message serialization and credential formats

## Related Documentation

- [GOBLINS_NETWORK.md](../../spec/GOBLINS_NETWORK.md) - Network integration specification
- [agent-network.md](../../spec/agent-network.md) - Complete architecture documentation
- [Spritely Goblins](https://spritely.institute/goblins/) - Object capability framework
- [W3C Verifiable Credentials](https://www.w3.org/TR/vc-data-model-2.0/) - Credential standards

## Contributing

When extending this module:

1. **Maintain Separation of Concerns**: Keep network, capability, economic, and credential features in separate subdirectories
2. **Follow Security Principles**: Use object capabilities and cryptographic verification throughout
3. **Preserve Agent Autonomy**: Let agents define their own trust criteria and negotiation strategies
4. **Test Network Interactions**: Include both unit tests and integration tests for distributed scenarios
5. **Document Protocol Extensions**: Any new message types or negotiation patterns should be documented

## Testing

Run the module tests with:
```bash
raco test src/agents/
```

For network integration testing, see the examples in `examples/agents-network-demo.md`.