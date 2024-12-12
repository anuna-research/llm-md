# llm-md

![llm-md logo](./docs/img/llm-md-logo-2.png)

## Overview

llm-md is a domain-specific language (DSL) for programming large language models with a markdown-like syntax. It provides a structured way to create and manage conversations with LLMs while supporting:

- Complex agent chains and routing
- Variable management and state control
- System integration (shell commands)
- Context configuration via TOML
- Rich content types (text, links, images, code blocks)

### Key Features

- **Agent Chains**: Support for sequential, fan-out, and fan-in operations
- **Context Management**: TOML-based configuration
- **Command Integration**: 
  - Forced execution with `!!`
  - Shell commands with `{{@shell $ command}}`
  - Variable operations
  - Control statements
- **Rich Content Support**: Markdown-style formatting including links, images, and code blocks

## Syntax Examples

### Context Configuration

```markdown
### context >>>

model = "urn:llm:openai:gpt-4"
temperature = 0.7
system = """
You are a helpful assistant
"""

[tools]
search = true
database = true
```

### Agent Chain Patterns

```markdown
# Sequential Flow
### user >>> assistant >>> validator >>> formatter

# Fan-Out Pattern
### source >>= (collector1 >>> processor1) (collector2 >>> processor2)

# Fan-In Pattern
### (analyzer1) (analyzer2) =>> aggregator

# Complex Routing
### start >>> controller >>= (
  (collector1 >>> processor1)
  (collector2 >>> processor2)
) =>> aggregator >>> @start
```

### Commands and Variables

```markdown
# Variable Assignment
{{@count = 1}}
{{@name = "Alice"}}

# Shell Integration
{{@shell $ echo "Hello World"}}

# Forced Execution
{{!!@important_command}}

# Control Statements
{{@return @result}}
{{@break}}
{{@continue}}
```

### Content Types

```markdown
# Regular Text
This is regular text content.

# Links
[Link Text](https://example.com "Title")

# Images
![Alt Text](image.png "Image Title")

# Code Blocks
```python
def hello():
    print("Hello World")
```

# Comments
```
;; This is a comment
```

## Implementation Details

The parser is implemented using Racket's parser-tools/yacc with:

- Comprehensive token handling
- Error recovery and reporting
- Position tracking
- TOML parsing for context blocks
- Structured AST generation

### Key Parser Features

- Full support for agent chain operations (>>>, >>=, =>>)
- Nested agent chain grouping with parentheses
- Rich content parsing including escaped text blocks
- Command parsing with modifiers
- Variable and expression handling
- Robust error reporting with line/column information

## Installation and Usage

```bash
# Install
raco pkg install llm-md

# Use
llm-md input.md
```

## Contributing

Contributions are welcome! Please see our contributing guidelines for more information.

## License

Apache License Version 2.0

## BNF grammar

```bnf
<llm-md-file> ::= <messages>

<messages> ::= <message> 
            | <message> <messages>

<message> ::= <context-message>
            | <agent-message>

<context-message> ::= "### context >>>" NEWLINE <toml-section>

<agent-message> ::= "###" <agent-chain> NEWLINE <message-content>

<toml-section> ::= <toml-lines>

<toml-lines> ::= <toml-line>
                | <toml-line> NEWLINE <toml-lines>

<toml-line> ::= <toml-tokens>

<toml-tokens> ::= <toml-token>
                | <toml-token> <toml-tokens>

<toml-token> ::= TEXT | URI | "@" VARIABLE-NAME | NEWLINE | "=" 
                | "\"" | "(" | ")" | "[" | "](" | ":" | ">>>"
                | ">>=" | "=>>" | "{{" | "}}" | "!!" | "??"
                | ";;" | "```" | "_" | "$"

<agent-chain> ::= <agent-elements>
                | <agent-chain> <operation> <agent-elements>

<agent-elements> ::= <agent-element>
                  | "(" <agent-chain> ")"

<agent-element> ::= <agent-with-label>
                  | "@" VARIABLE-NAME
                  | ε

<agent-with-label> ::= TEXT
                    | TEXT ":" TEXT

<operation> ::= ">>="    /* Fan-Out */
              | ">>>"    /* Sequential Flow */
              | "=>>"    /* Fan-In */

<message-content> ::= <content-items>

<content-items> ::= ε
                  | <content-item> <content-items>

<content-item> ::= TEXT
                | "\"" TEXT "\""
                | <link>
                | <image>
                | <llm-md-command>
                | <comment>
                | "```" <escaped-content> "```"
                | NEWLINE

<escaped-content> ::= <escaped-lines>

<escaped-lines> ::= <escaped-line>
                  | <escaped-line> NEWLINE
                  | <escaped-line> NEWLINE <escaped-lines>

<escaped-line> ::= <escaped-tokens>

<escaped-tokens> ::= <escaped-token>
                  | <escaped-token> <escaped-tokens>

<escaped-token> ::= TEXT | URI | VARIABLE-NAME | "=" | "\"" | "(" | ")"
                  | "[" | "](" | ":" | ">>>" | ">>=" | "=>>" | "{{"
                  | "}}" | "!!" | "??" | ";;" | "_" | "$"

<link> ::= "[" TEXT "](" URI ")"
         | "[" TEXT "](" URI TEXT ")"

<image> ::= "![" TEXT "](" URI ")"
          | "![" TEXT "](" URI TEXT ")"

<llm-md-command> ::= "{{" <force-modifier>? <command-content> "}}"

<force-modifier> ::= "!!"

<command-content> ::= <control-statement>
                   | <assignment>
                   | <variable-operation>
                   | <shell-command>
                   | "??"
                   | <comment>
                   | "@" VARIABLE-NAME
                   | TEXT

<assignment> ::= "@" VARIABLE-NAME "=" <expression>

<variable-operation> ::= "@" VARIABLE-NAME <expression>

<expression> ::= TEXT
               | "\"" TEXT "\""
               | "@" VARIABLE-NAME
               | "??"
               | <llm-md-command>

<shell-command> ::= "$" <remaining-text>
                  | "@" VARIABLE-NAME "$" <remaining-text>
                  | TEXT "$" <remaining-text>

<remaining-text> ::= <shell-token>
                  | <shell-token> <remaining-text>

<shell-token> ::= TEXT | URI | VARIABLE-NAME | "=" | NEWLINE | "\""
                | "(" | ")" | "[" | "](" | ":" | ">>>" | ">>="
                | "=>>" | "{{" | "!!" | "??" | ";;" | "```" | "_" | "$"

<control-statement> ::= "@return" <expression>
                     | "@break"
                     | "@continue"

<comment> ::= ";;" TEXT NEWLINE
```
