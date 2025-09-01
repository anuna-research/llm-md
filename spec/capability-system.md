# LLM-MD Capability System Specification

## Overview

This specification defines a capability-based security system for the llm-md CLI tool, providing fine-grained control over what operations agents and tools can perform. Following the object capability approach of Spritely Goblins, the system uses ordinary reference passing as the primary security mechanism, adhering to the principle: "if you don't have it, you can't use it."

## Motivation

The llm-md tool currently supports an ecosystem of agents, tools, and operations without clear security boundaries. This capability system addresses:

1. **Security Control**: Limiting operations through capability references rather than identity checks
2. **Resource Management**: Constraining computational resources through capability wrappers
3. **Operational Boundaries**: Defining permitted operations through capability interfaces
4. **Audit and Accountability**: Tracking capability usage through wrapper objects
5. **Dynamic Capability Sharing**: Enabling controlled delegation of capabilities

## Core Capability Concepts

```racket
;; A capability is a procedure that grants authority to perform operations
(struct capability (impl)
  #:constructor-name make-capability
  #:property prop:procedure (struct-field-index impl))
```

Instead of defining capabilities as static permission tokens, we define them as procedures that can be invoked to perform their authorized operations. This approach provides several benefits:

- Capabilities can be passed as ordinary references
- The interface of the capability defines what operations are permitted
- Capabilities can be attenuated by wrapping them in new procedures
- Revocation can be implemented through indirection
- Composition of capabilities creates new capabilities

### Example: Basic Capability Usage

```racket
;; Create a file-read capability
(define (make-file-read-capability path)
  (make-capability
   (λ (op . args)
     (case op
       [(read) (apply file->string path args)]
       [else (error "Operation not permitted")]))))

;; Using the capability
(define read-config (make-file-read-capability "config.json"))
(read-config 'read) ; => Returns the file contents
(read-config 'write "data") ; => Error: Operation not permitted
```

## Capability Types

Unlike the original design with a static hierarchy, capabilities are defined in terms of the operations they permit:

### Filesystem Capabilities

```racket
;; Read-only file capability
(define (make-file-read-cap path)
  (make-capability
   (λ (op . args)
     (case op
       [(read) (file->string path)]
       [(exists?) (file-exists? path)]
       [(size) (file-size path)]
       [else (error "Operation not permitted")]))))

;; Read-write file capability
(define (make-file-write-cap path)
  (make-capability
   (λ (op . args)
     (case op
       [(read) (file->string path)]
       [(write) (with-output-to-file path #:exists 'replace
                  (λ () (display (car args))))]
       [(append) (with-output-to-file path #:exists 'append
                   (λ () (display (car args))))]
       [(delete) (delete-file path)]
       [else (error "Operation not permitted")]))))
```

### Network Capabilities

```racket
;; HTTP client capability with domain restrictions
(define (make-http-client-cap allowed-domains)
  (make-capability
   (λ (op url . args)
     (case op
       [(get)
        (if (domain-allowed? url allowed-domains)
            (http-get url)
            (error "Domain not permitted"))]
       [(post)
        (if (domain-allowed? url allowed-domains)
            (apply http-post url args)
            (error "Domain not permitted"))]
       [else (error "Operation not permitted")]))))
```

### Shell Capabilities

```racket
;; Restricted shell capability
(define (make-shell-cap allowed-commands)
  (make-capability
   (λ (op command . args)
     (case op
       [(exec)
        (if (command-allowed? command allowed-commands)
            (apply system* command args)
            (error "Command not permitted"))]
       [else (error "Operation not permitted")]))))
```

## Capability Attenuation

A key benefit of object capabilities is the ability to create attenuated versions of capabilities:

```racket
;; Create a read-only view of a read-write capability
(define (make-read-only-cap cap)
  (make-capability
   (λ (op . args)
     (case op
       [(read exists? size) (apply cap op args)]
       [else (error "Operation not permitted")]))))

;; Limit a shell capability to a single command
(define (make-single-command-cap shell-cap command)
  (make-capability
   (λ (op . args)
     (if (eq? op 'exec)
         (apply shell-cap 'exec command args)
         (error "Operation not permitted")))))
```

## Revocable Capabilities

One of the most powerful patterns in capability-based security is revocation:

```racket
;; Create a revocable wrapper around any capability
(define (make-revocable-cap cap)
  (define active? #t)
  (define (revoke) (set! active? #f))
  
  (values
   ;; The wrapped capability
   (make-capability
    (λ (op . args)
      (if active?
          (apply cap op args)
          (error "Capability has been revoked"))))
   ;; The revoker
   (make-capability
    (λ ()
      (revoke)))))

;; Example usage
(define-values (limited-shell revoker) 
  (make-revocable-cap (make-shell-cap '("ls" "cat"))))

(limited-shell 'exec "ls" "-la") ; Works
(revoker) ; Revoke access
(limited-shell 'exec "ls" "-la") ; Error: Capability has been revoked
```

