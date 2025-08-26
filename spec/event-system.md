# LLM-MD Event System Specification v2.0

## Overview

The LLM-MD Event System provides a standardized mechanism for external applications to hook into key events during conversation processing, agent execution, and system operations. This enables extensibility, monitoring, debugging, and integration with external tools while maintaining security and performance.

## Architecture

### Event Bus
The system uses a sharded event bus with place-based workers for high throughput and parallel processing. Events are processed asynchronously with configurable back-pressure and rate limiting.

## Event Data Structure

Each event carries a standardized payload with enhanced metadata:

```racket
(struct event (id type timestamp data metadata parent-id severity origin version) #:transparent)
```

Where:
- `id`: UUID v7 for global uniqueness and sortability
- `type`: Event type symbol (e.g., `conversation/started`)
- `timestamp`: Unix timestamp in milliseconds when event occurred
- `data`: Event-specific data payload (hash table)
- `metadata`: Additional context (user-id, session-id, trace-context)
- `parent-id`: UUID linking to parent event for distributed tracing
- `severity`: Symbol - `info`, `warn`, `error`, `fatal`
- `origin`: Symbol identifying the originating module/component
- `version`: String - event schema version for forward compatibility

## Event Types

### Conversation Events
- `conversation/started` - New conversation begins
- `conversation/completed` - Conversation completes successfully
- `conversation/failed` - Conversation fails with error
- `conversation/paused` - Execution paused
- `conversation/resumed` - Execution resumes
- `conversation/cancelled` - Conversation cancelled by user/timeout

### Agent Events
- `agent/created` - New agent instantiated
- `agent/message/sent` - Message sent to agent
- `agent/message/received` - Response received from agent
- `agent/token/generated` - Real-time token generation (streaming)
- `agent/delta/received` - Streaming delta received
- `agent/error` - Agent encounters an error
- `agent/timeout` - Agent operation times out
- `agent/chain/started` - Agent chain execution begins
- `agent/chain/completed` - Agent chain execution completes

### Parser Events
- `parser/started` - Parsing begins
- `parser/ast/generated` - AST generation complete
- `parser/completed` - Parsing completes successfully
- `parser/error` - Parsing fails with syntax error

### Interpreter Events
- `interpreter/started` - Interpretation begins
- `interpreter/command/executed` - Command executed
- `interpreter/variable/assigned` - Variable assignment
- `interpreter/patch/applied` - Patch application
- `interpreter/completed` - Interpretation completes

### Tool Events
- `tool/registered` - Tool registered with system
- `tool/called` - Tool invocation begins
- `tool/completed` - Tool execution completes
- `tool/error` - Tool execution fails
- `tool/timeout` - Tool operation times out

### System Events
- `system/started` - LLM-MD startup complete
- `system/shutdown` - LLM-MD shutdown initiated
- `system/error` - System-level error
- `system/config/loaded` - Configuration loaded
- `system/config/reloaded` - Configuration reloaded

### Transport Events
- `transport/connected` - Transport connection established
- `transport/disconnected` - Transport connection lost
- `transport/delivery/failed` - Message delivery failed

### Handler Events
- `handler/failed` - Event handler failed
- `handler/retrying` - Handler retry attempt
- `handler/timeout` - Handler execution timeout
- `handler/deactivated` - Handler deactivated after failures

### Authentication Events
- `auth/login` - Authentication success
- `auth/failure` - Authentication failure
- `auth/key/revoked` - API key revoked

### State Events
- `state/saved` - Conversation state saved
- `state/restored` - Conversation state restored

## Event Data Schemas

### Agent Message Event Data
```racket
(hash 'agent-id "agent-123"
      'message-id "msg-456"
      'content "[REDACTED]"  ; Default redacted for security
      'content-hash "sha256:abc123..."
      'role 'user
      'token-count 150
      'model "claude-3-5-sonnet"
      'cost 0.0045
      'latency-ms 850
      'provider 'anthropic)
```

### Command Execution Event Data
```racket
(hash 'command "ls -la"
      'exit-code 0
      'output "[TRUNCATED]"
      'duration-ms 150
      'working-directory "/path/to/dir"
      'environment (hash 'PATH "/usr/bin")
      'sandbox-profile "restricted")
```

### Parser Error Event Data
```racket
(hash 'error-type 'syntax-error
      'line-number 42
      'column 15
      'message "Unexpected token"
      'source-file "example.llmmd"
      'suggestion "Missing closing parenthesis")
```

## Event Registry

Event types are defined in `src/events/types.rkt` using structured macros:

```racket
(define-event-type conversation/started
  #:schema (hash/c 'conversation-id string?
                   'user-id (or/c string? #f)
                   'config hash?))

(define-event-type agent/message/sent
  #:schema (hash/c 'agent-id string?
                   'message-id string?
                   'content string?
                   'role symbol?
                   'token-count exact-nonnegative-integer?))
```

## Event Handler Interface

### Registration
```racket
(register-event-handler event-type-symbol handler-proc [options])
```

Options:
- `#:priority` - Handler execution priority (0-100, default 50)
- `#:async?` - Whether handler runs asynchronously (default #t)
- `#:filter` - Predicate function to filter events
- `#:once?` - Whether handler should run only once (default #f)
- `#:retry-count` - Number of retries on failure (default 1)
- `#:timeout-ms` - Handler timeout in milliseconds (default 5000)

### Handler Function Contract
```racket
(define/contract (my-handler event-data)
  (-> event? (or/c #t #f exn?))
  ;; Return #t for success, #f for graceful failure, raise exception for fatal error
  #t)
```

### Batch Handler Support
```racket
(register-batch-handler event-type-symbol batch-handler-proc
  #:batch-size 100
  #:batch-timeout-ms 1000)

(define/contract (batch-processor events)
  (-> (listof event?) boolean?)
  ;; Process multiple events at once
  #t)
```

### Emission Helpers
```racket
;; Convenience macro for event emission
(define-syntax-rule (emit! type data [metadata])
  (emit-event (make-event type (current-inexact-milliseconds) data metadata)))

;; Context propagation
(with-event-context parent-event-id
  (lambda ()
    (emit! 'agent/message/sent message-data)))
```

## Transport Mechanisms

### HTTP Webhooks with Security
```toml
[[events.transports.webhook]]
url = "https://api.example.com/events"
method = "POST"
headers = { "Content-Type" = "application/json" }
events = ["*"]
retry_count = 3
timeout_ms = 5000
verify_tls = true
hmac_secret = "webhook-secret-key"
allowed_networks = ["10.0.0.0/8"]  # Prevent SSRF
```

### Sandboxed Command Execution
```toml
[[events.transports.command]]
executable = "/usr/local/bin/process-event"
allowed_executables = ["/usr/local/bin/*", "/opt/llm-md/handlers/*"]
args = ["--event", "{type}", "--data", "{data}"]
events = ["conversation/completed"]
async = true
sandbox_profile = "restricted"
resource_limits = { cpu_percent = 10, memory_mb = 100, timeout_s = 30 }
```

### Secure File System Transport
```toml
[[events.transports.file]]
path = "/var/log/llm-md/events.jsonl"
format = "jsonl"
events = ["*"]
rotate_size = "10MB"
max_files = 5
permissions = 0o640
owner = "llm-md"
group = "logging"
```

### Message Queue Transports
```toml
[[events.transports.rabbitmq]]
url = "amqps://localhost:5672"
exchange = "llm-md-events"
routing_key = "{event_type}"
events = ["*"]
tls_cert = "/etc/ssl/client.crt"
tls_key = "/etc/ssl/client.key"

[[events.transports.redis]]
url = "rediss://localhost:6379"
channel = "llm-md:{event_type}"
events = ["*"]
password = "${REDIS_PASSWORD}"
```

## Event Filtering and Rate Limiting

### Content Filters
```racket
;; Filter by event data
(register-event-handler 'agent/message/sent
  my-handler
  #:filter (lambda (event)
    (> (hash-ref (event-data event) 'token-count) 1000)))
```

### Rate Limiting
```toml
[events.rate_limits]
global_max_per_second = 1000
event_specific = [
  { type = "agent/message/sent", max_per_second = 100 },
  { type = "tool/called", max_per_second = 50 }
]
back_pressure_strategy = "drop"  # drop, buffer, block
```

## Security Features

### Authentication & Authorization
- mTLS certificate-based authentication for transports
- HMAC-SHA256 payload signing for webhooks
- API key rotation and revocation tracking
- Role-based access control for event subscriptions

### Data Privacy & Masking
```racket
;; Automatic sensitive content masking
(define sensitive-fields '(content api-key password token))

(register-masking-rule 'agent/message/sent
  #:fields '(content)
  #:mask-fn (lambda (content) "[REDACTED]"))
```

### Sandboxing
- Restricted execution environment for command handlers
- Resource limits (CPU, memory, network, filesystem)
- Seccomp profiles on Linux
- Allow-list based executable validation

## Performance Configuration

### Sharded Event Bus
```toml
[events.performance]
worker_places = 4  # Number of parallel worker processes
queue_size_per_shard = 1000
batch_size = 100
batch_timeout_ms = 1000
max_concurrent_handlers = 50
back_pressure_threshold = 0.8
```

### Handler Optimization
```racket
;; Zero-allocation hot path for high-frequency events
(register-fast-handler 'agent/token/generated
  (lambda (event-bytes) ; Pre-serialized event data
    ;; Minimal processing
    #t))
```

## Error Handling & Monitoring

### Handler Error Semantics
- Return `#t`: Success
- Return `#f`: Graceful failure, retry if configured
- Raise exception: Fatal error, emit `handler/failed` event

### Circuit Breaker
```toml
[events.circuit_breaker]
failure_threshold = 5
recovery_timeout_ms = 30000
half_open_max_calls = 3
```

### Observability
- Automatic emission of `handler/failed`, `transport/delivery/failed` events
- Built-in metrics: event throughput, handler latency, queue depth
- Health check endpoint: `/events/health`

## Implementation Architecture

### Core Modules

#### Event Bus (`src/events/bus.rkt`)
```racket
(provide register-handler
         register-batch-handler
         unregister-handler
         emit-event
         emit!
         start-event-bus
         stop-event-bus
         set-max-rate!)
```

#### Event Registry (`src/events/registry.rkt`)
```racket
(provide define-event-type
         validate-event-data
         event-schema
         list-event-types)
```

#### Transport Layer (`src/events/transports/`)
- `webhook.rkt` - Secure HTTP webhook transport
- `command.rkt` - Sandboxed command execution
- `file.rkt` - File system transport with rotation
- `queue.rkt` - Message queue transports (Redis, RabbitMQ)
- `custom.rkt` - Custom transport interface

### Integration Points

Events are emitted at strategic points:

```racket
;; Parser integration
(with-event-context parser-trace-id
  (lambda ()
    (emit! 'parser/started (hash 'source-file file-path))
    ;; ... parsing logic ...
    (emit! 'parser/completed (hash 'ast-size (length ast)))))

;; Agent system integration
(define (send-message agent message)
  (emit! 'agent/message/sent (hash 'agent-id (agent-id agent)
                                   'content message))
  ;; ... send logic ...
  (emit! 'agent/message/received response-data))
```

## Configuration Schema

```toml
[events]
enabled = true
schema_version = "2.0"
max_handlers_per_event = 10
worker_places = 4
queue_size_per_shard = 1000

[events.defaults]
async = true
priority = 50
retry_count = 1
timeout_ms = 5000

[events.security]
mask_sensitive_data = true
require_tls = true
allowed_networks = ["10.0.0.0/8", "172.16.0.0/12"]
hmac_secret = "${WEBHOOK_SECRET}"

[events.filters]
exclude_content_events = ["agent/message/sent", "agent/message/received"]
redact_fields = ["password", "api_key", "token"]

[events.monitoring]
enable_metrics = true
metrics_port = 8080
health_check_path = "/events/health"
```

## Migration from v1.0

Existing event handlers will continue to work with deprecation warnings. New features:
- Event IDs and parent-ID tracing
- Enhanced security with HMAC signing
- Performance improvements with sharded bus
- New event types for comprehensive coverage

## Usage Examples

### Development Debugging with Structured Logging
```racket
(register-event-handler 'agent/message/sent
  (lambda (event)
    (log-info "Agent ~a sent ~a tokens (cost: $~a)"
              (hash-ref (event-data event) 'agent-id)
              (hash-ref (event-data event) 'token-count)
              (hash-ref (event-data event) 'cost))
    #t)
  #:filter (lambda (event) (eq? (event-severity event) 'info)))
```

### Real-time Cost Monitoring with Alerts
```racket
(define total-cost 0.0)
(define cost-threshold 10.0)

(register-event-handler 'agent/message/received
  (lambda (event)
    (define cost (hash-ref (event-data event) 'cost 0.0))
    (set! total-cost (+ total-cost cost))
    (when (> total-cost cost-threshold)
      (emit! 'system/alert (hash 'type 'cost-threshold
                                 'current-cost total-cost
                                 'threshold cost-threshold)))
    #t))
```

### Secure External Integration
```racket
;; Custom transport for compliance logging
(define (compliance-handler event)
  (define sanitized-data
    (mask-sensitive (event-data event) #:fields '(content api-key)))
  (http-post "https://compliance.company.com/api/events"
             #:json (hash 'event-id (event-id event)
                         'type (symbol->string (event-type event))
                         'timestamp (event-timestamp event)
                         'data sanitized-data)
             #:headers (list (cons "Authorization" (format "Bearer ~a" (get-api-token)))
                            (cons "X-HMAC-SHA256" (hmac-sign event-data))))
  #t)

(register-event-handler 'conversation/completed compliance-handler
                       #:async? #t
                       #:retry-count 3)
```

This enhanced event system provides enterprise-grade monitoring, security, and extensibility while maintaining Racket's functional programming principles and performance characteristics.
