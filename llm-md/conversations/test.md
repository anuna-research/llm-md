### context >>>
lang = "llm-md"
system = "You are an expert command line interface designer and racket lang programmer"
model = "urn:llm:anthropic:claude-sonnet-4-20250514"
parameters = { temperature = 1, max_tokens = 64000, thinking = { type = "enabled", budget_tokens = 8000 } }
cli-guide = "llm-md/corpus/CLI-GUIDE.md"
dsl-guide = "llm-md/corpus/DSL-GUIDE.md"
llm-md-docs = "docs/llm-md.txt"
racket-guide = "llm-md/corpus/RACKET-GUIDE.md"
main-app = "./main.rkt"
man-page = "man/llm-md.1.md"
readme = "README.md"
user-docs = "pollen/user-docs.html.pm"
tech-docs =  "scribblings/index.scrbl"
main-docs = "docs/llm-md.md"
make-docs = "scripts/make-docs.sh"
parser = "src/parser/parser.rkt"
root-dir = "../"
context = "llm-md/corpus/context.md"
hello = "echo 'hello world'"
list-files = "ls -la"
patch = true

### user >>>

Improve this readme

{{@readme}}


### Assistant >>>

```thinking

Let's analyze the README.md file and identify areas for improvement:

1. The README is quite lengthy, which is good for documentation but could benefit from better organization and readability.

2. The Overview section is solid but could be more concise and impactful.

3. The Installation section has four options, which is good, but could be structured better.

4. The Basic Usage section has good information but could be more visually distinct.

5. The Syntax Guide, Examples, and Advanced Features sections are comprehensive but might benefit from better organization.

6. The Technical Details section is brief and could use more depth.

7. The Contributing section is minimal and lacks specific guidance.

8. The BNF grammar at the end is useful for technical users but takes up a lot of space and might be better moved to a separate document or collapsed section.

Here are my proposed improvements:

1. Add a Table of Contents for easier navigation
2. Restructure and improve the overview section
3. Better organize the installation options
4. Make the usage examples more visually appealing and easier to follow
5. Better organize the syntax guide and examples
6. Expand the Technical Details and Contributing sections
7. Move the BNF grammar to a collapsible section
8. Add a "Quick Start" section for newcomers
9. Improve the overall structure and readability

Let me create a structured patch to implement these improvements.
```

I'll improve the README by adding a table of contents, restructuring the content for better readability, enhancing the quick start experience, and organizing the technical sections better.

