# LLM-MD Runtime Recovery Specification

## Overview

The Runtime Recovery module provides lightweight state restoration capabilities for llm-md, enabling graceful recovery from interruptions while preserving the elegant file-centric architecture. Unlike full session management, this focuses on resuming interrupted operations and maintaining continuity across restarts.

## Architecture Principles

### Minimal State Persistence
- Only persist state that's expensive to recreate or critical for continuity
- Maintain file-based persistence as the primary state mechanism  
- Use ephemeral recovery data that can be safely deleted
- No dependency on recovery data for correctness - only for efficiency

### Recovery vs. Restart
- **Recovery**: Resume interrupted operations with minimal cost
- **Restart**: Clean execution from file state (always possible fallback)
- Recovery data acts as an optimization layer, not a requirement

## Recovery Scope

### In Scope
- **Agent Conversation Continuity** - Maintain agent context across restarts
- **Active Connections** - Restore MCP servers, shell sessions, network connections
- **Expensive Operation Caching** - Cache costly computations and API calls
- **Cost Accumulation** - Preserve session cost tracking
- **Execution Checkpoints** - Resume long-running operations

### Out of Scope  
- File content persistence (handled by .llmmd files)
- Variable state (embedded in files)
- Tool definitions (registered dynamically)
- Configuration changes (handled by config system)

## Recovery Data Structure

### Recovery Context
```racket
(struct recovery-context
  (session-id          ; UUID for this execution session
   start-time          ; Session start timestamp  
   file-path           ; Path to the .llmmd file being executed
   file-hash           ; SHA256 hash of file content at start
   checkpoints         ; List of execution checkpoints
   connections         ; Active connection registry
   agent-states        ; Agent conversation histories
   cost-tracking       ; Accumulated costs and usage
   metadata)           ; Additional recovery metadata
  #:transparent)
```

### Checkpoint Structure
```racket
(struct checkpoint
  (id                  ; Unique checkpoint identifier
   timestamp           ; When checkpoint was created
   location            ; File location (line/column) 
   operation-type      ; Type of operation being checkpointed
   state-data          ; Operation-specific state
   dependencies        ; List of prerequisite checkpoints
   cost-data)          ; Cost information at this point
  #:transparent)
```

## Storage Strategy

### Recovery File Location
```
~/.local/share/llm-md/recovery/
├── sessions/
│   ├── {session-uuid}.recovery     # Main recovery data
│   ├── {session-uuid}.connections  # Connection state
│   └── {session-uuid}.cache        # Cached results
├── active/                         # Symlinks to active sessions  
└── cleanup.lock                    # Cleanup coordination
```

### File Validation
- Recovery files include file hash validation
- Stale recovery data auto-expires (default: 24 hours)
- Mismatch between file and recovery data triggers clean execution

## Recovery Components

### 1. Connection Recovery (`src/runtime/connections.rkt`)

#### MCP Server Connections
```racket
(struct mcp-connection-state
  (server-name         ; MCP server identifier
   transport-type      ; stdio, websocket, sse
   transport-config    ; Connection parameters
   capabilities        ; Server capabilities
   last-activity       ; Timestamp of last communication
   session-data)       ; Server-specific session state
  #:transparent)

;; Recovery operations
(define (save-mcp-connections connections)
  "Serialize active MCP connections for recovery")

(define (restore-mcp-connections recovery-data)
  "Restore MCP server connections with retry logic")
```

#### Shell Session Recovery  
```racket
(struct shell-session-state
  (name               ; Shell session name
   shell-path         ; Path to shell executable  
   working-directory  ; Current working directory
   environment-vars   ; Environment variable state
   command-history    ; Recent command history
   last-activity)     ; Timestamp of last command
  #:transparent)
```

### 2. Agent State Recovery (`src/runtime/agents.rkt`)

#### Agent Context Preservation
```racket
(struct agent-recovery-state
  (agent-id           ; Agent identifier
   conversation-history ; Recent conversation context
   system-context     ; Agent system prompt and configuration
   cost-accumulated   ; Costs attributed to this agent
   last-interaction   ; Timestamp of last message
   state-metadata)    ; Agent-specific metadata
  #:transparent)

;; Context window management for recovery
(define (trim-agent-context agent-state max-tokens)
  "Trim conversation history to fit context windows")

(define (restore-agent-continuity agent-id recovery-state)
  "Restore agent conversation context with validation")
```