## Resource-Limited Capabilities

Resources can be managed by wrapping capabilities with constraints:

```racket
;; Create a capability with a usage limit
(define (make-limited-use-cap cap max-uses)
  (define uses 0)
  (make-capability
   (λ (op . args)
     (if (< uses max-uses)
         (begin
           (set! uses (add1 uses))
           (apply cap op args))
         (error "Usage limit exceeded")))))

;; Create a capability with a rate limit
(define (make-rate-limited-cap cap ops-per-minute)
  (define usage-history '())
  (define (within-limit?)
    (define now (current-seconds))
    (define cutoff (- now 60))
    (set! usage-history 
          (filter (λ (time) (> time cutoff)) usage-history))
    (< (length usage-history) ops-per-minute))
  
  (make-capability
   (λ (op . args)
     (if (within-limit?)
         (begin
           (set! usage-history 
                 (cons (current-seconds) usage-history))
           (apply cap op args))
         (error "Rate limit exceeded")))))
```

## Audit and Logging

Auditing can be implemented through capability wrappers:

```racket
;; Create an audited capability
(define (make-audited-cap cap audit-log user-id)
  (make-capability
   (λ (op . args)
     (define result (apply cap op args))
     (audit-log-append! 
      audit-log
      (hash 'user user-id
            'operation op
            'args args
            'timestamp (current-seconds)))
     result)))
```

## Signed Capabilities in Context Messages

To prevent privilege escalation attacks while maintaining llm-md's file-centric approach, capabilities are defined in context messages but protected by cryptographic signatures.

### Granular Capability Model

Capabilities are requested **on-demand** when agents need specific tools, with each capability grant being **atomically signed** and **self-contained**.

#### Capability Inheritance Hierarchy

```
.llmdrc (project-level) 
    ↓ inherits/overrides
file context message (file-level)
    ↓ runtime requests  
agent capability requests (session-level)
```

#### Atomic Capability Format

Each capability is individually signed and self-contained:

```toml
### context >>>
lang = "llm-md"
model = "anthropic:claude-3-sonnet"

# Individual capability grants - each separately signed
[[capability]]
name = "file-read"
scope = ["."]
signature = "ed25519:A1B2C3D4..."
signer = "hugo" 
timestamp = 1735123456
granted-to = "analysis.md"

[[capability]]  
name = "http-client"
scope = ["api.openai.com"]
signature = "ed25519:E5F6G7H8..."
signer = "hugo"
timestamp = 1735123567  
granted-to = "analysis.md"
```

#### Project-Level Capabilities (.llmdrc)

```toml
# .llmdrc - project defaults
[capabilities.defaults]
# Pre-approved capabilities available to all files
file-read = ["."] 
signature = "ed25519:..."
signer = "hugo"

[capabilities.restrictions]  
# Maximum capabilities that can be granted in this project
max-file-write = ["src/", "docs/", "output/"]
max-shell-exec = ["ls", "cat", "grep", "git"]
forbidden = ["file-delete", "shell-exec:rm"]
```

### Security Properties

- **Non-forgeable**: Agents can read capabilities but cannot create valid signatures
- **File-bound**: Signatures include the file path, preventing capability transplanting
- **Temporal**: Timestamps prevent replay of old capability grants
- **Traceable**: Signer identity enables audit trails

### Trusted Key Management

The system uses a hybrid trust model combining project-based and user-based trust anchors:

```toml
# .llm-md/trusted-keys.toml
[project-authority]
name = "Hugo's LLM-MD Project"
root-key = "ed25519:A2B4C6D8E..."

[trusted-signers]
hugo = "ed25519:A2B4C6D8E..."
alice = "ed25519:F3E5A7B9C..."  # Collaborator key
bot-ci = "ed25519:D1E2F3G4H..."  # CI system key

[delegation]
# hugo can delegate limited capabilities
hugo.can-delegate = ["file-read", "http-client"]
# alice can only sign her own files
alice.can-delegate = []
```

### On-Demand Capability Requests

Agents request specific tools as needed, triggering individual capability checks:

