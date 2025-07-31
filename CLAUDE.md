# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build and Development Commands

### Core Commands
- `raco exe -o llm-md main.rkt` - Build executable from main.rkt
- `raco test src/` - Run all unit tests
- `raco fmt -i <file.rkt>` - Format Racket source files
- `./scripts/make-docs.sh` - Generate documentation in multiple formats (HTML, PDF, text, markdown)

### Installation and Package Management
- `raco pkg install --auto` - Install package dependencies from info.rkt
- `raco pkg update` - Update installed packages

### Documentation Generation
- `raco scribble --dest docs --dest-name tech-docs scribblings/index.scrbl` - Generate technical documentation
- `raco pollen render` (in pollen/ directory) - Generate user documentation

## Project Architecture

### Core Language Implementation
LLM-MD is a markdown-based DSL for AI agent conversations implemented in Racket. The architecture follows a classic interpreter pattern:

**Parser Pipeline**: `src/parser/lexer.rkt` → `src/parser/parser.rkt` → `src/parser/ast.rkt`
- Lexical analysis using parser-tools/lex
- Grammar parsing using parser-tools/yacc  
- AST construction for all language constructs

**Interpreter Pipeline**: `src/interpreter/evaluation.rkt` → `src/interpreter/interpreter.rkt`
- AST evaluation with environment management
- Agent chain execution (sequential `>>>`, fan-out `>>=`, fan-in `=>>`, loops `!>>`)
- Command processing (shell commands, variables, control flow)

### Key Modules

**Agent System** (`src/interpreter/agents.rkt`, `src/interpreter/agent-chain.rkt`, `src/interpreter/agent-loop.rkt`)
- Multi-agent conversation orchestration
- External agent file loading and composition
- Agent contracts and variable management for loops

**LLM Integration** (`src/llms/`)
- Provider-agnostic API layer (`api.rkt`)
- Built-in providers (`providers.rkt`) and custom provider system (`custom-providers.rkt`)
- Model metadata and capability management (`models.rkt`)

**Command Processing** (`src/interpreter/commands.rkt`)
- Shell command execution with output capture
- Variable assignment and manipulation
- Control flow statements (return, break, continue)

**Patch System** (`src/interpreter/patch.rkt`)
- Code patch generation and application
- Diff-based file modifications
- Revert capabilities

### Entry Points
- `main.rkt` - Library API with high-level functions
- `src/cli.rkt` - Command-line interface implementation

### Testing Strategy
- Unit tests in `tests/` directory organized by module
- Example files in `tests/examples/` for integration testing
- Parser-specific tests in `tests/parser-tests.rkt`

### Key Dependencies
- `parser-tools-lib` - Lexer and parser generation
- `toml` - TOML configuration parsing
- `http` - HTTP client for LLM APIs
- `rackunit` - Unit testing framework

## Development Workflow

### Pre-commit Hook
The repository uses `scripts/pre-commit.sh` which:
- Formats staged .rkt files with `raco fmt`
- Runs unit tests if src/ files are modified
- Automatically re-stages formatted files

### File Organization
- Agent definitions stored in `agents/` directory
- Example conversations in `examples/` directory  
- Documentation source in `scribblings/` (Scribble) and `pollen/` (Pollen)
- Build artifacts in `compiled/` directories (gitignored)