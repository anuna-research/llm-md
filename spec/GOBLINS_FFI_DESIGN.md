# LLM-MD Enhanced Goblins Network Integration via FFI

## Overview

This document outlines the enhanced design for LLM-MD network communication using the mature Guile implementation of Spritely Goblins via Foreign Function Interface (FFI). This approach leverages the full CapTP implementation and multiple transport layers available in Guile Goblins while maintaining the LLM-MD core in Racket.

## Why Guile Goblins FFI?

### Advantages of Guile Implementation
- **Complete CapTP**: Full Capability Transfer Protocol implementation
- **Multiple Transports**: TCP, Tor onion services, WebSocket, Unix sockets
- **Production Ready**: Battle-tested networking infrastructure
- **Performance**: Optimized C bindings and efficient message passing
- **Security**: Mature object capability security model
- **Extensibility**: Plugin architecture for custom transports

### Benefits of FFI Approach
- **Best of Both Worlds**: Racket's expressiveness + Guile's networking
- **Native Performance**: C-level networking performance
- **Full Feature Access**: All Guile Goblins capabilities available
- **Maintainability**: Leverage upstream Goblins development
- **Compatibility**: Standard FFI interface, platform independent

## Architecture Overview

```
┌─────────────────────────────────────────────────────────────┐
│                    LLM-MD Core (Racket)                    │
├─────────────────────────────────────────────────────────────┤
│  Agent Management │ DSL Parser │ LLM Integration │ CLI     │
├─────────────────────────────────────────────────────────────┤
│              Enhanced Goblins Network Layer                  │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐        │
│  │ Transport   │  │ FFI Bridge  │  │ Agent Vats  │        │
│  │ Abstraction │  │             │  │             │        │
│  └─────────────┘  └─────────────┘  └─────────────┘        │
├─────────────────────────────────────────────────────────────┤
│              Guile Goblins FFI Library                      │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐        │
│  │ TCP/IP      │  │ Tor Onion   │  │ WebSocket   │        │
│  │ Transport   │  │ Services    │  │ Transport   │        │
│  └─────────────┘  └─────────────┘  └─────────────┘        │
│  ┌─────────────┐  ┌─────────────┐                         │
│  │ Unix Socket │  │ QUIC        │                         │
│  │ Transport   │  │ Transport   │                         │
│  └─────────────┘  └─────────────┘                         │
└─────────────────────────────────────────────────────────────┘
```

## Transport Layer Support

### 1. TCP/IP Transport
```racket
(define tcp-config 
  (transport-config 'tcp 
                    '((host . "0.0.0.0")
                      (port . 8080)
                      (backlog . 128))))
```

**Use Cases:**
- Standard internet communication
- Local network agent clusters
- Development and testing

### 2. Tor Onion Services
```racket
(define tor-config 
  (transport-config 'tor 
                    '((control-port . 9051)
                      (service-name . "my-agents")
                      (auth-cookie . "/var/lib/tor/control_auth_cookie"))))
```

**Use Cases:**
- Privacy-preserving agent communication
- Anonymous agent networks
- Censorship-resistant deployments

### 3. WebSocket Transport
```racket
(define ws-config 
  (transport-config 'websocket 
                    '((path . "/goblins")
                      (origin-check . #t)
                      (subprotocol . "goblins-captp"))))
```

**Use Cases:**
- Web browser integration
- Real-time web applications
- Cross-origin agent communication

### 4. Unix Domain Sockets
```racket
(define unix-config 
  (transport-config 'unix 
                    '((socket-path . "/tmp/goblins.sock")
                      (permissions . #o600))))
```

**Use Cases:**
- High-performance local IPC
- Container-to-container communication
- Secure local agent clusters

### 5. QUIC Transport (Future)
```racket
(define quic-config 
  (transport-config 'quic 
                    '((cert-file . "server.crt")
                      (key-file . "server.key")
                      (alpn . "goblins"))))
```