```markdown
### agent >>> research-assistant
I need to analyze the project structure.

### tool-request >>>
tool = "file-search"
args = ["src/", "*.py"]  
justification = "Search Python files to understand project structure"

### system >>>  
Tool 'file-search' requires capability: file-read:src/
No matching capability found. Requesting user approval...

### capability-request >>>
tool = "file-search"
capability = "file-read:src/"
justification = "Search Python files to understand project structure"
auto-approve = false

### user >>>
Approved.

### capability-grant >>>
[[capability]]
name = "file-read"
scope = ["src/"]
signature = "ed25519:A1B2C3..."
signer = "hugo"
timestamp = 1735125678
granted-to = "research.md"
session-only = true

### system >>>
Capability granted. Executing tool 'file-search'...

### agent >>> research-assistant  
Found 23 Python files. The project has modules for data processing, API handlers, and utilities.
```

### CLI Integration

```bash
# Initialize project with capability infrastructure
llm-md init-keys                    # Generate user keypair
llm-md init-project                 # Create .llmdrc with default restrictions

# Pre-approve capabilities for a file (optional)
llm-md grant-capability analysis.md file-read:src/
llm-md grant-capability analysis.md http-client:api.openai.com

# Trust management
llm-md trust-key alice.pub --project-scope
llm-md list-trusted-keys

# Runtime with automatic capability requests
llm-md run analysis.md               # Prompts for each tool that needs capabilities
llm-md run analysis.md --auto-approve file-read,http-client  # Pre-approve certain types
llm-md run analysis.md --deny-all    # Run with no capability requests (safe mode)

# Audit and inspection
llm-md list-capabilities analysis.md # Show all granted capabilities
llm-md verify-signatures analysis.md # Check capability signature validity
```

## Integration with llm-md

The capability system integrates with llm-md's existing architecture:

### Context Parser Integration

```racket
;; Extend context-message to include capability grants
(struct context-message message ([toml-data #:mutable]
                                 [capability-grants #:mutable]))

;; Individual capability grant structure
(struct capability-grant ([name #:immutable]
                          [scope #:immutable] 
                          [signature #:immutable]
                          [signer #:immutable]
                          [timestamp #:immutable]
                          [granted-to #:immutable]
                          [session-only #:immutable]))

;; Parse context with individual capability verification
(define (parse-context-with-capabilities content file-path)
  (define ctx-msg (parse-context-message content))
  (define raw-caps (hash-ref (context-message-toml-data ctx-msg) "capability" '()))
  (define verified-caps 
    (filter-map (λ (cap) (verify-individual-capability cap file-path)) raw-caps))
  (set-context-message-capability-grants! ctx-msg verified-caps)
  ctx-msg)

;; Verify each capability grant individually  
(define (verify-individual-capability cap-data file-path)
  (define cap-content (format "~a:~a" (hash-ref cap-data "name") (hash-ref cap-data "scope")))
  (define signature (hash-ref cap-data "signature"))
  (define timestamp (hash-ref cap-data "timestamp"))
  (define signature-input (string-append cap-content file-path (number->string timestamp)))
  
  (if (verify-signature signature signature-input)
      (capability-grant (hash-ref cap-data "name")
                       (hash-ref cap-data "scope")
                       signature
                       (hash-ref cap-data "signer")
                       timestamp
                       file-path
                       (hash-ref cap-data "session-only" #f))
      #f))
```

### Tool Integration with On-Demand Capabilities

```racket
;; Tool-centric capability checking
(struct tool-request message ([tool #:immutable]
                              [args #:immutable]
                              [justification #:immutable]))

(struct capability-check-result ([required-cap #:immutable]
                                 [available? #:immutable]
                                 [needs-approval? #:immutable]))

;; Check if tool execution requires capabilities
(define (check-tool-capabilities tool-name args context)
  (define required-cap (tool-required-capability tool-name args))
  (define available-caps (get-available-capabilities context))
  (define has-cap? (capability-available? required-cap available-caps))
  
  (capability-check-result required-cap 
                          has-cap?
                          (not has-cap?)))

;; Execute tool with capability enforcement  
(define (execute-tool-with-capabilities tool-name args context)
  (define check-result (check-tool-capabilities tool-name args context))
  (cond 
    [(capability-check-result-available? check-result)
     ;; Execute directly - capability already granted
     (execute-tool tool-name args)]
    [(capability-check-result-needs-approval? check-result)
     ;; Request user approval for capability
     (request-capability-approval tool-name 
                                  (capability-check-result-required-cap check-result)
                                  context)]
    [else 
     (error "Tool execution blocked: ~a" tool-name)]))

;; Extended message parsing for tool requests  
(define (parse-message type content)
  (case type
    [(context) (parse-context-with-capabilities content (current-file-path))]
    [(tool-request) (parse-tool-request content)]
    [(capability-request) (parse-capability-request content)]
    [(capability-grant) (parse-individual-capability-grant content)]
    [else (original-parse-message type content)]))
```

