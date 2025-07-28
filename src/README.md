# LLM-MD Source Code Documentation

## Directory Structure

```
src/
├── interpreter/     # Core interpreter implementation
├── parser/         # Parser and lexer for LLM-MD syntax
└── llms/           # LLM provider integrations
```

## Interpreter Modules

### interpreter.rkt
The main interpreter module that coordinates parsing and execution of LLM-MD files. Handles file loading, AST interpretation, and execution flow.

### evaluation.rkt
Evaluates a parsed LLM-MD AST and produces a conversation struct. Handles system message extraction from TOML context, message evaluation, and conversation serialization.

### agents.rkt 
Implements agent-related functionality including:
- Agent state management
- Agent chain interpretation
- Agent operations (fan-out, fan-in, sequential)
- Agent context and history tracking

### agent-definitions.rkt
Handles agent resolution and configuration:
- Agent specification parsing and resolution
- Contract-based agent definitions with semantic types
- File-based and URL-based agent loading
- URN-based agent resolution
- Fallback agent creation with contract enhancement

### contracts.rkt
Implements the agent contract system:
- Contract parsing from TOML configuration
- Variable contract definitions and initialization
- Agent contract definitions with flexible configuration
- Contract enhancement and validation
- Protocol constraint management

### commands.rkt
Handles interpretation of LLM-MD commands including:
- Shell command execution
- Variable operations
- Control flow statements
- Expression evaluation

### context.rkt
Manages execution context including:
- Context creation and nesting
- Context variables and scope
- Context switching

### environment.rkt
Implements the variable environment system:
- Variable scoping
- Variable lookup and modification
- Environment chaining

### types.rkt
Core type definitions for the interpreter including:
- Environment structures
- Agent state structures 
- Execution context structures

### utils.rkt
Utility functions for:
- Error handling
- Logging
- Profiling
- Cache management
- Debug output

## Parser Modules

### parser.rkt
Main parser implementation using parser-tools/yacc:
- Grammar rules for LLM-MD syntax
- AST construction
- Error handling

### lexer.rkt
Lexical analyzer using parser-tools/lex:
- Token definitions
- Regular expressions for matching
- Token stream generation

### ast.rkt
Abstract Syntax Tree definitions:
- Node types for all language constructs
- Validation functions
- Helper functions for AST manipulation

## LLMs Modules

### api.rkt
LLM API client implementation:
- Request/response handling
- Conversation management
- Error handling

### models.rkt
Model definitions and metadata:
- Context windows
- Pricing information
- Capabilities
- Provider mappings

### providers.rkt
Provider-specific implementations:
- API configurations
- Rate limits
- Feature support
- Request formatting

### enhanced-providers.rkt
Bridges built-in and custom providers, applying model parameters to enhance provider capabilities.

### custom-providers.rkt
Enables dynamic registration of user-defined LLM providers and models with custom parameters.

### types.rkt
Type definitions for LLM interactions:
- Provider configurations
- Model metadata
- Error types
- Input/output specifications

### utils.rkt
LLM-related utilities:
- URN parsing and validation
- Cost estimation
- Capability checking
- Type validation

## Usage

The interpreter can be used both as a library and as a command-line tool:

```racket
;; As a library
(require "src/interpreter/interpreter.rkt")

(interpret-file "path/to/file.llm-md")

;; Command line
racket src/interpreter/interpreter.rkt path/to/file.llm-md
```

## Agent Contract System

LLM-MD provides a flexible agent contract system that allows defining agents in multiple ways with semantic type indicators and comprehensive configuration options.

### Agent Definition Types

Agents can be defined in contracts using a semantic `type` field:

#### 1. Inline Agents (`type = "inline"`)
Complete agent definition within the contract:

```toml
[contracts.agents.joker]
description = "Creates award winning jokes"
requires = ["feedback"]
provides = ["draft"]
type = "inline"
model = "urn:llm:anthropic:claude-sonnet-4-20250214"
system = "You are a comedian who tells excellent jokes"
parameters = { temperature = 0.9, max_tokens = 1000 }
```

#### 2. File-based Agents (`type = "file"`)
Agent defined in external LLM-MD file:

```toml
[contracts.agents.joker]
description = "File-based joke agent"
requires = ["feedback"]
provides = ["draft"]
type = "file"
source = "spec/joker.md"
```

#### 3. URL-based Agents (`type = "url"`)
Agent loaded from remote URL:

```toml
[contracts.agents.joker]
description = "Remote joke agent"
type = "url"
source = "https://example.com/agents/joker.md"
```

#### 4. URN-based Agents (`type = "urn"`)
Agent defined by model URN:

```toml
[contracts.agents.joker]
description = "URN-based agent"
type = "urn"
source = "urn:llm:openai:gpt-4"
```

### Type Inference

When no explicit `type` is specified, the system infers the type:
- `model` field present → `inline`
- `source` with `http://` or `https://` → `url`
- `source` with `urn:` → `urn`
- `source` with file path → `file`
- Otherwise → `default` (legacy behavior)

### Configuration Flexibility

All agent types support arbitrary configuration fields:
- `model`, `provider`, `system`, `parameters`
- Custom fields for specific use cases
- Provider-specific parameters
- Any future configuration options

### Contract Enhancement

All agents (regardless of type) receive contract enhancements:
- Variable requirements and provisions
- Constraint validation
- Protocol enforcement
- System message enhancement with contract metadata

### Legacy Support

The system maintains full backward compatibility:
- Variable-based agent references (`joker = "spec/joker.md"`)
- Simple contract-only definitions
- Fallback agent creation for undefined agents

## Testing

Each module includes comprehensive unit tests that can be run using:

```bash
raco test src/
```