### 3. Execution Checkpointing (`src/runtime/checkpoints.rkt`)

#### Checkpoint Types
- `operation/agent-chain` - Multi-agent chain execution
- `operation/tool-sequence` - Complex tool execution sequences  
- `operation/batch-processing` - Batch API operations
- `operation/file-generation` - Large file generation tasks

#### Checkpoint API
```racket
(define (create-checkpoint operation-type location state-data)
  "Create execution checkpoint with automatic ID generation")

(define (restore-from-checkpoint checkpoint-id)
  "Restore execution state from checkpoint with validation")

(define (cleanup-stale-checkpoints max-age-hours)
  "Remove expired checkpoint data")
```

### 4. Cost Recovery (`src/runtime/costs.rkt`)

#### Cost State Tracking
```racket
(struct cost-recovery-state
  (total-cost         ; Total session cost (USD)
   token-usage        ; Total tokens consumed
   api-calls          ; Number of API calls made
   environmental-cost ; CO2/energy/water usage
   cost-by-agent      ; Per-agent cost breakdown
   cost-by-provider   ; Per-provider cost breakdown
   last-updated)      ; Timestamp of last cost update
  #:transparent)

(define (accumulate-session-costs recovery-data new-costs)
  "Add new costs to existing recovery data")

(define (generate-cost-report recovery-data)
  "Generate human-readable cost breakdown")
```

### 5. Result Caching (`src/runtime/cache.rkt`)

#### Cache Strategy
- Cache expensive LLM API calls with content hashing
- Cache tool execution results for idempotent operations
- Cache file system operations and network requests
- TTL-based expiration with configurable timeouts

#### Cache Structure
```racket
(struct cache-entry
  (key                ; Content-based cache key (SHA256)
   value              ; Cached result data
   created-at         ; Cache creation timestamp  
   expires-at         ; Expiration timestamp
   cost-data          ; Cost information for this result
   metadata)          ; Additional cache metadata
  #:transparent)

(define (cache-api-result request-hash response cost-data ttl-seconds)
  "Cache LLM API response with expiration")

(define (lookup-cached-result request-hash)
  "Retrieve cached result if valid and not expired")
```

## Recovery Workflow

### Startup Recovery Process
```racket
;; 1. Detection Phase
(define (detect-recovery-data file-path)
  "Check for existing recovery data matching file hash")

;; 2. Validation Phase  
(define (validate-recovery-data recovery-context file-hash)
  "Verify recovery data matches current file state")

;; 3. Restoration Phase
(define (restore-runtime-state recovery-context)
  "Restore connections, agents, and cached results")

;; 4. Cleanup Phase
(define (cleanup-invalid-recovery-data)
  "Remove stale or invalid recovery files")
```

### Graceful Shutdown Process
```racket
;; Save runtime state before exit
(define (save-recovery-state execution-context)
  "Serialize current runtime state for recovery")

;; Signal handler integration
(define (setup-shutdown-handlers)
  "Register signal handlers for graceful shutdown")
```

## Configuration

### Recovery Settings
```toml
[runtime.recovery]
enabled = true
max_session_age_hours = 24
auto_cleanup = true
checkpoint_interval_seconds = 300

[runtime.recovery.connections]
mcp_reconnect_timeout_ms = 5000
shell_session_restore = true
max_connection_age_minutes = 60

[runtime.recovery.caching]
api_result_ttl_minutes = 60
tool_result_ttl_minutes = 30
max_cache_size_mb = 100
content_hash_algorithm = "sha256"

[runtime.recovery.costs]
track_session_costs = true
cost_alert_threshold_usd = 10.0
include_environmental_costs = true
```

## Security Considerations

### Data Protection
- Recovery files stored with restrictive permissions (600)
- Sensitive data (API keys, passwords) excluded from recovery state
- Optional encryption for recovery data at rest
- Automatic cleanup of recovery data on file changes