**Use Cases:**
- Low-latency communication
- Mobile network optimization
- Modern encrypted transport

## FFI Interface Design

### Core FFI Functions

```c
// Vat management
goblins_vat_t* goblins_vat_create(const char* vat_id, 
                                  const char* transport_type,
                                  const char* config_json);
void goblins_vat_destroy(goblins_vat_t* vat);
bool goblins_vat_is_running(goblins_vat_t* vat);
char* goblins_vat_get_uri(goblins_vat_t* vat);

// Actor management
goblins_actor_t* goblins_actor_create(goblins_vat_t* vat,
                                      const char* actor_id,
                                      const char* behavior_context);
char* goblins_actor_get_ocap_uri(goblins_actor_t* actor);
char* goblins_actor_send_message(goblins_actor_t* actor,
                                 const char* message_json);

// Remote connections
goblins_actor_t* goblins_connect_to_actor(goblins_vat_t* local_vat,
                                          const char* ocap_uri);

// Transport information
char** goblins_list_transports(void);
bool goblins_transport_available(const char* transport_type);
char* goblins_transport_info(const char* transport_type);
```

### Racket FFI Bindings

```racket
(define-ffi-definer define-goblins goblins-lib)

(define-goblins goblins-vat-create
  (_fun _string _string _string -> _pointer/null))

(define-goblins goblins-vat-destroy
  (_fun _pointer -> _void))

(define-goblins goblins-actor-send-message
  (_fun _pointer _string -> _string/null))

;; etc.
```

## Enhanced CLI Commands

### Multi-Transport Expose Command
```bash
# TCP transport
llm-md expose agents.md --transport tcp --port 8080

# Tor onion service
llm-md expose agents.md --transport tor --service-name my-agents

# WebSocket for web integration
llm-md expose agents.md --transport websocket --path /agents --port 8080

# Unix socket for local IPC
llm-md expose agents.md --transport unix --socket /tmp/agents.sock

# Multiple transports simultaneously
llm-md expose agents.md --transport tcp:8080,tor:my-service,unix:/tmp/agents.sock
```

### Enhanced Connect Command
```bash
# Connect via TCP
llm-md connect ocap:tcp:host:8080/agent-id "Hello agent!"

# Connect via Tor
llm-md connect ocap:tor:abc123def456.onion:80/agent-id "Secret message"

# Connect via WebSocket
llm-md connect ocap:ws://example.com:8080/agents/agent-id "Web message"

# Connect via Unix socket
llm-md connect ocap:unix:/tmp/agents.sock/agent-id "Local message"
```

### Transport Discovery
```bash
# List available transports
llm-md transports list

# Get transport information
llm-md transports info tor

# Test transport availability
llm-md transports test websocket
```

## Implementation Phases

### Phase 1: FFI Foundation
- [ ] Create C wrapper library for Guile Goblins
- [ ] Implement Racket FFI bindings
- [ ] Basic vat and actor management
- [ ] TCP transport support

### Phase 2: Multi-Transport Support
- [ ] Tor onion service integration
- [ ] WebSocket transport layer
- [ ] Unix domain socket support
- [ ] Transport abstraction layer

### Phase 3: Advanced Features
- [ ] Agent chain distribution across transports
- [ ] Load balancing and failover
- [ ] Transport-specific optimizations
- [ ] Monitoring and diagnostics

### Phase 4: Production Features
- [ ] Authentication and authorization
- [ ] Rate limiting and DoS protection
- [ ] Persistent agent state management
- [ ] Clustering and discovery services

## Example Usage Scenarios

