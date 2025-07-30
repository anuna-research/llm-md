# Networking Module Refactoring Specification

## Overview

This specification outlines the refactoring of Goblins networking code from `src/interpreter/` to a new dedicated `src/net/` module to improve code organization and separation of concerns.

## Current State Analysis

### Existing Files
- `src/interpreter/goblins-network.rkt` - Basic Goblins network implementation
- `src/interpreter/goblins-ffi-network.rkt` - Enhanced FFI-based Goblins networking

### Current Dependencies
- Both files are currently located in the interpreter module
- No current usage found in the codebase (appears to be experimental/future functionality)
- Clean separation possible without breaking changes

## Proposed Structure

### New Directory: `src/net/`

```
src/net/
├── README.md                 # Networking module documentation
├── core.rkt                 # Core networking interfaces and contracts
├── goblins.rkt              # Basic Goblins implementation (renamed)
├── goblins-ffi.rkt          # FFI-based Goblins implementation (renamed)
├── transports.rkt           # Transport protocol implementations
├── discovery.rkt            # Network discovery and service location
├── security.rkt             # Network security and authentication
└── compiled/                # Compiled modules directory
```

## Module Design

### 1. `src/net/core.rkt`

**Purpose:** Core networking interfaces and common functionality

```racket
#lang racket

;; @title Networking Core Module
;; @description Core networking interfaces and common functionality
;; @author Anuna Research

(require racket/contract)

(provide (contract-out
  ;; Core networking interfaces
  [network-node? (-> any/c boolean?)]
  [network-transport? (-> any/c boolean?)]
  [network-message? (-> any/c boolean?)]
  
  ;; Network node operations
  [start-network-node (-> hash? network-node?)]
  [stop-network-node (-> network-node? void?)]
  [node-running? (-> network-node? boolean?)]
  
  ;; Message passing
  [send-network-message (-> network-node? string? hash? any/c)]
  [receive-network-message (-> network-node? (or/c hash? #f))]
  
  ;; Transport management
  [register-transport! (-> string? network-transport? void?)]
  [get-transport (-> string? (or/c network-transport? #f))]
  [list-transports (-> (listof string?))]
  
  ;; Utility functions
  [parse-network-uri (-> string? hash?)]
  [format-network-uri (-> hash? string?)]
  [network-available? (-> boolean?)]))

;; Core data structures
(struct network-node (id transport config state) #:transparent #:mutable)
(struct network-transport (name start-proc stop-proc send-proc receive-proc) #:transparent)
(struct network-message (from to type data timestamp) #:transparent)

;; Transport registry
(define TRANSPORT-REGISTRY (make-hash))

;; Core implementations
(define (register-transport! name transport)
  (hash-set! TRANSPORT-REGISTRY name transport))

(define (get-transport name)
  (hash-ref TRANSPORT-REGISTRY name #f))

(define (list-transports)
  (hash-keys TRANSPORT-REGISTRY))
```

### 2. `src/net/goblins.rkt`

**Purpose:** Refactored basic Goblins networking (from goblins-network.rkt)

```racket
#lang racket

;; @title Goblins Network Implementation
;; @description Network-based agent communication using Spritely Goblins
;; @author Anuna Research

(require racket/contract
         goblins
         "core.rkt"
         "../logging.rkt"
         "../interpreter/agents.rkt"
         "../interpreter/types.rkt"
         "../interpreter/environment.rkt")

(provide (contract-out 
  [start-goblins-node (->* (string?) (exact-positive-integer?) goblins-node?)]
  [stop-goblins-node (-> goblins-node? void?)]
  [expose-agent (-> goblins-node? string? string?)]
  [connect-to-agent (-> string? goblins-node? any/c)]
  [goblins-node-running? (-> goblins-node? boolean?)]))

;; Goblins-specific node structure
(struct goblins-node network-node (vat exposed-agents) #:transparent #:mutable)

;; Implementation moved from goblins-network.rkt with improvements
```

### 3. `src/net/goblins-ffi.rkt`

**Purpose:** Refactored FFI-based Goblins implementation (from goblins-ffi-network.rkt)

```racket
#lang racket

;; @title Goblins FFI Network Implementation  
;; @description Enhanced network communication using Guile Goblins via FFI
;; @author Anuna Research

(require racket/contract
         ffi/unsafe
         "core.rkt"
         "transports.rkt"
         "../logging.rkt")

(provide (contract-out
  [start-goblins-ffi-node (-> string? transport-config? goblins-ffi-node?)]
  [stop-goblins-ffi-node (-> goblins-ffi-node? void?)]
  [goblins-ffi-available? (-> boolean?)]))

;; FFI-based Goblins node
(struct goblins-ffi-node network-node (ffi-handle transport-config) #:transparent #:mutable)

;; Implementation moved from goblins-ffi-network.rkt with improvements
```

### 4. `src/net/transports.rkt`

**Purpose:** Transport protocol implementations

