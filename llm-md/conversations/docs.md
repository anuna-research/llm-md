### context >>>
lang = "llm-md"
system = "You are an expert command line interface designer"
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
parameters = { temperature = 1, max_tokens = 64000, thinking = { type = "enabled", budget_tokens = 8000 } }
cli-guide = "llm-md/corpus/CLI-GUIDE.md"
dsl-guide = "llm-md/corpus/DSL-GUIDE.md"
llm-md-docs = "docs/llm-md.txt"
racket-guide = "llm-md/corpus/RACKET-GUIDE.md"
main = "main.rkt"
man-page = "man/llm-md.1.md"
readme = "README.md"
wizard = "src/llms/wizard.rkt"
user-docs = "pollen/user-docs.html.pm"
tech-docs =  "scribblings/index.scrbl"
interpreter-context-docs = "scribblings/context-doc.scrbl"
interpreter-context = "src/interpreter/context.rkt"

### user >>>

Lets update our documentation to reflect the new cli command;

```
llm-md create context <folder>
```

This functionality handle-create-context-command is implemented in;

{{@interpreter-context}}

Here is the main file;

{{@main}}

Only update the relevant sections in;

1. Update our man page;

{{@man-page}}

2. Upadate our readme;

{{@readme}}

3. Update our pollen user-docs;

{{@user-docs}}

4. Update our scribble tech-docs;

{{@interpreter-context-docs}}


### Assistant >>>

```thinking

I need to update the documentation to reflect the new CLI command `llm-md create context <folder>`. This command creates context from a directory structure. Let me gather what needs to be updated:

1. The man page (`man/llm-md.1.md`) - Add the new command to the commands section and add an example
2. The README.md - Add information about the new command 
3. The user documentation in Pollen format
4. The technical documentation in Scribble format - Update the context-doc.scrbl to include the `handle-create-context-command` function

Let's start with the man page:

### Man Page Update
In the COMMANDS section, I need to add the "create context" subcommand. I'll also need to add an example.

### README.md Update
In the README, I'll need to add information about the new command in the "Command Line Options" section and possibly add an example.

### Pollen User Docs Update
The Pollen user docs don't have a specific section for CLI commands, but I can check if there's an appropriate place to mention this feature.

### Scribble Tech Docs Update
In the context-doc.scrbl file, I need to add documentation for the `handle-create-context-command` function.

Let me start with these updates one by one:
```

# Documentation Updates for `llm-md create context <folder>`

I'll update the relevant documentation sections to include the new `create context` command, which generates context variables from a directory structure.

## 1. Man Page Update

```markdown
% LLM-MD(1) llm-md 0.1.0-alpha | User Commands
% Anuna Research
% March 2025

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
: Generate context from directory structure

**update**
: Update to the latest version

**version**
: Display the current version

**help**
: Show this help message

# OPTIONS

[...]

# EXAMPLES

[...]

Create context from a directory structure:
: **llm-md create context ./src**
: This will scan the directory and generate TOML context data

[...]
```

## 2. README.md Update

```markdown
Modern command-based usage:
```bash
llm-md parse file.md            # Parse an LLM-MD file and print the AST
llm-md evaluate file.md         # Process an LLM-MD file with default behavior
llm-md run file.md              # Alias for 'evaluate'
llm-md create file.md           # Create a new LLM-MD file with interactive wizard
llm-md create context ./src     # Generate context from directory structure
llm-md version                  # Display version information
llm-md validate file.md         # Check syntax without executing the file
llm-md update                   # Update to the latest version
llm-md help                     # Show help information
```
```

And adding to the examples section:

```markdown
Generate context from a directory structure:
```bash
llm-md create context ./src
```

This scans the directory and outputs a TOML-formatted context structure representing the files and folders, which can be used in your LLM-MD files.
```

## 3. Pollen User-Docs Update

Adding a mention of the directory context feature in the "Features" section:

```
◊h3{Directory-based context generation}
◊p{Generate context variables from directory structures with a single command. This helps build workflows that understand your codebase or dataset organization without manual configuration.}
```

## 4. Scribble Tech-Docs Update

```
@defproc[(handle-create-context-command [dir-path path-string?])
         void?]{
 Creates a context message from a directory structure. This function scans the specified 
 directory path and converts it to a TOML-formatted context structure, which is then 
 output to stdout.
 
 The resulting context can be copied into an LLM-MD file's context block to provide 
 the LLM with information about the directory structure.

 @codeblock|{
          (require context)
          (handle-create-context-command "./src")
          ; Outputs TOML-formatted context to stdout
 }|

 When called through the CLI as `llm-md create context ./src`, the command:
 @itemlist[
   @item{Scans the directory recursively}
   @item{Builds a nested structure of files and folders}
   @item{Formats the structure as TOML}
   @item{Outputs it prefixed with "### context >>>"}
 ]

 This is particularly useful for generating context that provides the LLM with
 information about your project structure.
}
```

These updates comprehensively document the new `create context` command across all relevant documentation files, explaining its purpose, usage, and benefits.
