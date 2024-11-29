# llm-md

![llm-md logo](./docs/img/llm-md-logo-2.png)

## Overview

llm-md is a little language to program large language models. 

llm-md has markdown-like syntax and an interpreter for structured conversations with large language models.

llm-md provides a clean, vendor-neutral, text-editor-friendly format for LLM interactions while supporting complex agent chains, variable management, and the integration of system and network resources.

## Key Features

### Agent Chains and Flow Control

- **Sequential Flow (`>>>`)**: Linear processing through agents
- **Fan-Out (`>>=`)**: Distribute processing across multiple agents
- **Fan-In (`=>>`)**: Combine results from multiple agents
- **Agent Labeling**: Label and reference agents with `A:` and `@A`
- **Nested Chains**: Support for parenthesized nested agent chains

### Variables and Context

- **Variable Definition**: `{{@var = "value"}}`
- **Variable Reference**: `@var`
- **Property Access**: `@var.property`
- **Array Indexing**: `@var[index]`
- **Special Variables**: 
  - `@conversation`: Access to conversation metadata
  - `@shell`: Execute shell commands
  - `@return`, `@break`, `@continue`: Control flow

### Command Blocks

- **Basic Commands**: `{{command}}`
- **Forced Execution**: `{{!!command}}`
- **Shell Integration**: `{{@shell $ command}}`
- **Control Flow**: Support for conditional execution and loops

### Content Types

- **Text**: Regular markdown text
- **Links**: `[text](url "title")`
- **Images**: `![alt](url "title")`
- **Code Blocks**: Triple backticks for escaped content
- **Comments**: Lines starting with `;;`

### Context Configuration

``` markdown 
context >>>

model = "gpt-4"
system = "Act as a helpful assistant"

[tools]
search = "https://api.search.com"
database = "postgres://localhost:5432"
```

## Example Usage

### Basic Conversation

```markdown
user >>>

What's the weather like?

assistant >>>

Let me check the weather service.
{{@shell $ curl weather-api.com}}

The current temperature is {{@result}} degrees.
```

### Complex Agent Chain

```markdown
Start: User >>> Controller >>= (
  ( DataCollector1 >>> Preprocessor1 )
  ( DataCollector2 >>> Preprocessor2 )
  ( DataCollector3 >>> Preprocessor3 )
) =>> Aggregator >>> Analyzer >>> @Start
```

### Variable Management

```markdown
{{@count = @conversation.messages.length}}
{{@name = "Alice"}}

Hello, {{@name}}! This is message number {{@count}}.
```

## LLM URNs

llm-md uses URNs (Uniform Resource Names) to identify LLM providers and models, with optional query parameters for customization. The URN syntax follows this pattern:

```
urn:llm:<provider>[:<model>][?param1=value1&param2=value2...]
```

### Basic Examples

```markdown
urn:llm:openai:gpt-4              # Basic OpenAI GPT-4
urn:llm:anthropic:claude-3-opus    # Basic Anthropic Claude 3
```

### Examples with Parameters

```markdown
# OpenAI with temperature and max tokens
urn:llm:openai:gpt-4?temperature=0.7&max_tokens=2000

# Anthropic with top-p and temperature
urn:llm:anthropic:claude-3-opus?top_p=0.9&temperature=0.8

# Google with specific parameters
urn:llm:google:gemini-pro?temperature=0.3&top_k=40

# Multiple parameters
urn:llm:openai:gpt-4?temperature=0.7&max_tokens=2000&presence_penalty=0.6&frequency_penalty=0.1
```

## Installation

```bash
raco pkg install llm-md
```

## Usage

```bash
llm-md -i conversation.md
```

### Vim Integration

```vim
map <F7> !llm-md %:p
```

## Implementation Details

The project consists of several key components:

- **Parser**: Implements a robust grammar for llm-md syntax
- **Lexer**: Tokenizes input according to llm-md rules
- **AST**: Defines the abstract syntax tree and related data structures
- **Interpreter**: Executes the parsed commands and manages state
- **LLM API**: Handles communication with various LLM providers

## Contributing

Contributions are welcome! Please see our contributing guidelines for more information.

## License

Apache License Version 2.0,

### Supported Providers

- `openai`: OpenAI models (GPT-4, GPT-3.5)
- `azure-openai`: Azure OpenAI deployment
- `anthropic`: Anthropic models (Claude)
- `google`: Google models (Gemini)
- `cohere`: Cohere models
- `mistral`: Mistral AI models
- `together`: Together AI models
- `perplexity`: Perplexity AI models
- `nomic`: Nomic AI embeddings
- `ai21`: AI21 models
- `stability`: Stability AI models
- `deepinfra`: DeepInfra models
- `ollama`: Local Ollama models
- `lemonfox-ai`: LemonFox AI models
- `moonshot`: Moonshot AI models
- `siliconflow`: SiliconFlow models
- `deepbricks`: DeepBricks models
- `voyage`: Voyage AI models
- `novita`: Novita AI models

### Provider Features

Each provider supports different features:

- `streaming`: Real-time response streaming
- `function-calling`: Function/tool calling capability
- `vision`: Image understanding/generation
- `tools`: External tool integration
- `fine-tuning`: Model fine-tuning support
- `embedding`: Text embedding generation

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