### Tool Integration

```racket
;; Tool wrapper that requires capabilities
(define (make-capability-tool tool-fn required-caps)
  (λ (args #:agent agent #:context context)
    (if (agent-has-capabilities? agent required-caps context)
        (tool-fn args #:agent agent #:context context)
        (error "Agent lacks required capabilities"))))
```

### Agent Integration

```racket
;; Create an agent with context-derived capabilities
(define (make-agent spec context)
  (define verified-caps (context-message-verified-capabilities context))
  (struct-copy agent (make-base-agent spec)
               [capabilities verified-caps]))

;; Runtime capability requests
(define (handle-capability-request req context)
  (if (interactive-mode?)
      (prompt-user-for-approval req context)
      (error "Capability request denied: not in interactive mode")))
```

## Capability Registry

```racket
;; Capability registry for system-wide management
(define capability-registry
  (let ([registry (make-hash)])
    (λ (cmd . args)
      (case cmd
        [(register)
         (hash-set! registry (car args) (cadr args))]
        [(lookup)
         (hash-ref registry (car args) #f)]
        [(list)
         (hash-keys registry)]
        [else (error "Unknown registry command")]))))

;; Register standard capabilities
(capability-registry 'register 'fs-read
                     (make-file-read-cap "."))
```

## Capability Contexts

Capabilities can be grouped into contexts for easier management:

```racket
;; Define a capability context
(define (make-capability-context name caps)
  (make-capability
   (λ (cmd . args)
     (case cmd
       [(get-name) name]
       [(get-capabilities) caps]
       [(has-capability?)
        (member (car args) caps)]
       [else (error "Invalid context operation")]))))

;; Example contexts
(define safe-mode-context
  (make-capability-context
   'safe-mode
   (list (make-file-read-cap ".")
         (make-http-client-cap '()))))

(define development-context
  (make-capability-context
   'development
   (list (make-file-read-cap ".")
         (make-file-write-cap ".")
         (make-http-client-cap '("api.openai.com" "api.anthropic.com"))
         (make-shell-cap '("ls" "cat" "grep")))))
```

## Usage Examples

### Safe Mode Example

```markdown
### context >>>
lang = "llm-md"
model = "anthropic:claude-3-haiku"

# No pre-approved capabilities - all requests go to user

### agent >>> research-bot
I need to analyze the project structure.

### tool-request >>>
tool = "file-search"
args = [".", "*.py"]
justification = "Find all Python files to understand project structure"

### system >>>
Tool 'file-search' requires capability: file-read:.
Requesting user approval...

### capability-request >>>
tool = "file-search" 
capability = "file-read:."
justification = "Find all Python files to understand project structure"

### user >>>
Approved.

### capability-grant >>>
[[capability]]
name = "file-read"
scope = ["."]
signature = "ed25519:A1B2C3..."
signer = "hugo"
timestamp = 1735123456
granted-to = "analysis.md"
session-only = true

### agent >>> research-bot
Found 15 Python files. The project has a clear structure with separate modules for data processing and API handling.

Now I need to create a summary file.

### tool-request >>>
tool = "file-write"
args = ["summary.md", "# Project Analysis\n..."]
justification = "Save analysis results to file"

### system >>>
Tool 'file-write' requires capability: file-write:.
Requesting user approval...

### user >>>
Denied. Please provide the summary in your response instead.

### agent >>> research-bot
# Project Analysis

Based on my review of the 15 Python files...
```

### Development Agent Example

```markdown
### context >>>
lang = "llm-md"
model = "anthropic:claude-3-opus"

# Pre-approved capabilities from .llmdrc defaults
[[capability]]
name = "file-read"
scope = ["."]
signature = "ed25519:D1E2F3..."
signer = "hugo"
timestamp = 1735123000
granted-to = "dev-task.md"

[[capability]]  
name = "file-write"
scope = ["src/", "docs/", "output/"]
signature = "ed25519:G4H5I6..."
signer = "hugo"
timestamp = 1735123000
granted-to = "dev-task.md"

### agent >>> dev-assistant
I'll analyze the codebase and run the test suite.

### tool-request >>>
tool = "file-search"
args = ["src/", "*.py"]

### system >>>
Tool 'file-search' uses capability: file-read:src/
Capability available. Executing tool...

### tool-request >>>
tool = "shell-exec"
args = ["python", "-m", "pytest", "tests/"]

### system >>>
Tool 'shell-exec' requires capability: shell-exec:python,-m,pytest
No matching capability found. Requesting approval...

### capability-request >>>
tool = "shell-exec"
capability = "shell-exec:python,-m,pytest"
justification = "Run test suite to verify code quality"

### user >>>
Approved.

### capability-grant >>>
[[capability]]
name = "shell-exec"
scope = ["python", "-m", "pytest"]  
signature = "ed25519:J7K8L9..."
signer = "hugo"
timestamp = 1735123456
granted-to = "dev-task.md"
session-only = true

### agent >>> dev-assistant
Analysis complete. Created new module at src/analytics.py and all tests pass.
```