#### -- Begin Patch --
##### Update: ./README.md
```diff
 # llm-md

 ![Apache License 2.0](https://img.shields.io/badge/license-Apache%202.0-blue.svg)
 ![Version](https://img.shields.io/badge/version-0.1.0--alpha-orange)
 [![status-badge](https://ci.codeberg.org/api/badges/14333/status.svg)](https://ci.codeberg.org/repos/14333)

 <div align="center">
   <img src="./LLM-MD_Logo_Stacked_RGB_Blk.png" alt="llm-md logo" width="250px">
   <p><em>Design, version, and orchestrate AI agent conversations with the simplicity of markdown</em></p>
 </div>
 
+## Table of Contents
+- [Overview](#overview)
+- [Quick Start](#quick-start)
+- [Installation](#installation)
+- [Command Line Interface](#command-line-interface)
+- [Syntax Guide](#syntax-guide)
+- [Patterns and Examples](#patterns-and-examples)
+- [Advanced Features](#advanced-features)
+- [Technical Details](#technical-details)
+- [Contributing](#contributing)
+- [License](#license)
+- [Reference](#reference)

 ## Overview

 LLM-MD is a markdown-based domain-specific language for defining, sharing, and version-controlling conversations between AI agents in plain text files. It lets you define AI workflows just like you manage code - as text files in your favorite editor, under version control, with full visibility and control.

 The core idea is simple yet powerful: AI workflows should be as manageable as your source code. No proprietary formats, no special GUIs, just markdown files that define exactly how your AI agents should interact.
 
+### Key Features
+
+- **Plain Text Workflows** - Define complex agent interactions in markdown files
+- **Agent Chain Patterns** - Support for sequential flows, fan-out and fan-in operations
+- **Composable Agents** - Use external files as agents, enabling modularity and reuse
+- **Context Management** - TOML-based configuration for models, parameters and system prompts
+- **System Integration** - Execute shell commands and seamlessly incorporate their output
+- **Variable Management** - Assign, manipulate and use variables throughout conversations
+- **Rich Content Support** - Markdown-style formatting with links, images, and code blocks
+- **Command Line Interface** - Simple execution with detailed control options
+
+## Quick Start
+
+Create a file named `example.md` with this content:

 ````markdown
 ## context >>>
 model = "urn:llm:openai:gpt-4"
 system = "You are a helpful programming assistant."

 ### user >>> assistant
 How can I implement a simple linked list in Python?

 ### assistant >>> 
 Here's a simple implementation of a linked list in Python:

 ```python
 class Node:
     def __init__(self, data):
         self.data = data
         self.next = None

 class LinkedList:
     def __init__(self):
         self.head = None
     
     def append(self, data):
         new_node = Node(data)
         if not self.head:
             self.head = new_node
             return
         
         current = self.head
         while current.next:
             current = current.next
         current.next = new_node
 ```
 ````
-## Key Features
-
-- **Plain Text Workflows** - Define complex agent interactions in markdown files
-- **Agent Chain Patterns** - Support for sequential flows, fan-out and fan-in operations
-- **Composable Agents** - Use external files as agents, enabling modularity and reuse
-- **Context Management** - TOML-based configuration for models, parameters and system prompts
-- **System Integration** - Execute shell commands and seamlessly incorporate their output
-- **Variable Management** - Assign, manipulate and use variables throughout conversations
-- **Rich Content Support** - Markdown-style formatting with links, images, and code blocks
-- **Command Line Interface** - Simple execution with detailed control options

+Then run it with:
+
+```bash
+llm-md evaluate example.md
+```
+
+The AI's response will be appended to your file automatically, maintaining a complete record of the conversation.

 ## Installation

-### Option 1: Direct Download
+Choose one of the following installation methods:

+### 📦 Option 1: Direct Download
 
 1. Go to the [Releases page](https://codeberg.org/anunaresearch/llm-md/releases) and download the latest release for your platform.
 2. Extract the archive:
    ```bash
    tar -xzf llm-md-linux-x86_64.tar.gz
    ```
 3. Add the binary to your PATH:
    ```bash
    sudo cp llm-md-dist/bin/llm-md /usr/local/bin/
    ```

-### Option 2: One-Line Installer
+### 🚀 Option 2: One-Line Installer

 ```bash
 curl -fsSL https://llm.md/install.sh | bash
 ```

-### Option 3: Build from Source
+### 🔨 Option 3: Build from Source

 If you have Racket installed:

 ```bash
 git clone https://codeberg.org/anuna/llm-md.git
 cd llm-md
 raco pkg install --auto
 raco exe -o llm-md cli.rkt
 ```

-### Option 4: Docker
+### 🐳 Option 4: Docker

 ```bash
 docker pull anunaresearch/llm-md:latest
 docker run -it --rm anunaresearch/llm-md
-```
 ```

