% LLM-MD(1) llm-md 0.1.0-alpha | User Commands
% Anuna Research
% March 2025

# NAME

llm-md - parser and evaluator for LLM-MD files

# SYNOPSIS

**llm-md** [*OPTIONS*] [*FILE*]

# DESCRIPTION

**llm-md** processes LLM-MD files by parsing, evaluating, and optionally saving the results.

# OPTIONS

**-i**, **--input**=*FILE*
: Input LLM-MD file to process

**-p**, **--parse**
: Only parse and print AST (don't evaluate)

**-o**, **--output**=*FILE*
: Save output to specified file

**--no-append**
: Don't append response to input file (responses are appended by default)

**-d**, **--debug**
: Show detailed error information including stack traces

**--provider**=*PROVIDER*
: LLM provider to use (anthropic, openai)

**--model**=*MODEL*
: Model to use (defaults to provider's default model)

**--update**
: Update to the latest version

**--check-update**
: Check if a new version is available

# EXAMPLES

Parse an LLM-MD file and print the AST:
: **llm-md -p input.md**

Process an LLM-MD file, print response, and append to input (default):
: **llm-md -i input.md**
: or simply
: **llm-md input.md**

Process a file without appending the response:
: **llm-md input.md --no-append**

Process a file, save output to JSON, and append to input (default):
: **llm-md input.md -o output.json**

# SEE ALSO

Full documentation at: <https://llm.md/>

# BUGS

Please report bugs at: <https://codeberg.org/anunaresearch/llm-md/issues>
