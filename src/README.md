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

## Testing

Each module includes comprehensive unit tests that can be run using:

```bash
raco test src/
```
