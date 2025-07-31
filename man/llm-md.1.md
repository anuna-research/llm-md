% LLM-MD(1) llm-md 0.1.0-alpha | User Commands
% Anuna Research
% May 2025

# NAME

llm-md - parser and evaluator for LLM-MD files

# SYNOPSIS

**llm-md** <command> [*OPTIONS*] [*FILE*]

# DESCRIPTION

**llm-md** processes LLM-MD files by parsing, evaluating, and optionally saving the results.

# COMMANDS

**parse**
: Parse an LLM-MD file and print its AST

**evaluate**
: Process an LLM-MD file (default if command omitted)

**run**
: Alias for 'evaluate'

**validate**
: Check syntax without executing the file

**create**
: Wizard to generate a new llm-md file

**create context**
: Generate a context message from a directory structure

**apply**
: Apply suggested file changes from an assistant's response using git apply

**patch**
: Alias for apply

**revert**
: Revert changes made with 'apply'

**update**
: Update to the latest version

**version**
: Display the current version

**tools**
: Show available tools and their operations

**help**
: Show this help message

# OPTIONS

**-i**, **--input**=*FILE*
: Input LLM-MD file to process

**-o**, **--output**=*FILE*
: Save output to specified file

**--no-append**
: Don't append response to input file (responses are appended by default)

**-d**, **--verbose**
: Show detailed error information including stack traces

**--provider**=*PROVIDER*
: LLM provider to use (anthropic, openai)

**--model**=*MODEL*
: Model to use (defaults to provider's default model)

**--template**=*TEMPLATE*
: Template to use (basic, chat, coding, creative)

**--check-update**
: Check if a new version is available

**--tail**=*MESSAGES*, **--last-messages**=*MESSAGES*
: Evaluate tail of conversation, of n last messages.

**--splice**=*FILE-OR-TEXT*
: Content to splice into {{@input}} tags in the LLM-MD file

# TOOLS SYSTEM

LLM-MD includes a comprehensive tools system for executing commands and composing tool chains within LLM-MD files.

## Tool Command Syntax

**Basic tool command:**
: {{@tool:operation $ arguments --flags}}

**Variable assignment:**
: {{variable = @tool:operation $ arguments}}

**Pipe operations:**
: {{@tool1:op $ args |> @tool2:op $ --flags}}

## Built-in Tools

**file**
: File operations (read, write, list, exists, copy, delete)

**search**
: Text and function search capabilities

**shell**
: Shell command execution

**extract**
: Data extraction and manipulation

**diagnostics**
: System information and diagnostics

**tools**
: Tool introspection and help system

# EXAMPLES

Parse an LLM-MD file and print the AST:
: **llm-md parse input.md**
: or legacy style:
: **llm-md -p input.md**

Process an LLM-MD file, print response, and append to input (default):
: **llm-md evaluate input.md**
: **llm-md run input.md**
: or legacy style:
: **llm-md -i input.md**

Create a new LLM-MD file with interactive wizard:
: **llm-md create myfile.md**
: **llm-md create myfile.md --template coding**

Generate a context message from a directory structure:
: **llm-md create context ./src/files**

Process a file without appending the response:
: **llm-md evaluate input.md --no-append**

Process a file, save output to JSON, and append to input (default):
: **llm-md evaluate input.md -o output.json**

Process a file, pipe output to STDOUT:
: **llm-md evaluate input.md -o -**

Validate an LLM-MD file without executing it:
: **llm-md validate input.md**

Display version information:
: **llm-md version**

Check for updates:
: **llm-md --check-update**

Update to the latest version:
: **llm-md update**

Splice content from a file into an LLM-MD file with {{@input}} tags:
: **llm-md evaluate input.md --splice content.txt**

Use content from stdin to splice into an LLM-MD file:
: **echo 'hello world' | llm-md evaluate input.md**

Process only the last 4 messages
: **llm-md file.md --tail=10**

List available tools:
: **llm-md tools**

Get help on tool syntax:
: **llm-md tools help syntax**

Check tool compatibility:
: **llm-md tools compatible file:read extract:field**

## Tool Usage in LLM-MD Files

Read a file:
: {{@file:read $ "config.json"}}

Search for text patterns:
: {{@search:text $ "TODO" --type=racket}}

Execute shell commands:
: {{@shell:exec $ "ls -la"}}

Chain tools with pipes:
: {{@search:text $ "TODO" |> @extract:field $ "file"}}

Store results in variables:
: {{files = @file:list $ "src/"}}
: {{@files}}

# SEE ALSO

Full documentation at: <https://llm.md/>

# BUGS

Please report bugs at: <https://codeberg.org/anunaresearch/llm-md/issues>
