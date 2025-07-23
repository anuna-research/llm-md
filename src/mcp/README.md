# MCP (Model Context Protocol) Integration

This module provides integration between llm-md and the Model Context Protocol (MCP), allowing llm-md to connect to MCP servers and access external resources, tools, and prompts.

## Overview

The MCP integration enables llm-md to:
- Connect to MCP servers via stdio, WebSocket, or SSE transports
- Access external resources (files, databases, APIs, etc.)
- Execute tools provided by MCP servers
- Use prompts and templates from MCP servers
- Integrate MCP capabilities seamlessly with llm-md's existing command syntax

## Module Structure

### Core Modules

- **`types.rkt`** - Core MCP types and data structures
- **`client.rkt`** - MCP client implementation with session management
- **`config.rkt`** - Configuration loading and environment integration
- **`commands.rkt`** - Command interpretation and MCP command routing
- **`mcp.rkt`** - Main integration module that ties everything together

### Key Components

#### 1. Configuration System

MCP can be configured through multiple sources with the following precedence:
1. Environment variables (highest priority)
2. Context message TOML (per-file configuration)
3. Global configuration (~/.llmmdrc) (lowest priority)

#### 2. Command Syntax

MCP commands use the existing llm-md shell command syntax with the `@` prefix:

```markdown
{{@server-name $ operation arguments}}
```

Examples:
- `{{@file-server $ list-resources}}` - List available resources
- `{{@file-server $ read-resource file:///path/to/file.txt}}` - Read a file
- `{{@git-server $ call-tool git-status}}` - Call a git tool

#### 3. Transport Support

The integration supports three MCP transport types:
- **stdio** - Subprocess communication (most common)
- **websocket** - WebSocket connections
- **sse** - Server-Sent Events

## Configuration

### Global Configuration (~/.llmmdrc)

```toml
[mcp]
enabled = true
timeout = 30

# File system server
[mcp.servers.file-server]
enabled = true
command = "npx"
args = ["@modelcontextprotocol/server-filesystem", "/path/to/files"]

[mcp.servers.file-server.transport]
type = "stdio"

# Git repository server
[mcp.servers.git-server]
enabled = true
command = "npx" 
args = ["@modelcontextprotocol/server-git", "--repository", "/path/to/repo"]

[mcp.servers.git-server.transport]
type = "stdio"

# WebSocket server example
[mcp.servers.web-search]
enabled = false
url = "ws://localhost:3000/mcp"

[mcp.servers.web-search.transport]
type = "websocket"
```

### Context Configuration (in .md files)

```markdown
### context >>>

```toml
[mcp]
enabled = true

[mcp.servers.project-files]
enabled = true
command = "file-server"
args = ["./src", "./docs"]

[mcp.servers.project-files.transport]
type = "stdio"
```

### Environment Variables

```bash
export MCP_ENABLED=true
export MCP_SERVERS='{"file-server": {"command": "file-server", "args": ["./"], "transport": {"type": "stdio"}}}'
```

## Usage Examples

### Basic Resource Access

```markdown
### user >>>

List available files:
{{@file-server $ list-resources}}

Read a specific file:
{{@file-server $ read-resource file:///config.json}}
```

### Tool Execution

```markdown
### user >>>

Check git status:
{{@git-server $ call-tool git-status}}

Get repository information:
{{@git-server $ call-tool repo-info}}
```

### Prompt Templates

```markdown
### user >>>

Use a predefined prompt template:
{{@prompt-server $ get-prompt code-review {"language": "python", "file": "main.py"}}}
```

## Integration Points

### 1. Command Interpreter

The `interpret-command` function in `src/interpreter/commands.rkt` has been enhanced to detect MCP commands (shell commands with `@` prefix) and route them to the MCP handler.

### 2. Configuration Loading

The `evaluate-llm-md` function in `src/interpreter/evaluation.rkt` now loads MCP configuration during the evaluation setup phase and makes it available in the environment.

### 3. Environment Variables

MCP configuration is exposed as environment variables:
- `mcp-enabled` - Boolean indicating if MCP is enabled
- `mcp-timeout` - Connection timeout in seconds
- `mcp-servers-list` - List of configured server names
- `mcp-servers-config` - JSON string with detailed server configurations

## Error Handling

The MCP integration includes comprehensive error handling:
- Configuration parsing errors are logged but don't stop execution
- Connection failures are reported with meaningful error messages
- Invalid commands return error responses instead of crashing
- Timeout handling for unresponsive servers

## Testing

The integration includes test suites for each module:
- Type definitions and configuration parsing
- Client functionality and session management
- Command routing and result formatting
- Configuration merging and environment integration

## Future Enhancements

Potential future improvements:
- Real transport implementations (currently using mock sessions)
- Connection pooling and session reuse
- Server discovery and dynamic configuration
- Advanced error recovery and retry logic
- Performance monitoring and metrics
- Server capability negotiation

## Development Notes

### Mock Implementation

The current implementation uses mock sessions for testing and development. In a production environment, these would be replaced with actual transport implementations that communicate with real MCP servers.

### Thread Safety

The client uses parameter-based state management which is thread-safe within the context of a single llm-md evaluation. For multi-threaded environments, additional synchronization may be needed.

### Memory Management

Sessions are managed in a hash table and should be properly closed when no longer needed to prevent resource leaks.