### Validation & Integrity
- File hash validation prevents recovery data poisoning
- Checkpoint integrity verification using checksums
- Connection state validation before restoration
- Agent context sanitization to prevent prompt injection

## Error Handling

### Recovery Failure Modes
1. **Recovery Data Corruption** - Fall back to clean execution
2. **File Hash Mismatch** - Discard recovery data, start fresh
3. **Connection Restoration Failure** - Log and continue without connections
4. **Agent State Corruption** - Reset agent context, preserve cost data

### Graceful Degradation
```racket
(define (attempt-recovery recovery-context)
  "Attempt recovery with graceful fallback to clean execution")

(define (partial-recovery recovery-context failed-components)
  "Continue with partial recovery when some components fail")
```

## Implementation Modules

### Core Recovery Engine (`src/runtime/recovery.rkt`)
```racket
(provide start-recovery-session
         save-recovery-checkpoint  
         restore-from-recovery
         cleanup-recovery-data
         recovery-enabled?)
```

### Connection Manager (`src/runtime/connections.rkt`)
```racket
(provide save-connection-state
         restore-connections
         connection-health-check
         cleanup-stale-connections)
```

### Agent State Manager (`src/runtime/agents.rkt`)
```racket
(provide save-agent-states
         restore-agent-continuity
         trim-agent-context
         validate-agent-state)
```

### Checkpoint Engine (`src/runtime/checkpoints.rkt`)
```racket
(provide create-checkpoint
         restore-from-checkpoint
         list-checkpoints
         cleanup-checkpoints)
```

### Cost Tracker (`src/runtime/costs.rkt`)  
```racket
(provide save-cost-state
         restore-cost-accumulation
         generate-cost-report
         export-cost-data)
```

### Result Cache (`src/runtime/cache.rkt`)
```racket
(provide cache-result
         lookup-cached-result
         invalidate-cache
         cache-statistics)
```

## Integration Points

### CLI Integration
```bash
# Recovery-aware execution
llm-md run conversation.llmmd --resume-if-available

# Force clean execution (ignore recovery data)  
llm-md run conversation.llmmd --no-recovery

# Recovery data management
llm-md recovery list
llm-md recovery clean [--older-than=24h]
llm-md recovery export session-uuid
```

### Event System Integration
```racket
;; Recovery events for monitoring
(emit! 'runtime/recovery/started recovery-data)
(emit! 'runtime/checkpoint/created checkpoint-data)  
(emit! 'runtime/recovery/failed failure-reason)
(emit! 'runtime/cache/hit cache-statistics)
```

## Usage Examples

### Long-running Agent Chain Recovery
```racket
;; Automatic checkpointing during chain execution
(with-recovery-checkpoints "multi-agent-analysis"
  (lambda ()
    (-> (research-agent "topic analysis")
        (analysis-agent "deep dive")  
        (report-agent "final summary"))))
```

### Cost-aware Execution
```racket
;; Resume with cost tracking
(when (recovery-available? "expensive-analysis.llmmd")
  (restore-cost-context!)  ; Continue cost accumulation
  (display-cost-summary))  ; Show costs from previous runs
```

### Connection State Management
```racket
;; Automatic MCP server reconnection
(restore-mcp-connections!)  ; Reconnect to previous servers
(validate-connection-health) ; Verify connections are working
```

## Performance Characteristics

### Startup Overhead
- Recovery detection: ~1-5ms
- Connection restoration: ~100-500ms per connection
- Agent context loading: ~10-50ms per agent
- Cache warming: ~50-200ms depending on cache size

### Storage Requirements
- Recovery context: ~1-10KB per session
- Agent states: ~1-100KB per agent (depending on history)
- Cached results: Configurable (default 100MB limit)
- Connection state: ~1-5KB per connection

### Memory Usage
- Recovery data loaded lazily
- Agent contexts trimmed to fit memory constraints
- Cache with LRU eviction policy
- Automatic cleanup of stale data

This runtime recovery system provides the safety net for interrupted operations while maintaining the simplicity and elegance of llm-md's file-centric design.