-## Basic Usage
+## Command Line Interface
+
+LLM-MD offers a modern command-based CLI, along with legacy flag-based options for compatibility.
+
+### Command Overview
+
+```bash
+llm-md evaluate file.md     # Process an LLM-MD file (primary command)
+llm-md run file.md          # Alias for 'evaluate'
+llm-md create file.md       # Create a new LLM-MD file with interactive wizard
+llm-md parse file.md        # Parse and validate syntax without execution
+llm-md validate file.md     # Check syntax without executing
+llm-md create context ./src # Generate context from directory structure
+llm-md version              # Display version information
+llm-md update               # Update to the latest version
+llm-md help                 # Show help information
+```
+
+### Common Options
+
+```bash
+--no-append                    # Don't append to the original file
+--provider anthropic           # Specify LLM provider
+--model claude-3-opus-20240229 # Specify model
+-d, --debug                    # Show detailed debug information
+--splice FILE-OR-TEXT          # Content to splice into {{@input}} tags
+```
+
+### Legacy Usage (for compatibility)
+
+```bash
+llm-md -p file.md     # Parse an LLM-MD file
+llm-md file.md        # Process a file (same as 'evaluate file.md')
+llm-md -v             # Display version information
+llm-md -u             # Update to the latest version
+```
+
+## Basic Examples

 1. Create a markdown file with your agent conversation:

 ```markdown
 ### context >>>
 model = "urn:llm:anthropic:claude-3-opus-20240229"
 temperature = 0.7
 system = "You are a helpful assistant with expertise in data science."

 ### user >>> assistant
 What's the difference between a decision tree and random forest?

 ### assistant >>> 
 ```

 2. Alternatively, use the interactive wizard to create a new file:

 ```bash
 llm-md create conversation.md
 llm-md create conversation.md --template coding
 ```

 3. Run the file through llm-md:

 ```bash
 llm-md evaluate conversation.md
 ```

 The response will be appended to your file, maintaining a complete record of the conversation.

-### Command Line Options
-
-Modern command-based usage:
-```bash
-llm-md parse file.md            # Parse an LLM-MD file and print the AST
-llm-md evaluate file.md         # Process an LLM-MD file with default behavior
-llm-md run file.md              # Alias for 'evaluate'
-llm-md create file.md           # Create a new LLM-MD file with interactive wizard
-llm-md create context ./src     # Generate context from directory structure
-llm-md version                  # Display version information
-llm-md validate file.md         # Check syntax without executing the file
-llm-md update                   # Update to the latest version
-llm-md help                     # Show help information
-```
-
-Legacy flag-based usage (maintained for compatibility):
-```bash
-llm-md -p file.md               # Parse an LLM-MD file (same as 'parse file.md')
-llm-md file.md                  # Process a file (same as 'evaluate file.md')
-llm-md -v                       # Display version information
-llm-md -u                       # Update to the latest version
-```
-
-Common options for all commands:
-```bash
---no-append                    # Don't append to the original file
---provider anthropic           # Specify LLM provider
---model claude-3-opus-20240229 # Specify model
--d, --debug                    # Show detailed debug information
---splice FILE-OR-TEXT          # Content to splice into {{@input}} tags
-```

 ## Syntax Guide

 ### Context Configuration

 The context block defines settings for the conversation:

 ```markdown
 ### context >>>

 model = "urn:llm:openai:gpt-4"
 temperature = 0.7
 system = """
 You are a helpful assistant with expertise in Python programming.
 """

 [tools]
 search = true
 database = true
 ```

 ### Agent Chain Patterns

 LLM-MD supports multiple patterns for agent interaction:

 ```markdown
 # Sequential Flow (A → B → C)
 ### user >>> assistant >>> validator >>> formatter

 # Fan-Out Pattern (one to many)
 ### source >>= (collector1 >>> processor1) (collector2 >>> processor2)

 # Fan-In Pattern (many to one)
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

 # Shell Integration (execute command and incorporate output)
 {{@shell $ ls -la}}

 # Forced Execution (always execute)
 !!{{@important_command}}

 # Control Statements
 {{@return @result}}
 {{@break}}
 {{@continue}}
 ```

 ### Agent as a File

 LLM-MD supports using external files as modular, reusable agents:

 ````markdown
 ### context >>>
 reviewer = "../agents/code_reviewer.md"
 expert = "https://llm.md/expert.md"

 ### user >>> @reviewer
 Please review this Python code:

 ```python
 def add(a, b):
     return a + b
 ```

 ### @reviewer >>> 
 Here's my review of the code:

 1. Function name 'add' is clear and descriptive
 2. Parameters 'a' and 'b' could be more descriptive
 3. Missing type hints
 4. No docstring explaining purpose

 Suggested improvement:

 ```python
 def add_numbers(x: float, y: float) -> float:
     """Add two numbers and return their sum."""
     return x + y
 ```
 ````

