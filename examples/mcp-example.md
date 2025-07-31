# MCP Integration Example

This example demonstrates how to use Model Context Protocol (MCP) servers with llm-md.

### context >>>

```toml
# MCP Configuration
[mcp]
enabled = true
timeout = 30

# File system server for accessing local files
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

# Web search server (example of websocket transport)
[mcp.servers.web-search]
enabled = false
url = "ws://localhost:3000/mcp"

[mcp.servers.web-search.transport]
type = "websocket"
```

### user >>>

List available resources from the file server:

{{@file-server $ list-resources}}

Read a specific file:

{{@file-server $ read-resource file:///path/to/file.txt}}

List available tools from git server:

{{@git-server $ list-tools}}

Call a git tool to get repository status:

{{@git-server $ call-tool git-status}}

### assistant >>>

I'll demonstrate the MCP commands. Based on the configuration, we have several MCP servers available:

1. **file-server**: For accessing local filesystem resources
2. **git-server**: For Git repository operations
3. **web-search**: For web search capabilities (disabled in this example)

The commands you've used will:

- `{{@file-server $ list-resources}}` - List all files and directories available through the file server
- `{{@file-server $ read-resource file:///path/to/file.txt}}` - Read the contents of a specific file
- `{{@git-server $ list-tools}}` - Show available Git-related tools
- `{{@git-server $ call-tool git-status}}` - Execute the git status tool

These MCP commands integrate seamlessly with llm-md's existing command syntax, allowing you to access external resources and tools as part of your LLM conversations.

### user >>>

Can you show me how to configure MCP servers in different ways?

### assistant >>>

Certainly! Here are different ways to configure MCP servers:

## 1. Global Configuration (in ~/.llmmdrc)

```toml
[mcp]
enabled = true
timeout = 30

# Stdio transport (most common)
[mcp.servers.file-server]
enabled = true
command = "npx"
args = ["@modelcontextprotocol/server-filesystem", "/home/user/documents"]

[mcp.servers.file-server.transport]
type = "stdio"

# Custom environment variables for the server process
[mcp.servers.file-server.env]
NODE_ENV = "production"
DEBUG = "mcp:*"
```

## 2. Context Message Configuration (in individual files)

```toml
[mcp]
enabled = true

# Project-specific file server
[mcp.servers.project-files]
enabled = true
command = "file-server"
args = ["./src", "./docs"]

[mcp.servers.project-files.transport]
type = "stdio"
```

## 3. WebSocket Transport Configuration

```toml
[mcp.servers.remote-service]
enabled = true
url = "wss://api.example.com/mcp"

[mcp.servers.remote-service.transport]
type = "websocket"
```

## 4. Server-Sent Events (SSE) Transport

```toml
[mcp.servers.sse-service]
enabled = true
url = "https://api.example.com/mcp/sse"

[mcp.servers.sse-service.transport]
type = "sse"
```

## 5. Environment Variable Configuration

You can also set MCP configuration through environment variables:

```bash
# Enable MCP
export MCP_ENABLED=true

# Configure servers as JSON
export MCP_SERVERS='{"file-server": {"command": "file-server", "args": ["./"], "transport": {"type": "stdio"}}}'
```

## Configuration Precedence

The configuration sources are merged with this precedence (highest to lowest):

1. Environment variables (set in the execution context)
2. Context message TOML (in individual .md files)
3. Global configuration (~/.llmmdrc)

This allows for flexible configuration where you can set global defaults and override them per-project or per-file as needed.
