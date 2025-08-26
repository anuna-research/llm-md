# Built-in Prompt Tool Specification for LLM-MD

## Overview

This specification defines the built-in `prompt` tool that enables LLM-MD to collect user input during agent execution. The tool follows established LLM-MD patterns for tool registration, operation wrappers, and channel-based organization, integrating seamlessly with agent loop constructs and the existing tools system.

## Current State Analysis

### Existing Infrastructure
- **CLI Tool**: [src/cli.rkt](file:///home/hugo/Code/llm-md/src/cli.rkt) provides comprehensive command-line interface with audio feedback, interactive features, and wizard support
- **Agent System**: [src/interpreter/agents.rkt](file:///home/hugo/Code/llm-md/src/interpreter/agents.rkt) implements multi-agent orchestration with state management and operation boundaries
- **Parser**: Supports complex AST structures including `agent-loop-chain` for iterative agent execution
- **Evaluation System**: Includes `eval-agent` for dynamic command execution within loops
- **Environment System**: Comprehensive variable and context management with TOML configuration support

### Agent Loop Architecture
The current agent system supports four operation types:
- `fan-out`: Concurrent execution of multiple agents
- `fan-in`: Collecting and combining results from multiple agents  
- `sequential`: Linear agent-to-agent communication with context passing
- `agent-loop`: Iterative execution with constraints and dynamic evaluation via `eval!`

## Proposed Human Interaction Interface

### 1. Prompt Tool Usage

The `prompt` tool enables user input collection using standard LLM-MD tool syntax:

```markdown
### context >>>
system = "You are coordinating a code review process"

### @reviewer >>> fan-out
Please review this code for security issues.

### @coordinator >>> 
{{proceed = @prompt:confirm $ "Should we proceed with the suggested changes?"}}

### @implementer >>> fan-in
Based on the review and human approval: {{@proceed}}, implement the changes.
```

### 2. Prompt Tool Operations

#### 2.1 Text Input (`@prompt:text` or `@prompt:cli:text`)

```markdown
### @coordinator >>>
{{language = @prompt:text $ "Enter your preferred language"}}

### @translator >>> 
Translate this text to {{@language}}.
```

#### 2.2 Confirmation Requests (`@prompt:confirm`)

```markdown
### @analyzer >>> fan-out
Analyze the security implications of this change.

### @coordinator >>>
{{proceed = @prompt:confirm $ "Apply security fix?"}}

### @patcher >>> fan-in
{{#if @proceed}}Apply the security patch{{/if}}
```

#### 2.3 Choice Selection with Custom Channel (`@prompt:slack:choice`)

```markdown
### @coordinator >>>
{{level = @prompt:slack:choice $ "Choose optimization level" --options=["conservative", "aggressive", "balanced"]}}

### @optimizer >>>
Use {{@level}} optimization strategy.
```

### 3. Technical Implementation

#### 3.1 Tool Registration Implementation

Following the established pattern from `src/tools/builtin.rkt`:

```racket
;; Prompt operation wrappers (follow existing pattern)
(define (prompt-text-wrapper args flags env)
  (unless (>= (length args) 1)
    (error 'prompt-text "Missing prompt message"))
  (define channel (hash-ref flags 'channel 'cli))
  (prompt-for-text (first args) channel flags env))

(define (prompt-confirm-wrapper args flags env)
  (unless (>= (length args) 1)
    (error 'prompt-confirm "Missing prompt message"))
  (define channel (hash-ref flags 'channel 'cli))
  (prompt-for-confirmation (first args) channel flags env))

(define (prompt-choice-wrapper args flags env)
  (unless (>= (length args) 1)
    (error 'prompt-choice "Missing prompt message"))
  (unless (hash-has-key? flags 'options)
    (error 'prompt-choice "Missing --options flag"))
  (define channel (hash-ref flags 'channel 'cli))
  (prompt-for-choice (first args) (hash-ref flags 'options) channel flags env))

;; Register prompt tool (add to register-builtin-tools!)
(register-tool! "prompt"
                (hash 'text prompt-text-wrapper
                      'confirm prompt-confirm-wrapper  
                      'choice prompt-choice-wrapper
                      'file prompt-file-wrapper
                      'multiline prompt-multiline-wrapper)
                #:version "1.0.0")

;; Set tool effects and metadata
(set-tool-effects! "prompt" '(interact-user))
(mark-tool-safe-mode-compatible! "prompt" #f) ; User interaction not safe in restricted mode
```

#### 3.2 Integration with Agent Loops and `eval!`

The prompt tool works powerfully with `eval!` for dynamic, conditional human interaction:

```markdown
### @controller >>> agent-loop
{{
  constraints = {max_iterations = 5, budget = 100}
}}

### eval! >>>
{{#if (> @iteration 3)}}
  {{continue = @prompt:confirm $ "Continue iteration {{@iteration}}? ({{@budget}} remaining)"}}
  {{#unless @continue}}
    @break
  {{/unless}}
{{/if}}

{{#if (< @budget 10)}}
  {{channel = @prompt:choice $ "Low budget warning! How to proceed?" --options=["continue", "pause", "abort"]}}
  {{#if (eq @channel "abort")}}
    @break
  {{else}}
  {{#if (eq @channel "pause")}}
    {{reason = @prompt:text $ "Reason for pause?"}}
    ;; Log pause reason: {{@reason}}
    @break
  {{/if}}
  {{/if}}
{{/if}}
```

This enables:
- **Conditional prompting** based on iteration state
- **Dynamic channel selection** based on context
- **Variable substitution** in prompts using loop variables
- **Flow control** (`@break`, `@continue`) based on human input

#### 3.3 Prompt Tool Operations

**CLI Operations (default channel):**
- **`@prompt:text`** or **`@prompt:cli:text`**: Free-form text input with validation
- **`@prompt:confirm`** or **`@prompt:cli:confirm`**: Yes/no confirmation (returns boolean)  
- **`@prompt:choice`** or **`@prompt:cli:choice`**: Select from predefined options
- **`@prompt:file`** or **`@prompt:cli:file`**: File path selection with sandbox validation
- **`@prompt:multiline`** or **`@prompt:cli:multiline`**: Multi-line text input

**Custom Channel Operations:**
- **`@prompt:slack:confirm`**: Confirmation via Slack
- **`@prompt:email:text`**: Text input via email
- **`@prompt:sms:choice`**: Choice selection via SMS  
- **`@prompt:webhook:json`**: JSON input via custom webhook

#### 3.4 Channel Architecture

**CLI as Default:**
CLI is the default channel, enabled with no configuration:

```markdown
### @coordinator >>>
{{proceed = @prompt:confirm $ "Proceed with deployment?"}}
```

**Channel-Based Operations:**
Custom channels are specified as part of the operation name:

```markdown
### context >>>
# Configure custom channels  
[prompt.channels.slack]
enabled = true
hook_function = "slack-hook"
webhook_url = "${SLACK_WEBHOOK_URL}"

[prompt.channels.email]  
enabled = true
hook_function = "email-hook"
smtp_server = "smtp.company.com"
username = "${EMAIL_USER}"

# Use channels via operation naming
### @coordinator >>>
{{result = @prompt:slack:confirm $ "Deploy now?"}}
{{backup = @prompt:email:text $ "Fallback reason?"}}
```

#### 3.5 CLI Integration

Extend the CLI to handle human agent interactions with multi-channel support:

```racket
;; In src/cli.rkt - enhanced human interaction handler
(define (handle-human-interaction agent-id interaction-spec channel-config env)
  (define prompt-text (substitute-variables 
                       (interaction-spec-prompt interaction-spec) env))
  (define interaction-type (interaction-spec-type interaction-spec))
  (define primary-channel (channel-config-primary-channel channel-config))
  
  ;; Try primary channel first, with backup fallback
  (with-handlers ([exn:fail:timeout? 
                   (λ (e) (try-backup-channels agent-id interaction-spec 
                                               channel-config env))])
    (send-interaction-request primary-channel interaction-type prompt-text)))

### 4. Prompt Tool Syntax

#### 4.1 Basic Prompt Tool Usage (CLI Default)

```markdown
# Simple CLI interaction (no configuration needed)
### @coordinator >>>
{{name = @prompt:text $ "Enter your name"}}

# CLI with validation and timeout using flags
### @coordinator >>>
{{name = @prompt:text $ "Enter your name" --timeout=30s --pattern="^[A-Za-z\s]{2,50}$"}}
```

#### 4.2 User-Defined Channel Usage

When custom channels are configured, specify the channel in the tool operation:

```markdown
### context >>>
# Define custom channels
[human_interaction.channels.slack]
enabled = true
hook_function = "slack-hook"
webhook_url = "${SLACK_WEBHOOK}"

[human_interaction.channels.email_alerts]
enabled = true
hook_function = "email-hook"
smtp_server = "smtp.company.com"

# Use CLI by default (shorthand syntax)
### @coordinator >>>
{{continue = @prompt:confirm $ "Continue processing?"}}

# Use custom channel (explicit channel in operation)
### @coordinator >>>
{{approved = @prompt:slack:confirm $ "Deploy to production?" --urgent}}
```

#### 4.3 Agent Loop Integration

```markdown
### @controller >>> agent-loop
{{
  constraints = {max_iterations = 10, timeout = "1h"}
}}

### @processor >>>
Processing batch {{@iteration}} of {{@total_batches}}

### @supervisor >>>
{{action = @prompt:choice $ "Action for batch {{@iteration}}?" --options=["continue", "pause", "abort", "skip"] --timeout=2m}}

### eval! >>>
{{#if (eq @action "abort")}}
  @break
{{else}}
{{#if (eq @action "pause")}}
  $ sleep 300  # Wait 5 minutes
{{else}}
{{#if (eq @action "skip")}}
  @continue
{{/if}}
{{/if}}
{{/if}}
```

#### 4.4 Dynamic Channel Selection with `eval!`

```markdown
### @analyzer >>>
Analysis complete. Risk level: {{@risk_level}}

### eval! >>>
{{#if (eq @risk_level "high")}}
  {{approval = @prompt:slack:confirm $ "HIGH RISK: Approve changes?" --urgent}}
{{else}}
{{#if (eq @risk_level "medium")}}
  {{approval = @prompt:confirm $ "Medium risk: Approve changes?"}}
{{else}}
  {{approval = true}} ;; Low risk: auto-approve
{{/if}}
{{/if}}

{{#if @approval}}
  next_action = "deploy"
{{else}}
  next_action = "review_required"
{{/if}}
```

#### 4.5 Human in Sequential Chains

```markdown
### @agent1 >>> sequential
Initial analysis complete.

### @human >>> sequential
{{human type="multiline" prompt="Review the analysis and provide feedback" result="feedback"}}

### @agent2 >>>
Incorporating feedback: {{@feedback}}
```

### 5. Interaction Flow Control

#### 5.1 Timeouts
- Default timeout: 5 minutes
- Configurable via `timeout` parameter
- Timeout behavior: use default value or fail gracefully

#### 5.2 Validation
- Type validation for input (e.g., file existence, choice options)
- Custom validation patterns for text input
- Retry mechanism for invalid input

#### 5.3 Interruption Handling
- Ctrl+C during human input should gracefully terminate
- Save partial agent chain state for resumption
- Option to skip human input with default values

### 6. Audio and Visual Feedback

#### 6.1 Audio Notifications
- Play attention sound when human input is required
- Different sounds for different interaction types
- Use existing sound infrastructure from [src/cli.rkt](file:///home/hugo/Code/llm-md/src/cli.rkt#L67-L134)

#### 6.2 Visual Indicators
- Clear prompts with context information
- Progress indicators showing position in agent chain
- Color coding for different interaction types

### 7. Configuration Options

#### 7.1 Global Settings
```markdown
### context >>>
human_interaction_timeout = "10m"
human_interaction_audio = true
human_interaction_skip_mode = false
```

#### 7.2 Per-Interaction Settings
```markdown
### @human[
    type="text", 
    prompt="Enter description",
    timeout="60s",
    default="No description",
    required=true,
    pattern="^[A-Za-z0-9\s]+$"
] >>>
description = {{@human_input}}
```

### 8. State Management

#### 8.1 Human Agent State
- Store interaction history with timestamps
- Cache previous inputs for similar prompts
- Track response times and patterns

#### 8.2 Chain Interruption and Resumption
- Serialize agent chain state before human interaction
- Support for resuming interrupted chains
- Recovery from crashes during human input

### 9. Error Handling

#### 9.1 Input Validation Errors
```racket
(with-handlers ([exn:fail:human-input? 
                 (λ (e) 
                   (log-error "Human input error: ~a" (exn-message e))
                   (retry-human-input agent-id interaction-spec env))])
  (handle-human-interaction agent-id interaction-spec env))
```

#### 9.2 Timeout Handling
- Graceful degradation with default values
- Option to pause chain execution
- Notification to user about timeout

### 10. Multi-Channel Communication Implementation

#### 10.1 Channel Handlers

```racket
;; Abstract channel interface
(define-interface channel<%>
  (send-message [message interaction-spec])
  (receive-response [timeout])
  (validate-response [response interaction-spec])
  (get-status))

;; CLI channel (default)
(define cli-channel%
  (class* object% (channel<%>)
    (define/public (send-message message spec)
      (display-prompt message (interaction-spec-type spec)))
    (define/public (receive-response timeout)
      (read-user-input-with-timeout timeout))
    (define/public (validate-response response spec)
      (validate-input response spec))
    (define/public (get-status) 'ready)))

;; SMS channel via Twilio
(define sms-channel%
  (class* object% (channel<%>)
    (init-field account-sid auth-token from-number to-number)
    (define/public (send-message message spec)
      (send-sms message from-number to-number))
    (define/public (receive-response timeout)
      (poll-sms-responses timeout))
    (define/public (validate-response response spec)
      (validate-input response spec))
    (define/public (get-status) 'ready)))

;; Email channel  
(define email-channel%
  (class* object% (channel<%>)
    (init-field smtp-server username password from-address to-address)
    (define/public (send-message message spec)
      (send-email message from-address to-address))
    (define/public (receive-response timeout)
      (poll-email-responses timeout))
    (define/public (validate-response response spec)
      (validate-input response spec))
    (define/public (get-status) 'ready)))
```

#### 10.2 User-Defined Channel Hook Functions

Users implement custom channels via hook functions that conform to the channel interface:

```racket
;; Hook function interface - users implement these four actions
(define (user-channel-hook action . args)
  (match action
    ['send-message (user-send-message args)]
    ['receive-response (user-receive-response args)]
    ['validate-response (user-validate-response args)]
    ['get-status (user-get-status)]))

;; Example 1: Slack channel hook function
(define (slack-hook action . args)
  (match action
    ['send-message
     (match-define (list message spec channel-config) args)
     (define webhook-url (hash-ref channel-config 'webhook_url))
     (define channel-id (hash-ref channel-config 'channel_id "#general"))
     (http-post webhook-url 
                (jsexpr->string (hash 'text message 'channel channel-id)))]
    ['receive-response
     (match-define (list timeout) args)
     (poll-slack-responses timeout)]
    ['validate-response
     (match-define (list response spec) args)
     (validate-input response spec)]
    ['get-status 'ready]))

;; Example 2: Email channel hook function  
(define (email-hook action . args)
  (match action
    ['send-message
     (match-define (list message spec channel-config) args)
     (send-smtp-email 
       (hash-ref channel-config 'smtp_server)
       (hash-ref channel-config 'from_address)
       (hash-ref channel-config 'to_address)
       message)]
    ['receive-response
     (match-define (list timeout) args)
     (poll-email-replies timeout)]
    ['validate-response
     (match-define (list response spec) args)
     (validate-input response spec)]
    ['get-status 'ready]))
```

#### 10.3 Configuration in Context

User-defined channel configuration using existing TOML support:

```markdown
### context >>>
# Global human interaction settings
[human_interaction]
default_timeout = "5m"
audio_notifications = true

# CLI is always available by default - no configuration needed

# User-defined custom channels
[human_interaction.channels.slack_ops]
enabled = true
hook_function = "slack-hook"
webhook_url = "${SLACK_WEBHOOK_URL}"
channel_id = "#operations"
timeout = "10m"

[human_interaction.channels.email_alerts]
enabled = true
hook_function = "email-hook"
smtp_server = "smtp.company.com"
port = 587
from_address = "llm-md@company.com"
to_address = "ops@company.com"
auth_user = "${EMAIL_USER}"
auth_pass = "${EMAIL_PASS}"

[human_interaction.channels.custom_webhook]
enabled = false
hook_function = "webhook-hook"
endpoint_url = "https://api.company.com/llm-notifications"
auth_header = "Bearer ${API_TOKEN}"
method = "POST"

# Users can define any number of custom channels
[human_interaction.channels.discord_bot]
enabled = true
hook_function = "discord-hook"
bot_token = "${DISCORD_BOT_TOKEN}"
channel_id = "123456789"
```

#### 10.4 Integration with Existing Tools

#### 10.4.1 CLI Commands
- `llm-md run --interactive file.md` - Enable human interaction
- `llm-md run --batch file.md` - Skip human interactions (use defaults)
- `llm-md run --channel sms file.md` - Use specific channel
- `llm-md resume chain-id` - Resume interrupted chain
- `llm-md test-channels` - Test all configured channels

#### 10.4.2 File Format Integration
- Human interactions stored in cost metadata with channel information
- Input history preserved in agent state with timestamps and channel source
- Reproducible execution with saved inputs and channel fallback logs
- Variable substitution in prompts using existing template system

### 11. Example Use Cases

#### 11.1 Production Deployment with Custom Channels
```markdown
### context >>>
[human_interaction.channels.slack_ops]
enabled = true
hook_function = "slack-hook"
webhook_url = "${SLACK_WEBHOOK}"
channel_id = "#deployments"

[human_interaction.channels.pager_duty]
enabled = true
hook_function = "pagerduty-hook"
integration_key = "${PAGERDUTY_KEY}"

### @pre_deploy_checker >>> fan-out
Run all pre-deployment tests and security scans.

### @infrastructure_validator >>>
Validate infrastructure capacity and dependencies.

# Use CLI by default for routine interactions  
### @human >>> fan-in
{{human type="choice" 
        prompt="Deploy {{@app_name}} v{{@version}} to production?"
        options=["deploy", "abort", "rollback_first"]
        result="deploy_decision"
        timeout="10m"}}

### @deployment_controller >>> agent-loop
{{
  constraints = {max_iterations = 5, timeout = "30m"}
}}

### eval! >>>
{{#if (eq @deploy_decision "abort")}}
  @break
{{else}}
{{#if (eq @deploy_decision "rollback_first")}}
  $ kubectl rollout undo deployment/{{@app_name}}
{{/if}}
{{/if}}

### @deployer >>>
{{#if (eq @deploy_decision "deploy")}}
Deploy {{@app_name}} version {{@version}}
{{/if}}

### @health_checker >>>
Monitor deployment health for 5 minutes.

# Use custom channel for critical alerts
### @human >>>
{{human type="confirm"
        prompt="Deployment phase {{@iteration}} complete. Continue?"
        result="continue_deployment"
        timeout="2m"
        channel="pager_duty"}}

### eval! >>>
{{#unless @continue_deployment}}
  @break
{{/unless}}
```

#### 11.2 Code Review Workflow with Multi-Channel
```markdown
### @code_analyzer >>> fan-out
Analyze this code for potential issues.

### @security_checker >>>
Check for security vulnerabilities.

### @human[
    type="choice", 
    options=["approve", "reject", "request_changes"],
    prompt="Review decision for PR #{{@pr_number}}?",
    channel="slack",
    timeout="4h"
] >>> fan-in
decision = {{@human_input}}

### @code_processor >>>
{{#if (eq @decision "approve")}}
Merge the code changes.
{{else}}
{{#if (eq @decision "request_changes")}}
### @human[
    type="multiline", 
    prompt="What changes are needed for PR #{{@pr_number}}?",
    channel="email"
] >>>
change_request = {{@human_input}}

Post review comments: {{@change_request}}
{{else}}
Reject PR #{{@pr_number}} with automated feedback.
{{/if}}
{{/if}}
```

#### 11.3 Advanced `eval!` with Dynamic Prompting
```markdown
### context >>>
[human_interaction.channels.mobile_push]
enabled = true
hook_function = "push-notification-hook"
device_token = "${MOBILE_DEVICE_TOKEN}"

[human_interaction.channels.slack_ops]
enabled = true
hook_function = "slack-hook"
webhook_url = "${SLACK_WEBHOOK}"

### @batch_controller >>> agent-loop
{{
  constraints = {max_iterations = 100, timeout = "24h"}
}}

### @batch_processor >>>
Processing batch {{@iteration}} of {{@total_batches}} ({{@progress}}% complete)

### eval! >>>
;; Dynamic channel selection based on progress and errors
{{#if (and (> @iteration 50) (< @error_count 5))}}
  {{status = @prompt:mobile_push:choice $ "Halfway through processing ({{@progress}}%)" --options=["continue", "pause_1h", "abort"] --timeout=30m}}
{{else}}
{{#if (>= @error_count 5)}}
  {{status = @prompt:slack_ops:choice $ "ERROR THRESHOLD REACHED ({{@error_count}} errors). Action needed!" --options=["continue", "debug", "abort"] --urgent}}
{{else}}
{{#if (> @iteration 90)}}
  {{status = @prompt:confirm $ "Final stretch ({{@progress}}%). Continue to completion?"}}
{{else}}
  {{status = "continue"}} ;; Auto-continue for early iterations
{{/if}}
{{/if}}
{{/if}}

;; Handle responses
{{#if (eq @status "abort")}}
  ;; Log abort reason
  {{reason = @prompt:text $ "Reason for aborting?"}}
  ;; Abort with reason: {{@reason}}
  @break
{{else}}
{{#if (eq @status "pause_1h")}}
  $ sleep 3600
{{else}}
{{#if (eq @status "debug")}}
  {{debug_action = @prompt:slack_ops:choice $ "Debug action?" --options=["dump_logs", "restart_batch", "continue_anyway"]}}
  {{#if (eq @debug_action "dump_logs")}}
    $ tail -100 /var/log/batch-processor.log
  {{else}}
  {{#if (eq @debug_action "restart_batch")}}
    {{iteration = 1}}
    {{error_count = 0}}
  {{/if}}
  {{/if}}
{{/if}}
{{/if}}
{{/if}}
```

### 12. Implementation Phases

#### Phase 1: Core Human Agent Support
- Implement `@human` agent type with basic interaction types (text, confirm, choice)
- Integrate with existing agent loop constructs (`fan-out`, `fan-in`, `sequential`, `agent-loop`)
- CLI channel implementation with existing audio feedback system
- Integration with `eval!` agent for dynamic flow control
- Basic timeout and validation support

#### Phase 2: User-Defined Channel Infrastructure
- Abstract channel interface and hook function system
- Hook function loader and registration mechanism
- Channel configuration validation and testing
- Error handling and fallback for failed custom channels
- Documentation and examples for common channel types (SMS, email, Slack, etc.)

#### Phase 3: Advanced Features
- File and code input types with sandbox validation
- JSON schema validation for structured input
- Context variable substitution in prompts (leveraging existing template system)
- Integration with TOML configuration system
- Chain interruption/resumption with agent state persistence

#### Phase 4: Enhanced UX and Monitoring
- Visual progress indicators showing agent loop position
- Channel testing and health monitoring (`llm-md test-channels`)
- Batch mode with intelligent defaults
- Audit logging and interaction history
- Performance metrics and timeout escalation
- Integration with existing cost tracking and metadata systems

## Security Considerations

1. **Input Sanitization**: All human input must be sanitized before use in agent contexts, especially when using variable substitution
2. **File Access Control**: File selection prompts must respect existing sandbox boundaries and security constraints
3. **Channel Security**: Each communication channel must implement appropriate authentication and encryption
4. **Credential Management**: Channel credentials should be stored securely using environment variables and existing secret management
5. **Timeout Enforcement**: Prevent indefinite hanging on human input with configurable timeouts and escalation
6. **Audit Logging**: Log all human interactions with timestamps, channels, and responses for security review
7. **Rate Limiting**: Prevent abuse of SMS/email channels with configurable rate limits
8. **Hook Function Security**: Custom hook functions should be sandboxed and validated

## Performance Implications

1. **Chain Execution**: Human interactions will increase total execution time, especially in agent-loop scenarios
2. **State Persistence**: Additional memory usage for storing interaction state and channel configurations
3. **Concurrency**: Human interactions in fan-out scenarios need careful coordination to avoid message flooding
4. **Resource Management**: Timeout mechanisms and channel pooling to prevent resource exhaustion
5. **Channel Latency**: Different channels have varying response times (CLI immediate, SMS/email delayed)
6. **Fallback Overhead**: Channel priority systems add complexity but improve reliability
7. **Integration Overhead**: Multi-channel support requires additional dependencies and configuration

## Compatibility with Existing Architecture

This specification leverages and extends existing LLM-MD components:
- **Parser Integration**: Builds on existing AST structures and TOML configuration parsing
- **Agent System**: Seamlessly integrates with current agent orchestration and state management
- **Environment System**: Uses existing variable substitution and context management
- **CLI Infrastructure**: Extends current CLI with multi-channel capabilities while maintaining backward compatibility
- **Evaluation System**: Integrates with `eval!` agent for dynamic flow control in agent loops
- **Error Handling**: Builds on existing exception handling and logging infrastructure

This specification provides a comprehensive framework for integrating human interaction into LLM-MD agent loops while maintaining the existing architecture's flexibility, power, and extending it with multi-channel communication capabilities.