### Interactive Capability Grant Example

```markdown
### context >>>
lang = "llm-md"
model = "anthropic:claude-3-sonnet"

[capabilities]
file-read = ["."]

[capabilities.signature]
signer = "alice"
signature = "ed25519:..."
timestamp = 1735123456

### agent >>> code-reviewer
I need to perform a comprehensive security analysis but require additional capabilities.

### capability-request >>>
requested = ["shell-exec:npm,audit", "http-client:registry.npmjs.org", "file-write:security-report/"]
justification = "Security audit requires running npm audit, checking package registry, and generating report"
scope = "session"

### user >>>
Approved for this security audit session.

### capability-grant >>>
[capabilities]
shell-exec = ["npm", "audit"]
http-client = ["registry.npmjs.org"]
file-write = ["security-report/"]

[capabilities.signature]
signer = "alice"
signature = "ed25519:B2C4D6E8F..."
timestamp = 1735123567
scope = "session"

### agent >>> code-reviewer
Perfect! Running npm audit and generating comprehensive security report...
```

## Migration Path

### Phase 1: Cryptographic Infrastructure

```racket
;; Implement key management and signature verification
(define (init-user-keypair)
  (define-values (private-key public-key) (generate-ed25519-keypair))
  (save-user-keys private-key public-key))

(define (sign-capabilities caps file-path)
  (define caps-hash (hash-toml-data caps))
  (define signature-input (string-append caps-hash file-path (number->string (current-seconds))))
  (ed25519-sign signature-input (load-user-private-key)))

;; Add signature verification to context parser
(define (parse-context-message content file-path)
  (define parsed-toml (parse-toml content))
  (when (hash-has-key? parsed-toml "capabilities")
    (verify-capability-signature parsed-toml file-path))
  (context-message parsed-toml))
```

### Phase 2: Message System Extensions

```racket
;; Add new message types for capability requests/grants
(define (parse-message type content)
  (case type
    [(context) (parse-context-with-capabilities content (current-file-path))]
    [(capability-request) (parse-capability-request content)]
    [(capability-grant) (parse-capability-grant content)]
    [else (original-parse-message type content)]))

;; Implement interactive capability approval
(define (handle-capability-request req)
  (display-capability-request req)
  (if (user-approves?)
      (generate-capability-grant req)
      (error "Capability request denied")))
```

### Phase 3: Full Integration

```racket
;; All agent operations check capabilities
(define (invoke-agent-tool tool-name args)
  (define required-caps (tool-required-capabilities tool-name))
  (define agent-caps (current-agent-capabilities))
  (unless (capabilities-subset? required-caps agent-caps)
    (error "Insufficient capabilities for tool: ~a" tool-name))
  (apply (lookup-tool tool-name) args))

;; CLI commands for capability management
;; llm-md sign-capabilities file.md --grant file-read:src/
;; llm-md trust-key alice.pub --project-scope
;; llm-md run file.md --interactive-capabilities
```

## Conclusion

This capability system provides a secure, user-centric approach to managing permissions in llm-md that solves the privilege escalation problem while preserving the file-centric architecture. By combining cryptographic signatures with interactive capability requests, we achieve both security and usability.

The key advantages of this approach include:

1. **Cryptographically secure** - Capabilities cannot be forged by agents
2. **File-centric design** - All state remains within llm-md files
3. **Interactive consent** - Users explicitly approve capability requests
4. **Fine-grained control** - Capabilities can be precisely scoped and time-limited
5. **Trust flexibility** - Support for individual, project, and delegated trust models
6. **Audit transparency** - All capability grants are signed and traceable

**Security Properties Achieved:**
- **Non-repudiation**: All capability grants are cryptographically signed
- **Privilege containment**: Agents cannot escalate their own privileges  
- **Temporal bounds**: Capabilities can be session-limited or time-expired
- **Accountability**: Full audit trail of who granted what capabilities when

This specification provides a complete framework for secure capability management in llm-md that maintains the tool's philosophical commitment to self-contained, readable files while providing enterprise-grade security controls.