### 1. Hybrid Cloud-Edge Deployment
```markdown
# Cloud agents via TCP
@cloud-analyzer@tcp:cloud.example.com:8080

# Edge agents via local Unix sockets  
@edge-processor@unix:/tmp/edge-agents.sock

# Anonymous research via Tor
@research-agent@tor:abc123def456.onion:80

### user >>>
Analyze data using hybrid cloud-edge-anonymous architecture.

### @cloud-analyzer@tcp:cloud.example.com:8080 >>>
Cloud-based analysis complete, sending to edge for local processing.

### @edge-processor@unix:/tmp/edge-agents.sock >>>
Edge processing complete, forwarding to anonymous research agent.

### @research-agent@tor:abc123def456.onion:80 >>>
Anonymous research completed, returning aggregated insights.
```

### 2. Web-Integrated Agent Services
```javascript
// Browser-side agent connection
const agent = await connectToAgent('ocap:ws://agents.example.com:8080/web-assistant');
const response = await agent.process('Help me with this task');
```

### 3. Container Orchestration
```yaml
# Docker Compose with Unix socket communication
services:
  agent-coordinator:
    volumes:
      - /tmp/agents:/tmp/agents
  
  agent-worker1:
    volumes:
      - /tmp/agents:/tmp/agents
    command: llm-md expose worker1.md --transport unix:/tmp/agents/worker1.sock
```

## Security Considerations

### Transport-Specific Security
- **TCP**: TLS encryption, certificate validation
- **Tor**: Built-in onion routing, hidden service authentication
- **WebSocket**: WSS encryption, origin validation, CSRF protection
- **Unix**: File system permissions, user/group access control

### Object Capability Security
- Unforgeable ocap URIs prevent unauthorized access
- Capability delegation for fine-grained permissions
- Transport-agnostic security model
- Audit trails for capability usage

## Performance Characteristics

### Transport Performance Matrix
| Transport | Latency | Throughput | CPU Usage | Memory | Security |
|-----------|---------|------------|-----------|---------|----------|
| TCP       | Low     | High       | Low       | Low     | TLS      |
| Tor       | High    | Medium     | High      | Medium  | Built-in |
| WebSocket | Low     | High       | Low       | Low     | WSS      |
| Unix      | Lowest  | Highest    | Lowest    | Lowest  | FS Perms |
| QUIC      | Lowest  | Highest    | Low       | Low     | Built-in |

## Migration Path

### From Current Implementation
1. **Parallel Development**: Build FFI layer alongside current mock implementation
2. **Feature Parity**: Ensure FFI implementation matches current API
3. **Gradual Migration**: Replace mock functions with FFI calls
4. **Enhanced Features**: Add multi-transport and advanced capabilities
5. **Deprecation**: Phase out mock implementation

### Compatibility
- Maintain existing API surface for backward compatibility
- Add new transport-specific APIs as extensions
- Provide migration utilities for existing configurations
- Document breaking changes and migration paths

## Dependencies

### Build Dependencies
- Guile development headers (`guile-dev`)
- Goblins Guile package (`guile-goblins`)
- C compiler toolchain (`gcc`, `make`)
- Racket FFI libraries (`ffi-lib`)

### Runtime Dependencies
- Guile runtime (`guile`)
- Goblins shared library (`libgoblins.so`)
- Transport-specific dependencies:
  - Tor daemon for onion services
  - WebSocket libraries
  - SSL/TLS certificates

### Development Dependencies
- Guile development environment
- C debugging tools (`gdb`, `valgrind`)
- Network testing tools (`netcat`, `curl`)
- Container runtime for testing (`docker`)

## Testing Strategy

### Unit Testing
- FFI binding correctness
- Transport configuration validation
- Error handling and edge cases
- Memory management and cleanup

### Integration Testing
- Multi-transport communication
- Agent chain distribution
- Network partitioning scenarios
- Performance benchmarking

### End-to-End Testing
- Real-world deployment scenarios
- Cross-platform compatibility
- Security vulnerability testing
- Load testing and scalability

This enhanced design provides a robust foundation for production-grade distributed agent communication while maintaining the expressiveness and developer experience of the LLM-MD platform.
