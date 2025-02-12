# llm-md

![llm-md logo](./llm-md-logo-WIP.png)

## Overview

LLM-MD is a markdown-based domain-specific language for defining, sharing, and version-controlling conversations between AI agents in plain text files. It supports;

- Complex agent chains and routing
- Variable management and state control
- System integration (shell commands)
- Context configuration via TOML
- Rich content types (text, links, images, code blocks)

LLM-MD is a markdown-based DSL that treats AI agent workflows like any other code - plain text files you can edit in your editor of choice. The core idea is simple: AI workflows should be as manageable as your source code, using familiar concepts to define conversations between AI agents without forcing you into yet another web UI or proprietary format. With just a handful of markdown-based primitives, you can orchestrate complex agent interactions, including the ability to seamlessly incorporate local system resources and network resources into your agent workflows. No vendor lock-in, no magic - just text files defining exactly how your AI agents should interact.

Imagine if working with AI was as simple as writing a document - no complex interfaces, no special software to install, just your favorite text editor. LLM-MD makes this possible by turning AI conversations into readable text files, similar to how you might write a script or a story. Instead of wrestling with complicated AI platforms, you can write out exactly how you want AI agents to work together, using a simple format based on everyday writing. Think of it like writing stage directions for actors, but for AI: you can describe who talks to whom, what resources they need, and how they should work together. This approach puts you in control - you can save your AI workflows, share them with others, and modify them just like any other document. Rather than being limited by what AI tools can do, you're free to create your own solutions using familiar tools. It's the difference between being handed a pre-made solution and crafting one that fits your exact needs. By making AI more accessible and understandable, LLM-MD helps you build better solutions while actually understanding how they work, instead of just hoping the AI gets it right.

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

## Agent as a File

LLM-MD supports using external LLM-MD files as agents within conversations. This allows for modular, reusable agent definitions that can be composed into larger conversations.

### Basic Usage

1. Define the agent file path in the context:
```md
### context >>>
reviewer = "../agents/reviewer.md"
expert = "https://llm.md/expert.md"
```

2. Reference the agent in the conversation:
```md
### user >>> @reviewer
Please review this code:

def hello():
    print("Hello, World!")
```

When this conversation is processed:
1. The message content is sent as input to the referenced LLM-MD file
2. The external file is evaluated with this input in place of `{{@input}}`
3. The response is returned and integrated into the current conversation

Code reviewer agent (`reviewer.md`):
```md
### context >>>
system  = "You are an amazing Python Code Reviewer"
style = "professional"

### user >>> assistant
{{@input}}
```
When processed, the reviewer's response becomes part of the main conversation flow.

```md
### context >>>
reviewer = "../agents/reviewer.md"
expert = "./expert.md"

### user >>> @reviewer
Please review this code:

def hello():
    print("Hello, World!")
    
### @reviewer >>> 
Here's my review of the code:

1. Function name 'add' is clear and descriptive
2. Parameters 'a' and 'b' could be more descriptive
3. Missing type hints
4. No docstring explaining purpose

Suggested improvement:

def add_numbers(x: float, y: float) -> float:
    """Add two numbers and return their sum."""
    return x + y
```

This modular approach allows:
- Reusable agent definitions
- Organized agent libraries
- Separation of concerns
- Easy agent switching via context configuration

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
                     | "@input"

<comment> ::= ";;" TEXT NEWLINE
```
