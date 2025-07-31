### context >>>
lang = "llm-md"
system = "You are an expert software specification writer"
model = "urn:llm:anthropic:claude-sonnet-4-20250214"
parameters = { temperature = 1, max_tokens = 22000, thinking = { type = "enabled", budget_tokens = 20000 } }
root-dir = "../"
context = "llm-md/corpus/context.md"
patch = true

### user >>>

Create a new technical specification document for a built-in tool repo map;

{{@tools}}

the purpose of the tool is to index a repo and provide relevant search context, by first parsing the AST and identifying the structure of the code, relationships between functions, and 

[](https://aider.chat/2023/10/22/repomap.html)
[](https://tree-sitter.github.io/tree-sitter/)
[](https://raw.githubusercontent.com/Aider-AI/aider/refs/heads/main/aider/repomap.py)

DO NOT WRITE ANY CODE


### @unknown >>>

# Technical Specification: Built-in Tool Repo Map

## Overview

This specification defines a new built-in tool called `repo-map` that provides intelligent repository indexing and search context functionality for the LLM-MD tools system. The tool analyzes code structure using AST parsing, identifies relationships between functions/modules, and provides relevant search context for development workflows.

## Architecture

### Tool Registration

The `repo-map` tool will be registered in the built-in tools registry with the following operations:

- `index` - Build/rebuild repository index
- `search` - Search for relevant code context
- `structure` - Show repository structure
- `dependencies` - Show dependency relationships
- `definitions` - Find symbol definitions
- `references` - Find symbol references

### Core Components

#### 1. AST Parser Integration

The tool will leverage existing AST parsing capabilities and extend them for multiple language support:

- **Racket**: Use existing `src/parser/parser.rkt` infrastructure
- **Multi-language**: Integrate Tree-sitter for broader language support
- **Language Detection**: Automatic language detection based on file extensions
- **Parser Registry**: Extensible parser system for adding new languages

#### 2. Repository Indexer

**Index Structure**:
```
repo-index/
├── symbols/           # Symbol definitions and references
├── dependencies/      # Inter-file dependencies
├── structure/         # Directory and file structure
├── metadata/          # File metadata (size, mtime, etc.)
└── search-index/      # Optimized search structures
```

**Index Data Model**:
- **Symbols**: Functions, classes, variables, constants
- **Relationships**: Calls, imports, inheritance, composition
- **Context**: Surrounding code, comments, documentation
- **Scope**: Module, namespace, class hierarchies

#### 3. Search Engine

**Search Capabilities**:
- **Semantic Search**: Find related functionality by purpose/behavior
- **Symbol Search**: Exact and fuzzy symbol matching
- **Context Search**: Find code that uses specific patterns
- **Dependency Search**: Find code that depends on specific modules/functions

**Ranking Algorithm**:
- **Relevance**: Match quality and context similarity
- **Frequency**: Usage patterns and call frequency
- **Recency**: Recently modified files get slight boost
- **Proximity**: Related symbols in same file/module

#### 4. Context Provider

**Context Types**:
- **Definition Context**: Function/class definitions with signatures
- **Usage Context**: Examples of how symbols are used
- **Dependency Context**: Related modules and their relationships
- **Documentation Context**: Comments, docstrings, README content

## Tool Operations

### `index` Operation

**Purpose**: Build or rebuild the repository index

**Signature**: `@repo-map:index $ [path] [--language=auto] [--force] [--exclude=patterns]`

**Parameters**:
- `path` (optional): Repository root path (default: current directory)
- `--language`: Target language filter (default: auto-detect)
- `--force`: Force rebuild of existing index
- `--exclude`: Comma-separated patterns to exclude

**Output**: Index statistics and completion status

**Implementation Strategy**:
1. Walk repository tree, respecting .gitignore and exclusion patterns
2. Detect file languages and select appropriate parsers
3. Parse files and extract symbols, relationships, documentation
4. Build search indices and dependency graphs
5. Store index data in efficient format (SQLite or custom binary format)

### `search` Operation

**Purpose**: Search for relevant code context

**Signature**: `@repo-map:search $ query [--type=all] [--limit=10] [--context=3]`

**Parameters**:
- `query`: Search query (natural language or symbol pattern)
- `--type`: Result type filter (function, class, variable, all)
- `--limit`: Maximum number of results
- `--context`: Lines of context around matches

**Output**: Ranked list of relevant code snippets with context

**Search Modes**:
- **Symbol Mode**: Direct symbol name matching
- **Semantic Mode**: Natural language description matching
- **Pattern Mode**: Code pattern matching
- **Mixed Mode**: Combination of above strategies

### `structure` Operation

**Purpose**: Show repository structure overview

**Signature**: `@repo-map:structure $ [path] [--depth=3] [--show-symbols]`

**Parameters**:
- `path`: Root path for structure display
- `--depth`: Maximum directory depth
- `--show-symbols`: Include symbol counts per file

**Output**: Tree-like structure with file and symbol information

### `dependencies` Operation

**Purpose**: Show dependency relationships

**Signature**: `@repo-map:dependencies $ [symbol] [--direction=both] [--depth=2]`

**Parameters**:
- `symbol`: Target symbol (optional, shows all if omitted)
- `--direction`: Dependency direction (incoming, outgoing, both)
- `--depth`: Maximum dependency depth

**Output**: Dependency graph in text format

### `definitions` Operation

**Purpose**: Find symbol definitions

**Signature**: `@repo-map:definitions $ symbol [--type=all] [--exact]`

**Parameters**:
- `symbol`: Symbol name to find
- `--type`: Definition type filter
- `--exact`: Exact match only (no fuzzy matching)

**Output**: List of definition locations with context

### `references` Operation

**Purpose**: Find symbol references

**Signature**: `@repo-map:references $ symbol [--exclude-definitions] [--context=1]`

**Parameters**:
- `symbol`: Symbol name to find references for
- `--exclude-definitions`: Exclude definition sites
- `--context`: Lines of context around references

**Output**: List of reference locations with usage context

## Data Structures

### Symbol Information

```racket
(struct symbol-info
  (name          ; Symbol name
   type          ; function, class, variable, etc.
   file-path     ; File containing the symbol
   line-number   ; Line number of definition
   column        ; Column position
   signature     ; Function signature or type info
   doc-string    ; Associated documentation
   scope         ; Containing scope/namespace
   visibility    ; public, private, internal
   relationships ; Dependencies and references
   metadata)     ; Additional metadata
  #:transparent)
```

### Dependency Relationship

```racket
(struct dependency
  (from-symbol   ; Source symbol
   to-symbol     ; Target symbol
   relationship  ; calls, imports, inherits, etc.
   file-path     ; File where relationship occurs
   line-number   ; Line of the relationship
   strength)     ; Relationship strength/frequency
  #:transparent)
```

### Search Result

```racket
(struct search-result
  (symbol-info   ; Matched symbol information
   match-score   ; Relevance score (0.0-1.0)
   match-type    ; exact, fuzzy, semantic
   context-lines ; Surrounding code lines
   snippet       ; Code snippet
   file-path     ; File path
   line-range)   ; Line range of result
  #:transparent)
```

## Integration Points

### File System Integration

- **File Watching**: Monitor file changes for incremental updates
- **Git Integration**: Respect .gitignore, track file modifications
- **Path Resolution**: Use existing `file-utils.rkt` for path handling

### Parser Integration

- **Racket Parser**: Extend `src/parser/parser.rkt` for full language support
- **Tree-sitter**: Integrate Tree-sitter for multi-language AST parsing
- **Custom Parsers**: Plugin architecture for language-specific parsers

### Search Integration

- **Fuzzy Matching**: Use existing `fuzzy-match.rkt` for symbol matching
- **Text Search**: Integrate with existing search tools
- **Index Storage**: Efficient storage and retrieval mechanisms

## Performance Considerations

### Indexing Performance

- **Incremental Updates**: Only re-index changed files
- **Parallel Processing**: Multi-threaded parsing for large repositories
- **Memory Management**: Stream processing for large files
- **Caching**: Cache parsed ASTs and symbol information

### Search Performance

- **Index Optimization**: Pre-computed search structures
- **Result Caching**: Cache frequent search results
- **Pagination**: Support for large result sets
- **Async Search**: Non-blocking search operations

## Configuration

### Default Configuration

```racket
(define DEFAULT-REPO-MAP-CONFIG
  (hash 'max-file-size (* 1024 1024)      ; 1MB max file size
        'index-cache-ttl (* 60 60 24)      ; 24 hour cache TTL
        'search-result-limit 50            ; Default search limit
        'context-lines 3                   ; Default context
        'excluded-patterns '("*.log" "*.tmp" "node_modules/")
        'supported-languages '("racket" "python" "javascript" "c" "java")
        'index-format 'sqlite              ; Index storage format
        'parallel-processing #t))          ; Enable parallel processing
```

### Customization

Users can override configuration through:
- **Environment Variables**: `LLMMD_REPO_MAP_*` variables
- **Config Files**: `.llmmd-repo-map.json` in repository root
- **Tool Flags**: Runtime flags override defaults

## Error Handling

### Common Error Scenarios

1. **Parse Failures**: Graceful handling of unparseable files
2. **Large Files**: Memory-safe processing of large codebases
3. **Permission Issues**: Handle restricted file access
4. **Corrupted Index**: Automatic index rebuild detection
5. **Language Support**: Clear messaging for unsupported languages

### Recovery Strategies

- **Partial Indexing**: Continue indexing even if some files fail
- **Fallback Parsing**: Use text-based analysis when AST parsing fails
- **Index Repair**: Automatic detection and repair of corrupted indices
- **Graceful Degradation**: Provide basic functionality even with limited index

## Testing Strategy

### Unit Tests

- **Parser Tests**: Verify AST extraction for each supported language
- **Index Tests**: Test index building, updating, and querying
- **Search Tests**: Validate search ranking and result quality
- **Integration Tests**: End-to-end workflow testing

### Performance Tests

- **Large Repository Tests**: Test with codebases of varying sizes
- **Memory Usage Tests**: Monitor memory consumption during indexing
- **Search Speed Tests**: Measure search performance across different query types
- **Concurrent Access Tests**: Test multi-user access patterns

## Future Enhancements

### Advanced Features

1. **Semantic Code Search**: AI-powered semantic understanding
2. **Code Change Impact**: Analyze impact of proposed changes
3. **API Documentation**: Automatic API documentation generation
4. **Code Quality Metrics**: Integration with quality analysis tools
5. **Cross-Repository Search**: Search across multiple repositories

### Integration Opportunities

1. **IDE Integration**: Language server protocol support
2. **CI/CD Integration**: Code review and quality checks
3. **Documentation Tools**: Integration with documentation generators
4. **Version Control**: Git history analysis and blame information

## Implementation Timeline

### Phase 1: Core Infrastructure (4-6 weeks)
- Basic AST parsing and symbol extraction
- Simple index storage and retrieval
- Command-line interface for basic operations

### Phase 2: Search Engine (3-4 weeks)
- Implement search algorithms and ranking
- Add fuzzy matching and semantic search
- Performance optimization and caching

### Phase 3: Advanced Features (4-5 weeks)
- Dependency analysis and visualization
- Multi-language support expansion
- Integration with existing tool ecosystem

### Phase 4: Polish and Optimization (2-3 weeks)
- Performance tuning and optimization
- Comprehensive testing and documentation
- User experience improvements

This specification provides a comprehensive foundation for implementing the `repo-map` tool as part of the LLM-MD built-in tools suite, offering intelligent code indexing and search capabilities that enhance developer productivity and code understanding.