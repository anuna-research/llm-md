# AGENT.md

## Build & Development Commands

**Build**: `raco exe -o llm-md main.rkt` - Build executable from main.rkt  
**Test All**: `raco test src/` - Run all unit tests  
**Test Single**: `raco test src/path/to/test.rkt` - Run specific test file  
**Format**: `raco fmt -i <file.rkt>` - Format Racket source files  
**Install Deps**: `raco pkg install --auto` - Install dependencies from info.rkt  
**Docs**: `./scripts/make-docs.sh` - Generate HTML, PDF, text, markdown docs
**Audio**: `sounds/` directory contains error.wav and completion.wav for musical feedback

## Architecture

**Core**: LLM-MD DSL interpreter in Racket with parser → AST → evaluator pipeline  
**Parser**: `src/parser/` (lexer.rkt → parser.rkt → ast.rkt) using parser-tools  
**Interpreter**: `src/interpreter/` handles evaluation, agents, commands, patches  
**Agents**: `src/interpreter/agents.rkt` multi-agent conversation orchestration  
**LLMs**: `src/llms/` provider-agnostic API layer with built-in and custom providers  
**Entry Points**: `main.rkt` (library API), `src/cli.rkt` (CLI interface)  
**Testing**: Unit tests in `tests/` directory, embedded tests via `module+ test`

## Code Style

**Naming**: Use kebab-case for functions/variables, predicates end with `?`, converters use `->`, destructive functions end with `!`  
**Documentation**: Every function has `@function`, `@param`, `@returns`, `@example` annotations in Scribble format  
**Contracts**: Use `racket/contract` for all public functions with `(provide (contract-out [...]))`  
**Structure**: File order: #lang, require, provide, documentation, implementation, `(module+ test ...)`  
**Formatting**: 2-space indentation, 80-100 char lines, align arguments with open parenthesis  
**Data**: Use lists for sequential, vectors for random access, hash tables for key-value, structs for domain objects  
**Error Handling**: Use `with-handlers`, `maybe/c` for fallible functions, validate inputs early  
**Testing**: Use `(module+ test ...)` submodules, test normal/edge/error cases with rackunit