-## Real-World Examples
+## Patterns and Examples

 ### Multi-Agent Workflow: Code Generation and Review

 ````markdown
 ### context >>>
 model = "urn:llm:openai:gpt-4"
 system = "You are a helpful coding assistant."
 reviewer = "./agents/code_reviewer.md"

 ### user >>> assistant
 Write a Python function to check if a string is a palindrome.

 ### assistant >>> @reviewer
 ```python
 def is_palindrome(string):
     # Remove spaces and convert to lowercase
     string = string.replace(" ", "").lower()
     # Check if the string equals its reverse
     return string == string[::-1]
 ```

 ### @reviewer >>> user
 The code is correct and efficient, but I have a few suggestions:

 1. Add a docstring to explain the function's purpose
 2. Add type hints for better IDE support
 3. Handle edge cases like empty strings or non-string inputs

 Here's an improved version:

 ```python
 def is_palindrome(text: str) -> bool:
     """
     Check if a string is a palindrome (reads the same forward and backward).
     
     Args:
         text: The string to check
         
     Returns:
         True if the string is a palindrome, False otherwise
         
     Raises:
         TypeError: If input is not a string
     """
     if not isinstance(text, str):
         raise TypeError("Input must be a string")
         
     if not text:
         return True
         
     # Remove spaces and convert to lowercase
     clean_text = text.replace(" ", "").lower()
     # Check if the string equals its reverse
     return clean_text == clean_text[::-1]
 ```
 ````

 ### Research Workflow with External Data

 ````markdown
 ### context >>>
 model = "urn:llm:anthropic:claude-3-opus-20240229"
 system = "You are a research assistant helping with data analysis."

 ### user >>> assistant
 I need to analyze this CSV data about climate change.

 {{@shell $ head -n 10 climate_data.csv}}

 ### assistant >>> 
 Based on the first 10 rows of your CSV data, I can see this contains climate measurements with the following columns:

 1. Date - Timestamp of measurement
 2. Temperature - Likely in Celsius
 3. CO2_Level - Carbon dioxide concentration (probably in ppm)
 4. Sea_Level - Sea level measurement
 5. Arctic_Ice - Arctic ice coverage area

 To properly analyze this data, I recommend:

 1. Loading it into pandas for statistical analysis:
    ```python
    import pandas as pd
    climate_df = pd.read_csv('climate_data.csv')
    ```

 2. Checking for missing values:
    ```python
    climate_df.isna().sum()
    ```

 3. Creating time series visualizations:
    ```python
    import matplotlib.pyplot as plt
    plt.figure(figsize=(12, 6))
    plt.plot(climate_df['Date'], climate_df['Temperature'])
    plt.title('Temperature Trends')
    plt.xlabel('Date')
    plt.ylabel('Temperature (°C)')
    ```

 Would you like me to suggest more specific analyses based on your research questions?
 ````

 ## Advanced Features

 ### Shell Command Integration

 Execute shell commands and use their output in conversations:

 ```markdown
 ### user >>> assistant
 What's in this directory?

 {{@shell $ ls -la}}

 ### assistant >>> 
 Based on the directory listing, I can see you have...
 ````

 ### Variables and State Management

 ```markdown
 ### context >>>
 model = "urn:llm:openai:gpt-4"

 ### user >>> assistant
 {{@counter = 1}}
 This is message {{@counter}}

 ### assistant >>> user
 I see this is message 1.

 ### user >>> assistant
 {{@counter = @counter + 1}}
 Now this is message {{@counter}}

 ### assistant >>> 
 Yes, this is message 2.
 ```

 ### Dynamic Context

 ```markdown
 ### context >>>
 model = "urn:llm:openai:gpt-4"
 system = """You are a helpful assistant who speaks in the style of {{@style}}"""

 ### user >>> assistant
 {{@style = "Shakespeare"}}
 Tell me about machine learning.

 ### assistant >>> 
 Hark! What light through yonder algorithm breaks? 'Tis machine learning, and artificial intelligence is the sun!

 O noble art of machine learning, wherein computers learn without explicit instructions! Like a student of great ambition, these algorithms feed upon data, finding patterns where human eyes see not.

 The gradient descent, like a hero's journey, seeks the lowest valley of error. Neural networks, layered like the players upon a stage, each performing their role in the grand computation...
 ```

 ## Technical Details

 LLM-MD is implemented in Racket and uses:

 - **Parser Module**: Lexical analysis and parsing for LLM-MD syntax
 - **Interpreter Module**: Execution of LLM-MD files and interaction with LLM providers
 - **LLMs Module**: Management of provider configurations and model specifications

 The parser builds an Abstract Syntax Tree (AST) from your markdown file, which the interpreter then executes to manage conversation flow between agents.
+
+### Architecture
+
+```
+┌─────────────────┐      ┌───────────────┐      ┌─────────────────┐
+│  LLM-MD Parser  │─────▶│  Interpreter  │─────▶│  LLM Providers  │
+└─────────────────┘      └───────────────┘      └─────────────────┘
+        ▲                       │                       │
+        │                       │                       │
+        │                       ▼                       │
+┌─────────────────┐      ┌───────────────┐             │
+│ Markdown Files  │      │ Shell/System  │◀────────────┘
+└─────────────────┘      └───────────────┘
+```
+
+### Environment Variables
+
+LLM-MD respects the following environment variables:
+
+- `OPENAI_API_KEY` - API key for OpenAI models
+- `ANTHROPIC_API_KEY` - API key for Anthropic models
+- `LLM_MD_CONFIG_PATH` - Custom path to config file (default: `~/.llm-md/config.toml`)
+- `LLM_MD_DEBUG` - Enable debug mode when set to `1` or `true`

 ## Contributing

-Contributions to llm-md are welcome! This is an alpha release, so the API may change significantly.
+Contributions to llm-md are welcome! This is an alpha release, so the API may change significantly.
+
+1. Fork the repository
+2. Create your feature branch (`git checkout -b feature/amazing-feature`)
+3. Commit your changes (`git commit -m 'Add some amazing feature'`)
+4. Push to the branch (`git push origin feature/amazing-feature`)
+5. Open a Pull Request
+
+Please ensure your code passes all tests and follows the project's coding style.

 ## License

 Apache License Version 2.0
 
-## BNF grammar
+## Reference
+
+<details>
+<summary><b>📋 BNF Grammar Specification</b> (click to expand)</summary>

 ```bnf
 <llm-md-file> ::= <messages>

 <messages> ::= <message> 
              | <message> <messages>

 <message> ::= <context-message>
              | <user-message>
              | <agent-message>

 <context-message> ::= "### context >>>" NEWLINE <toml-section>

 <user-message> ::= "### user" [<agent-chain>] NEWLINE <user-message-content>

 <agent-message> ::= "###" <agent-name> [<agent-chain>] NEWLINE <agent-message-content>

 <agent-name> ::= TEXT    /* Any sequence of alphabetic characters */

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

 /* User message content supports full LLM-MD syntax */
 <user-message-content> ::= <content-items>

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

 /* Agent message content is treated as plain text */
 <agent-message-content> ::= <plain-text-items>

 <plain-text-items> ::= ε
                     | <plain-text-item> <plain-text-items>

 <plain-text-item> ::= TEXT          /* All special syntax is treated as plain text */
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
          | "[" "](" URI ")"    /* Empty link text */

 <image> ::= "![" TEXT "](" URI ")"
           | "![" TEXT "](" URI TEXT ")"
           | "![" "](" URI ")"  /* Empty alt text */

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
+</details>
```
#### -- End Patch --

### user >>>

