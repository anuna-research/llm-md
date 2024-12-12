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

```toml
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
<llm-md-file> ::= (<message>)*

<message> ::= <context-message> | <agent-message>

<context-message> ::= "context" <operation> <newline> <toml-content>

<agent-message> ::= <agent-chain> <delimiter> <message-content>

<agent-chain> ::= <agent-elements>
                | <agent-chain> <operation> <agent-elements>

<agent-elements> ::= <agent-element>
                  | "(" <agent-chain> ")"

<agent-element> ::= <agent-label>? <agent>
                  | <node-reference>
                  | ε

<agent> ::= <agent-identifier>

<agent-label> ::= <identifier> ":"

<node-reference> ::= "@" <identifier>

<operation> ::= ">>="    /* Fan-Out */
              | ">>>"    /* Sequential Flow */
              | "=>>"    /* Fan-In */

<agent-identifier> ::= <identifier>

<identifier> ::= <letter> (<letter> | <digit> | "-" | "_")*

<message-content> ::= (<content-item>)*

<content-item> ::= <text>
                 | <string-text>
                 | <link>
                 | <image>
                 | <llm-md-command>
                 | <comment>
                 | <escaped-text>
                 | <newline>

<text> ::= (<char>)+

<string-text> ::= '"' <text> '"'

<link> ::= "[" <text> "]" "(" <uri> <title>? ")"

<image> ::= "![" <text> "]" "(" <uri> <title>? ")"

<llm-md-command> ::= "{{" <force-modifier>? <command-content> "}}"

<force-modifier> ::= "!!"

<command-content> ::= <shell-command>
                   | <variable-operation>
                   | <assignment>
                   | <control-statement>
                   | <pending-response>
                   | <comment>
                   | <variable>
                   | <text>

<shell-command> ::= <shell-definition>? "$" <command-text>

<shell-definition> ::= "@" <identifier>

<variable-operation> ::= <variable-name> <expression>

<assignment> ::= <variable-name> "=" <expression>

<expression> ::= <text>
               | <string-text>
               | <variable>
               | <pending-response>
               | <llm-md-command>

<control-statement> ::= <return-statement>
                     | <break-statement>
                     | <continue-statement>

<return-statement> ::= "@return" <expression>?

<break-statement> ::= "@break"

<continue-statement> ::= "@continue"

<variable> ::= "@" <variable-name> (<property-access> | <array-access>)*

<variable-name> ::= <identifier>

<property-access> ::= "." <identifier>

<array-access> ::= "[" <integer> "]"

<pending-response> ::= "??"

<comment> ::= ";;" <text> <newline>

<escaped-text> ::= "```" <text> "```"

<toml-content> ::= <toml-line> (<newline> <toml-line>)*

<toml-line> ::= <text> "=" <string-text>
              | <text> "=" <text>
              | <text>
              | <newline>

<delimiter> ::= <newline> <newline>

<uri> ::= <scheme> ":" (<authority> | <path-absolute> | <path-rootless> | <path-empty>)

<scheme> ::= <letter> (<letter> | <digit> | "+" | "-" | ".")*

<authority> ::= "//" (<userinfo> "@")? <host> (":" <port>)?

<userinfo> ::= (<unreserved> | <pct-encoded> | <sub-delims> | ":")*

<host> ::= <ip-literal> | <ipv4address> | <reg-name>

<port> ::= <digit>*

<path-absolute> ::= "/" (<segment-nz> ("/" <segment>)*)?

<path-rootless> ::= <segment-nz> ("/" <segment>)*

<path-empty> ::= ""

<segment> ::= <pchar>*

<segment-nz> ::= <pchar>+

<pchar> ::= <unreserved> | <pct-encoded> | <sub-delims> | ":" | "@"

<title> ::= '"' <text> '"'

<letter> ::= [a-zA-Z]

<digit> ::= [0-9]

<char> ::= <letter> | <digit> | <symbol>

<symbol> ::= "!" | "@" | "#" | "$" | "%" | "^" | "&" | "*" | "(" | ")" | "-" | "_" 
           | "+" | "=" | "[" | "]" | "{" | "}" | ";" | ":" | "," | "." | "<" | ">" 
           | "/" | "?" | "\" | "|" | "~" | "`"

<newline> ::= "\n" | "\r\n"

<integer> ::= <digit>+

<unreserved> ::= <letter> | <digit> | "-" | "." | "_" | "~"

<pct-encoded> ::= "%" <hexdig> <hexdig>

<sub-delims> ::= "!" | "$" | "&" | "'" | "(" | ")" | "*" | "+" | "," | ";" | "="

<hexdig> ::= <digit> | "A" | "B" | "C" | "D" | "E" | "F"
```