```racket
#lang racket

;; @title Network Transport Implementations
;; @description Various network transport protocols
;; @author Anuna Research

(require racket/contract
         "core.rkt"
         "../logging.rkt")

(provide (contract-out
  ;; Transport configurations
  [tcp-transport-config (->* () ((listof (cons/c symbol? any/c))) transport-config?)]
  [websocket-transport-config (->* () ((listof (cons/c symbol? any/c))) transport-config?)]
  [unix-socket-transport-config (->* () ((listof (cons/c symbol? any/c))) transport-config?)]
  [tor-transport-config (->* () ((listof (cons/c symbol? any/c))) transport-config?)]
  
  ;; Transport operations
  [create-transport (-> transport-config? network-transport?)]
  [transport-available? (-> string? boolean?)]
  [list-available-transports (-> (listof string?))]
  
  ;; Transport utilities
  [validate-transport-config (-> transport-config? boolean?)]
  [get-transport-info (-> string? hash?)]))

;; Transport configuration structure
(struct transport-config (type options) #:transparent)

;; Built-in transport implementations
(define (tcp-transport-config [options '()])
  (transport-config 'tcp options))

(define (websocket-transport-config [options '()])
  (transport-config 'websocket options))

;; Transport factory
(define (create-transport config)
  (case (transport-config-type config)
    ['tcp (create-tcp-transport config)]
    ['websocket (create-websocket-transport config)]
    ['unix-socket (create-unix-socket-transport config)]
    ['tor (create-tor-transport config)]
    [else (error 'create-transport "Unknown transport type: ~a" (transport-config-type config))]))
```

### 5. `src/net/discovery.rkt`

**Purpose:** Network discovery and service location

```racket
#lang racket

;; @title Network Discovery
;; @description Service discovery and network topology management
;; @author Anuna Research

(require racket/contract
         "core.rkt"
         "../logging.rkt")

(provide (contract-out
  [start-discovery-service (-> network-node? discovery-service?)]
  [stop-discovery-service (-> discovery-service? void?)]
  [advertise-service (-> discovery-service? string? hash? void?)]
  [discover-services (-> discovery-service? string? (listof hash?))]
  [resolve-agent-uri (-> string? (or/c hash? #f))]
  [list-available-agents (-> discovery-service? (listof string?))]))

;; Discovery service structure
(struct discovery-service (node registry broadcast-channel) #:transparent #:mutable)

;; Service advertisement and discovery implementations
```

### 6. `src/net/security.rkt`

**Purpose:** Network security and authentication

```racket
#lang racket

;; @title Network Security
;; @description Security, authentication, and encryption for network communications
;; @author Anuna Research

(require racket/contract
         "core.rkt"
         "../logging.rkt")

(provide (contract-out
  [create-secure-transport (-> network-transport? hash? secure-transport?)]
  [authenticate-node (-> network-node? hash? boolean?)]
  [encrypt-message (-> hash? hash? bytes?)]
  [decrypt-message (-> bytes? hash? (or/c hash? #f))]
  [generate-node-identity (-> hash?)]
  [validate-node-identity (-> hash? boolean?)]))

;; Security implementations
(struct secure-transport network-transport (encryption-config auth-config) #:transparent)
```

## Migration Plan

### Phase 1: Create New Module Structure
1. Create `src/net/` directory
2. Implement `core.rkt` with basic interfaces
3. Create placeholder files for other modules

### Phase 2: Move Existing Code
1. Move `goblins-network.rkt` → `src/net/goblins.rkt`
2. Move `goblins-ffi-network.rkt` → `src/net/goblins-ffi.rkt`
3. Refactor imports and dependencies
4. Update any existing references (currently none found)

### Phase 3: Enhance and Extend
1. Implement `transports.rkt` with extracted transport logic
2. Add `discovery.rkt` for service discovery
3. Implement `security.rkt` for secure communications
4. Update documentation and tests

### Phase 4: Integration
1. Update agent system to use new networking module
2. Add networking commands to tool system
3. Integrate with existing environment and logging systems
4. Comprehensive testing

## Integration Points

### With Existing Systems

**Agent System Integration:**
```racket
;; In src/interpreter/agents.rkt
(require "../net/core.rkt"
         "../net/goblins.rkt")

(define (create-networked-agent agent-id config)
  (define node (start-goblins-node agent-id))
  (expose-agent node agent-id)
  ;; ... agent setup
  )
```

**Tool System Integration:**
```racket
;; Add networking tools: @net:start, @net:connect, @net:discover
{{@net:start $ "agent-id" --transport=tcp --port=8080}}
{{@net:connect $ "remote-uri"}}
{{@net:discover $ --type=llm-agent}}
```

**Environment Integration:**
```racket
;; Network configuration in environment
(set-variable! "network_transport" "tcp" env)
(set-variable! "network_port" "8080" env)
(set-variable! "network_discovery" #t env)
```

## Benefits of Refactoring

### 1. **Improved Organization**
- Clear separation of networking concerns
- Dedicated module for network-related functionality
- Easier to find and maintain networking code

### 2. **Enhanced Modularity**
- Core interfaces separate from implementations
- Pluggable transport system
- Easier to add new transport protocols

### 3. **Better Testing**
- Isolated networking functionality
- Easier to mock and test network components
- Clear API boundaries

### 4. **Future Extensibility**
- Ready for additional networking features
- Easy to add new transport protocols
- Prepared for clustering and distributed agents

### 5. **Security Focus**
- Dedicated security module
- Centralized authentication and encryption
- Better security audit capabilities

## Backward Compatibility

- No breaking changes (no current usage found)
- Old module paths can be maintained as deprecated aliases
- Gradual migration path for future integrations

## Documentation Requirements

### Module Documentation
- README.md in `src/net/` explaining the module
- API documentation for each module
- Usage examples and integration guides

### Migration Guide
- Step-by-step migration instructions
- Examples of old vs new patterns
- Troubleshooting common issues

This refactoring sets up a solid foundation for networking functionality while maintaining clean separation of concerns and providing room for future growth.