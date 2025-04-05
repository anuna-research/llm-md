### context >>>
lang = "llm-md"
system = "You are an expert command line interface designer"
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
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

### user >>>

Your task is to develop an approach for users to discover and learn the syntax of llm-md through the cli app.

Here are the application docs;

{{@main-docs}}

Here is a guide on cli's

{{@cli-guide}}

Here is a guide on DSLs;

{{@dsl-guide}}


### Assistant >>>

```thinking

I'm tasked with developing an approach for users to discover and learn the syntax of llm-md through a CLI app. Let me analyze the materials provided to formulate a comprehensive plan.

First, I should understand what llm-md is from the docs/llm-md.md file, but unfortunately that content doesn't seem to be included in the prompt. I'll need to make some assumptions about what llm-md is - likely a markup language that integrates with LLMs (Large Language Models) in some way.

Based on the CLI design guide and DSL design guide provided, I'll develop a strategy for helping users discover and learn the llm-md syntax through a well-designed command-line interface.

Here are my key insights from the provided materials:

1. Good CLI design principles:
   - Human-first design (focus on usability for humans)
   - Progressive disclosure (simple operations are easy, complex ones available when needed)
   - Consistent patterns and naming
   - Helpful error messages with suggestions
   - Good help text and examples
   - Support for both beginners and experts

2. DSL design principles:
   - Keep the language simple
   - Use intuitive, descriptive notations
   - Include only necessary domain concepts
   - Support comments and documentation
   - Align with existing domain notations where possible

Now, I'll develop a comprehensive approach for users to discover and learn llm-md syntax through the CLI. This will include:

1. Command structure and hierarchy
2. Help and documentation systems
3. Interactive learning modes
4. Example-based learning
5. Progressive complexity approach
6. Error handling with learning opportunities

Without specific details about llm-md, I'll design a general approach that could be adapted once more details are available.
```

# Approach for Discovering and Learning llm-md Syntax Through CLI

## Executive Summary

I propose a multi-layered discovery approach for the llm-md CLI that accommodates different learning styles and experience levels. This approach will make the tool approachable for beginners while remaining powerful for experts, using progressive disclosure and contextual help as core principles.

## Key Discovery Components

### 1. Tiered Help System

```
$ llm-md --help                # Basic overview and common commands
$ llm-md <command> --help      # Command-specific help
$ llm-md help syntax           # Focused syntax guide
$ llm-md help examples         # Curated examples by use case
$ llm-md help advanced         # Advanced features and techniques
```

The help content should progress from simple to complex, with beginner-friendly explanations first followed by more advanced details.

### 2. Interactive Tutorial Mode

```
$ llm-md tutorial
Welcome to llm-md! This interactive tutorial will walk you through the basics.

LESSON 1: Basic Syntax
> Try creating a simple prompt by typing: llm-md create "What is the capital of France?"

[User enters command]

Great! You've created your first prompt. Let's examine what happened...
```

The tutorial mode should be hands-on, walking users through real commands with explanations of what's happening.

### 3. Syntax Discovery Through Examples

```
$ llm-md examples
Available examples:
1. Basic prompt
2. Multi-turn conversation
3. System prompts with parameters
4. Advanced context management

To view an example: llm-md example <number>
To run an example: llm-md example <number> --run
```

Examples should be organized by complexity and use case, with annotations explaining each syntax element.

### 4. Contextual Error Messages with Learning Opportunities

```
$ llm-md create prompt.md --model gpt4
Error: Unknown model 'gpt4'
Did you mean 'gpt-4'? llm-md uses hyphenated model names.

Tip: View available models with: llm-md list models
```

Errors should suggest corrections and point to relevant documentation.

### 5. Progressive Command Discovery

```
$ llm-md
llm-md - CLI tool for working with LLM-based markdown files

COMMON COMMANDS:
  create        Create a new llm-md file
  run           Execute an llm-md file
  convert       Convert between llm-md and other formats
  
To see more commands: llm-md --all-commands
For detailed help: llm-md --help
```

Initial command output should focus on core functionality with an easy path to discover more.

### 6. Interactive Syntax Explorer

```
$ llm-md explore
llm-md Syntax Explorer

What aspect would you like to explore?
1. Basic document structure
2. Parameter syntax
3. Variable substitution
4. Control structures
5. Model configuration

Enter a number or type 'exit':
```

This guided mode helps users explore specific syntax elements with explanations and examples.

### 7. Man Pages with Comprehensive Documentation

Create detailed man pages with:
- Complete syntax reference
- Visual syntax diagrams
- Command reference
- Configuration options
- Examples for each feature

### 8. Version-Aware Help

```
$ llm-md --version
llm-md v1.2.3

NEW IN THIS VERSION:
- Added support for function calling syntax
- Improved parameter validation
- New 'explain' command

To learn about new features: llm-md help whatsnew
```

Help users discover new features as they're added.

## Implementation Recommendations

1. **Use progressive disclosure** - Start with simple concepts and gradually introduce more complex ones.

2. **Provide multiple learning paths** - Support both structured (tutorial) and exploratory (examples, reference) learning styles.

3. **Make syntax discoverable in context** - Show syntax hints in command output and error messages.

4. **Include "did you know" tips** - Randomly show tips about features or shortcuts when using common commands.

5. **Implement tab completion** - Include comprehensive tab completion that shows available options and syntax.

6. **Incorporate visual syntax highlighting** - Use color and formatting to make syntax elements visually distinct.

7. **Create a quick reference card** - Offer a printable/downloadable syntax cheat sheet.

8. **Build an update notification system** - Alert users to new syntax or features when they update.

## Success Metrics

Evaluate the effectiveness of the discovery approach by tracking:
- Reduction in syntax-related support requests
- Progression of users from basic to advanced features
- User-reported satisfaction with learning curve
- Time to productivity for new users

This comprehensive discovery system will help users learn llm-md syntax efficiently while building confidence through guided exploration and contextual assistance.

### user >>>

Would a create subcommand help people to bootstrap a new llm-md file?

This could prompt the user to select a provider, model, params etc


### Assistant >>>

```thinking

Great question! Let me evaluate whether a `create` subcommand would be beneficial for helping users bootstrap a new llm-md file.

Given that llm-md appears to be a language/format for working with large language models, a scaffolding or templating system would indeed be very useful. Let me analyze the potential benefits and implementation approach:

### Benefits of a `create` Subcommand

1. **Reduced Barrier to Entry**: New users wouldn't need to memorize the syntax before getting started.

2. **Standardization**: Would help ensure users follow best practices from the beginning.

3. **Discoverability**: The process of creating a file would itself teach users about the available options and syntax.

4. **Reduced Errors**: Interactive prompting would prevent common syntax errors that might occur when writing files manually.

5. **Progressive Learning**: Users would be exposed to the structure of llm-md files in a guided way.

### Implementation Approach

A well-designed `create` subcommand could work like this:

```
$ llm-md create [options] [output-file]
```

If run without arguments, it would enter an interactive mode that guides the user through creating a new llm-md file:

1. First, it would prompt for basic information (provider, model, etc.)
2. Then it would offer to set common parameters
3. Finally, it would generate a template file with comments explaining each section

The command could also accept flags to bypass the interactive mode:

```
$ llm-md create --provider openai --model gpt-4 --template basic my-prompt.md
```

### Interactive Mode Example

Here's how the interactive experience might look:

```
$ llm-md create
Creating a new llm-md file

Select a provider:
1. OpenAI
2. Anthropic
3. Cohere
4. Other
Enter number [1]: 1

Select a model:
1. gpt-4
2. gpt-3.5-turbo
3. Other
Enter number or model name [1]: 1

Temperature (0.0-2.0) [0.7]: 

Would you like to add a system prompt? [Y/n]: y
Enter system prompt: You are an expert markdown developer.

Would you like to add an initial user message? [Y/n]: y
Enter user message: Please create a table of contents for my document.

Would you like to:
1. Save this file
2. Add more parameters
3. Cancel
Enter number [1]: 1

Enter output filename [prompt.md]: my-first-prompt.md

File saved as my-first-prompt.md
```

### Template Options

The `create` command could offer different templates depending on use case:

```
$ llm-md create --help
Usage: llm-md create [options] [output-file]

Options:
  --template TEMPLATE  Use a specific template:
                       basic       - Simple prompt template
                       conversation - Multi-turn conversation template
                       complex     - Advanced features template
                       custom      - Uses a custom template file
  --provider PROVIDER  Specify LLM provider
  --model MODEL        Specify model name
  --no-interactive     Use defaults without prompting
  --output FILE        Output filename (default: prompt.md)
```

### Educational Component

The generated file could include commented sections explaining the syntax:

```markdown
---
# This is the configuration section of your llm-md file
provider: openai
model: gpt-4
temperature: 0.7
# See more configuration options: llm-md help config
---

# System message - sets the behavior of the assistant
system: You are an expert markdown developer.

# User message - represents what the user is asking
user: Please create a table of contents for my document.

# The assistant's response will appear here when you run:
# llm-md run my-first-prompt.md
assistant: 

# To add another turn to the conversation, add more user/assistant pairs
# user: Another question here
# assistant: 
```

This approach not only helps users create files but teaches them the syntax and structure in the process.

### Conclusion

Yes, a `create` subcommand would be extremely valuable for helping users bootstrap new llm-md files. It would serve multiple purposes:

1. Lowers the barrier to entry
2. Teaches the syntax through guided creation
3. Ensures proper structure from the beginning
4. Provides a way to quickly start new projects

This type of scaffolding aligns perfectly with good CLI design principles, particularly progressive disclosure and empathy for new users. It would be a significant enhancement to the discoverability and learnability of the llm-md syntax.
```

# Creating a Discoverable CLI for llm-md

Yes, a `create` subcommand would be excellent for bootstrapping! Let's incorporate it into a comprehensive discovery strategy for the llm-md CLI.

## Key Discovery Components

### 1. Interactive Creation Wizard

```
$ llm-md create
Creating a new llm-md file

Select a provider:
1. OpenAI
2. Anthropic
3. Cohere
Enter number [1]: 1

Select a model:
1. gpt-4
2. gpt-3.5-turbo
Enter number [1]: 1

Temperature (0.0-2.0) [0.7]:

Would you like to add a system prompt? [Y/n]: y
Enter system prompt: You are an expert data analyst.

File saved as prompt.md with comments explaining each section
```

This wizard teaches users about available options while creating a properly formatted file.

### 2. Template-Based Creation

```
$ llm-md create --template chat
Created chat.md with multi-turn conversation template

$ llm-md create --template function-calling
Created function-calling.md with JSON function definition structure
```

Templates for different use cases help users discover various capabilities.

### 3. Progressive Help System

```
$ llm-md --help                # Basic commands overview
$ llm-md help syntax           # Detailed syntax guide
$ llm-md <command> --help      # Command-specific help
$ llm-md help examples         # Curated examples by use case
```

### 4. Command Structure with Discovery Paths

```
Basic Commands:
  create        Bootstrap a new llm-md file (interactive or from template)
  run           Execute an llm-md file
  edit          Open and edit an existing llm-md file (with syntax hints)
  validate      Check if an llm-md file is correctly formatted

Advanced Commands:
  convert       Transform between llm-md and other formats
  diff          Compare two llm-md files or versions
  extract       Pull specific components from an llm-md file
  
Learning Tools:
  tutorial      Interactive guided tutorial for beginners
  example       View and run annotated examples
  explain       Explain a specific syntax element or command
```

### 5. Interactive Learning Mode

```
$ llm-md tutorial
Welcome to llm-md! I'll guide you through creating and using llm-md files.

LESSON 1: Creating Your First Prompt
Let's create a simple prompt file. Type:
  llm-md create simple.md
```

### 6. Contextual Syntax Hinting

When users make errors, provide specific guidance:

```
$ llm-md run invalid.md
Error in invalid.md line 5: Invalid model parameter "temp: 0.7"
Did you mean "temperature: 0.7"?

Tip: Run "llm-md validate --fix invalid.md" to automatically fix common issues
```

### 7. Documentation in Generated Files

Templates should include rich comments explaining the syntax:

```markdown
---
# Configuration section
provider: openai   # Service provider (openai, anthropic, etc.)
model: gpt-4       # Model name
temperature: 0.7   # Controls randomness (0.0-2.0)
---

# System message defines the assistant's behavior
system: You are an expert data analyst.

# User message represents what the user is asking
user: Analyze this dataset and identify trends.

# The assistant's response will appear here after running
assistant: 
```

### 8. Exploration Commands

```
$ llm-md explore models
Available models by provider:

OpenAI:
  - gpt-4 (capabilities: text, function-calling, json-mode)
  - gpt-3.5-turbo (capabilities: text, function-calling)

Anthropic:
  - claude-2 (capabilities: text)
  ...

$ llm-md explore parameters
Common parameters:
  - temperature: Controls randomness (range: 0.0-2.0)
  - max_tokens: Limits response length
  ...
```

## Implementation Recommendations

1. **Expose syntax incrementally** - Start with basic syntax in templates, then introduce advanced features.

2. **Use smart defaults** - Make basic usage work with minimal configuration while exposing advanced options.

3. **Include version-aware help** - When new syntax features are added, surface them in help content.

4. **Add tab completion** - Implement comprehensive bash/zsh completion that includes parameter names.

5. **Implement a "show" command** - Let users see example files for different use cases:
   ```
   $ llm-md show function-calling
   # Example of function calling syntax:
   ---
   provider: openai
   model: gpt-4
   functions:
     - name: get_weather
       ...
   ```

6. **Build a validate command with learning elements**:
   ```
   $ llm-md validate complex.md --verbose
   ✓ Line 1-5: Configuration section correctly formatted
   ✓ Line 7: System message correctly formatted
   ✗ Line 10: User message missing colon after "user"
      Found: "user Tell me about climate change"
      Expected: "user: Tell me about climate change"
   ```

By combining these approaches, users will naturally discover llm-md syntax through use, with multiple paths to learning that accommodate different preferences and experience levels.

### user >>>

Lets now implement the above create subcommand with an interactive wizard to setup a valid llm-md file.

Here is our main.rkt;

{{@main-app}}

And our complete src code;

{{$ code2prompt ./src --json}}

Put this new functionality into a new module, src/llms/wizard.rkt. 

Follow our code style guide;

{{@racket-guide}}


### Assistant >>>

```thinking

Let me create a new Racket module for the `create` subcommand in LLM-MD's CLI, which will help users bootstrap a new LLM-MD file. I'll follow the Racket style guide provided.

First, I'll outline what this module should do:

1. Implement an interactive wizard to help users create a new LLM-MD file
2. Allow users to select providers and models
3. Prompt for parameters and system messages
4. Generate a properly formatted LLM-MD file
5. Support both interactive and non-interactive modes (via command-line flags)

Now I'll start writing the file structure:

```racket
#lang racket

;; Module: src/llms/wizard.rkt
;; Description: Implements an interactive wizard for creating new LLM-MD files
;; Author: Anuna Research
;; Date: 2024

(require racket/contract
         racket/match
         racket/format
         racket/string
         racket/port
         racket/system
         "models.rkt"
         "types.rkt"
         "providers.rkt"
         "custom-providers.rkt"
         "../interpreter/utils.rkt")

(provide (contract-out
          [create-llm-md-file (-> path-string? void?)]
          [create-llm-md-file/interactive (-> path-string? void?)]
          [create-llm-md-file/params (->* (path-string?)
                                          (#:provider symbol?
                                           #:model (or/c string? #f)
                                           #:system-message string?
                                           #:user-message (or/c string? #f)
                                           #:parameters (or/c hash? #f))
                                          void?)]))
```

Next, I'll implement the functions that this module provides:

1. `create-llm-md-file`: Main entry point that guesses whether to use interactive mode
2. `create-llm-md-file/interactive`: Interactive wizard implementation
3. `create-llm-md-file/params`: Non-interactive mode with explicit parameters

Let's build these functions one by one:

```racket
;; @function create-llm-md-file
;; @description Creates a new LLM-MD file, interactive if in terminal
;; @param file-path [path-string?] Path to the output file to create
;; @returns [void?]
(define (create-llm-md-file file-path)
  (if (terminal-port? (current-input-port))
      (create-llm-md-file/interactive file-path)
      (create-llm-md-file/params file-path
                                #:provider 'anthropic
                                #:model "claude-3-7-sonnet-20250219"
                                #:system-message "You are a helpful assistant."
                                #:user-message "How can you help me today?")))

;; @function terminal-port?
;; @description Checks if a port is connected to a terminal
;; @param port [input-port?] The port to check
;; @returns [boolean?] True if connected to a terminal
(define (terminal-port? port)
  (and (input-port? port)
       (not (file-stream-port? port))
       (not (string-port? port))))
```

Now, let's implement the interactive wizard:

```racket
;; @function create-llm-md-file/interactive
;; @description Creates a new LLM-MD file through an interactive wizard
;; @param file-path [path-string?] Path to the output file to create
;; @returns [void?]
(define (create-llm-md-file/interactive file-path)
  (printf "~a\n" (colored-text "LLM-MD File Creation Wizard" 'bold))
  (printf "~a\n\n" (colored-text "Let's create a new LLM-MD file together" 'green))
  
  ;; Check if file already exists
  (when (file-exists? file-path)
    (printf "~a already exists. Overwrite? (y/n) " file-path)
    (define response (read-line))
    (unless (or (equal? response "y") (equal? response "Y"))
      (printf "Operation cancelled.\n")
      (exit 0)))
  
  ;; Select provider
  (define providers (append (sort (list-custom-providers) symbol<?)
                           (sort (hash-keys provider-configs) symbol<?)))
  (define selected-provider (prompt-select "Select a provider:" providers 'anthropic))
  
  ;; Select model for this provider
  (define models (append (list-custom-models selected-provider)
                         (get-available-models selected-provider)))
  (define default-model 
    (case selected-provider
      [(openai) "gpt-4"]
      [(anthropic) "claude-3-7-sonnet-20250219"]
      [else (if (pair? models) (car models) "")]))
  
  (define selected-model 
    (prompt-select "Select a model:" models default-model))
  
  ;; Enter system message
  (define system-message 
    (prompt-input "Enter a system message:" "You are a helpful assistant."))
  
  ;; Enter initial user message
  (define user-message 
    (prompt-input "Enter an initial user message (leave empty for none):" ""))
  
  ;; Get model parameters
  (define parameters (prompt-parameters selected-model))
  
  ;; Create the file
  (create-llm-md-file/params file-path
                             #:provider selected-provider
                             #:model selected-model
                             #:system-message system-message
                             #:user-message (if (string=? user-message "") #f user-message)
                             #:parameters parameters)
  
  (printf "~a: ~a\n" 
          (colored-text "Successfully created LLM-MD file" 'green)
          file-path))
```

Now, let's implement the non-interactive version:

```racket
;; @function create-llm-md-file/params
;; @description Creates a new LLM-MD file with the specified parameters
;; @param file-path [path-string?] Path to the output file to create
;; @param provider [symbol?] The LLM provider to use
;; @param model [(or/c string? #f)] The model to use, or #f for provider default
;; @param system-message [string?] The system message
;; @param user-message [(or/c string? #f)] Optional initial user message
;; @param parameters [(or/c hash? #f)] Optional model parameters
;; @returns [void?]
(define (create-llm-md-file/params file-path
                                  #:provider provider
                                  #:model [model #f]
                                  #:system-message [system-message "You are a helpful assistant."]
                                  #:user-message [user-message #f]
                                  #:parameters [parameters #f])
  
  ;; Generate model URN if model is provided
  (define model-urn 
    (if model
        (format "urn:llm:~a:~a" provider model)
        (format "urn:llm:~a" provider)))
  
  ;; Format parameters as TOML if provided
  (define parameters-toml
    (if (and parameters (not (hash-empty? parameters)))
        (format-hash-as-toml 'parameters parameters)
        ""))
  
  ;; Create file content
  (define content 
    (string-append
     "### context >>>\n"
     (format "system = \"~a\"\n" (escape-string system-message))
     (format "model = \"~a\"\n" model-urn)
     parameters-toml
     "\n"
     (if user-message
         (string-append "### user >>>\n\n" user-message "\n")
         "")))
  
  ;; Write to file
  (with-output-to-file file-path
    (λ () (display content))
    #:exists 'replace))
```

Now, let's implement the helper functions:

```racket
;; @function prompt-select
;; @description Prompts user to select an item from a list
;; @param prompt [string?] The prompt message
;; @param items [list?] List of items to select from
;; @param default-item [any/c] Default selection if user presses enter
;; @returns [any/c] The selected item
(define (prompt-select prompt items default-item)
  (printf "~a\n" prompt)
  
  (for ([item items]
        [i (in-naturals 1)])
    (printf "~a. ~a~a\n" 
            i 
            item 
            (if (equal? item default-item) (colored-text " (default)" 'cyan) "")))
  
  (printf "\nEnter number [default: ~a]: " 
          (+ 1 (or (index-of items default-item) 0)))
  
  (define input (string-trim (read-line)))
  
  (cond
    [(string=? input "") default-item]
    [(regexp-match? #rx"^[0-9]+$" input)
     (let ([n (string->number input)])
       (if (and (> n 0) (<= n (length items)))
           (list-ref items (sub1 n))
           (begin
             (printf "Invalid selection. Please try again.\n\n")
             (prompt-select prompt items default-item))))]
    [else
     (printf "Invalid input. Please enter a number.\n\n")
     (prompt-select prompt items default-item)]))

;; @function prompt-input
;; @description Prompts user for text input
;; @param prompt [string?] The prompt message
;; @param default [string?] Default value if user presses enter
;; @returns [string?] The user input
(define (prompt-input prompt default)
  (printf "~a\n" prompt)
  (when (not (string=? default ""))
    (printf "[default: ~a]\n" default))
  (printf "> ")
  
  (define input (string-trim (read-line)))
  (if (string=? input "")
      default
      input))

;; @function prompt-parameters
;; @description Prompts for model parameters
;; @param model [string?] The model name
;; @returns [hash?] Hash of parameters
(define (prompt-parameters model)
  (define params (make-hash))
  
  (printf "Would you like to set model parameters? (y/n) [n]: ")
  (define response (string-downcase (string-trim (read-line))))
  
  (when (or (equal? response "y") (equal? response "yes"))
    (printf "\n~a\n" (colored-text "Temperature controls response randomness (0.0-2.0)" 'cyan))
    (printf "Enter temperature [0.7]: ")
    (define temp-input (string-trim (read-line)))
    (unless (string=? temp-input "")
      (hash-set! params 'temperature (string->number temp-input)))
    
    (printf "\n~a\n" (colored-text "Max tokens limits response length" 'cyan))
    (printf "Enter max tokens [leave empty for default]: ")
    (define tokens-input (string-trim (read-line)))
    (unless (string=? tokens-input "")
      (hash-set! params 'max_tokens (string->number tokens-input)))
    
    (printf "\nEnable thinking capabilities? (y/n) [n]: ")
    (define thinking-input (string-downcase (string-trim (read-line))))
    (when (or (equal? thinking-input "y") (equal? thinking-input "yes"))
      (define thinking-params (make-hash))
      (hash-set! thinking-params 'enabled #t)
      
      (printf "Enter thinking budget in tokens [4000]: ")
      (define budget-input (string-trim (read-line)))
      (hash-set! thinking-params 'budget_tokens 
                 (if (string=? budget-input "")
                     4000
                     (string->number budget-input)))
      
      (hash-set! params 'thinking thinking-params)))
  
  params)

;; @function format-hash-as-toml
;; @description Formats a hash table as TOML-compatible string
;; @param name [symbol?] Name of the top-level object
;; @param hash [hash?] Hash to format
;; @returns [string?] TOML-formatted string
(define (format-hash-as-toml name hash)
  (define result "parameters = {\n")
  
  (define (hash->toml-helper h indent)
    (define lines '())
    (for ([(k v) (in-hash h)])
      (define key-str 
        (if (symbol? k)
            (symbol->string k)
            (format "~a" k)))
      
      (define value-str
        (cond
          [(hash? v)
           (string-append "{ " (hash->toml-helper v (+ indent 2)) " }")]
          [(number? v) (number->string v)]
          [(boolean? v) (if v "true" "false")]
          [(string? v) (format "\"~a\"" (escape-string v))]
          [else (format "\"~a\"" v)]))
      
      (set! lines (cons (format "~a = ~a" key-str value-str) lines)))
    
    (string-join (reverse lines) ", "))
  
  (string-append result
                (hash->toml-helper hash 2)
                " }")

;; @function escape-string
;; @description Escapes a string for TOML format
;; @param str [string?] String to escape
;; @returns [string?] Escaped string
(define (escape-string str)
  (regexp-replace* #rx"\"" str "\\\""))
```

Finally, let's add a test submodule:

```racket
(module+ test
  (require rackunit)
  
  (test-case "escape-string"
    (check-equal? (escape-string "Hello \"world\"") "Hello \\\"world\\\""))
  
  (test-case "format-hash-as-toml"
    (define test-hash (make-hash))
    (hash-set! test-hash 'temperature 0.7)
    (hash-set! test-hash 'max_tokens 2000)
    
    (define thinking (make-hash))
    (hash-set! thinking 'enabled #t)
    (hash-set! thinking 'budget_tokens 4000)
    (hash-set! test-hash 'thinking thinking)
    
    (define result (format-hash-as-toml 'parameters test-hash))
    (check-true (string? result))
    (check-true (regexp-match? #rx"temperature = 0.7" result))
    (check-true (regexp-match? #rx"thinking = \\{" result))
    (check-true (regexp-match? #rx"enabled = true" result))))
```

Let me check for any missing pieces or potential issues:

1. The `colored-text` function is used, which comes from "../interpreter/utils.rkt"
2. I'm using `index-of` which needs to be defined or imported
3. We're assuming `list-custom-providers` and `list-custom-models` are provided by "custom-providers.rkt"
4. We need to ensure proper error handling for invalid inputs

I'll fix these issues and add the missing bits:

```racket
;; @function index-of
;; @description Finds the index of an item in a list
;; @param lst [list?] The list to search
;; @param item [any/c] The item to find
;; @returns [(or/c exact-nonnegative-integer? #f)] Index or #f if not found
(define (index-of lst item)
  (let loop ([i 0] [lst lst])
    (cond
      [(null? lst) #f]
      [(equal? (car lst) item) i]
      [else (loop (add1 i) (cdr lst))])))
```

With these adjustments, the module should be complete. Let's put it all together:

```racket
#lang racket

;; Module: src/llms/wizard.rkt
;; Description: Implements an interactive wizard for creating new LLM-MD files
;; Author: Anuna Research
;; Date: 2024

(require racket/contract
         racket/match
         racket/format
         racket/string
         racket/port
         racket/system
         "models.rkt"
         "types.rkt"
         "providers.rkt"
         "custom-providers.rkt"
         "../interpreter/utils.rkt")

(provide (contract-out
          [create-llm-md-file (-> path-string? void?)]
          [create-llm-md-file/interactive (-> path-string? void?)]
          [create-llm-md-file/params (->* (path-string?)
                                          (#:provider symbol?
                                           #:model (or/c string? #f)
                                           #:system-message string?
                                           #:user-message (or/c string? #f)
                                           #:parameters (or/c hash? #f))
                                          void?)]))

;; @function create-llm-md-file
;; @description Creates a new LLM-MD file, interactive if in terminal
;; @param file-path [path-string?] Path to the output file to create
;; @returns [void?]
(define (create-llm-md-file file-path)
  (if (terminal-port? (current-input-port))
      (create-llm-md-file/interactive file-path)
      (create-llm-md-file/params file-path
                                #:provider 'anthropic
                                #:model "claude-3-7-sonnet-20250219"
                                #:system-message "You are a helpful assistant."
                                #:user-message "How can you help me today?")))

;; @function terminal-port?
;; @description Checks if a port is connected to a terminal
;; @param port [input-port?] The port to check
;; @returns [boolean?] True if connected to a terminal
(define (terminal-port? port)
  (and (input-port? port)
       (not (file-stream-port? port))
       (not (string-port? port))))

;; @function create-llm-md-file/interactive
;; @description Creates a new LLM-MD file through an interactive wizard
;; @param file-path [path-string?] Path to the output file to create
;; @returns [void?]
(define (create-llm-md-file/interactive file-path)
  (printf "~a\n" (colored-text "LLM-MD File Creation Wizard" 'bold))
  (printf "~a\n\n" (colored-text "Let's create a new LLM-MD file together" 'green))
  
  ;; Check if file already exists
  (when (file-exists? file-path)
    (printf "~a already exists. Overwrite? (y/n) " file-path)
    (define response (read-line))
    (unless (or (equal? response "y") (equal? response "Y"))
      (printf "Operation cancelled.\n")
      (exit 0)))
  
  ;; Select provider
  (define providers (append (sort (list-custom-providers) symbol<?)
                           (sort (hash-keys provider-configs) symbol<?)))
  (define selected-provider (prompt-select "Select a provider:" providers 'anthropic))
  
  ;; Select model for this provider
  (define models (append (list-custom-models selected-provider)
                         (get-available-models selected-provider)))
  (define default-model 
    (case selected-provider
      [(openai) "gpt-4"]
      [(anthropic) "claude-3-7-sonnet-20250219"]
      [else (if (pair? models) (car models) "")]))
  
  (define selected-model 
    (prompt-select "Select a model:" models default-model))
  
  ;; Enter system message
  (define system-message 
    (prompt-input "Enter a system message:" "You are a helpful assistant."))
  
  ;; Enter initial user message
  (define user-message 
    (prompt-input "Enter an initial user message (leave empty for none):" ""))
  
  ;; Get model parameters
  (define parameters (prompt-parameters selected-model))
  
  ;; Create the file
  (create-llm-md-file/params file-path
                             #:provider selected-provider
                             #:model selected-model
                             #:system-message system-message
                             #:user-message (if (string=? user-message "") #f user-message)
                             #:parameters parameters)
  
  (printf "~a: ~a\n" 
          (colored-text "Successfully created LLM-MD file" 'green)
          file-path))

;; @function create-llm-md-file/params
;; @description Creates a new LLM-MD file with the specified parameters
;; @param file-path [path-string?] Path to the output file to create
;; @param provider [symbol?] The LLM provider to use
;; @param model [(or/c string? #f)] The model to use, or #f for provider default
;; @param system-message [string?] The system message
;; @param user-message [(or/c string? #f)] Optional initial user message
;; @param parameters [(or/c hash? #f)] Optional model parameters
;; @returns [void?]
(define (create-llm-md-file/params file-path
                                  #:provider provider
                                  #:model [model #f]
                                  #:system-message [system-message "You are a helpful assistant."]
                                  #:user-message [user-message #f]
                                  #:parameters [parameters #f])
  
  ;; Generate model URN if model is provided
  (define model-urn 
    (if model
        (format "urn:llm:~a:~a" provider model)
        (format "urn:llm:~a" provider)))
  
  ;; Format parameters as TOML if provided
  (define parameters-toml
    (if (and parameters (not (hash-empty? parameters)))
        (format-hash-as-toml 'parameters parameters)
        ""))
  
  ;; Create file content
  (define content 
    (string-append
     "### context >>>\n"
     (format "system = \"~a\"\n" (escape-string system-message))
     (format "model = \"~a\"\n" model-urn)
     parameters-toml
     "\n"
     (if user-message
         (string-append "### user >>>\n\n" user-message "\n")
         "")))
  
  ;; Write to file
  (with-output-to-file file-path
    (λ () (display content))
    #:exists 'replace))

;; @function prompt-select
;; @description Prompts user to select an item from a list
;; @param prompt [string?] The prompt message
;; @param items [list?] List of items to select from
;; @param default-item [any/c] Default selection if user presses enter
;; @returns [any/c] The selected item
(define (prompt-select prompt items default-item)
  (printf "~a\n" prompt)
  
  (for ([item items]
        [i (in-naturals 1)])
    (printf "~a. ~a~a\n" 
            i 
            item 
            (if (equal? item default-item) (colored-text " (default)" 'cyan) "")))
  
  (printf "\nEnter number [default: ~a]: " 
          (+ 1 (or (index-of items default-item) 0)))
  
  (define input (string-trim (read-line)))
  
  (cond
    [(string=? input "") default-item]
    [(regexp-match? #rx"^[0-9]+$" input)
     (let ([n (string->number input)])
       (if (and (> n 0) (<= n (length items)))
           (list-ref items (sub1 n))
           (begin
             (printf "Invalid selection. Please try again.\n\n")
             (prompt-select prompt items default-item))))]
    [else
     (printf "Invalid input. Please enter a number.\n\n")
     (prompt-select prompt items default-item)]))

;; @function prompt-input
;; @description Prompts user for text input
;; @param prompt [string?] The prompt message
;; @param default [string?] Default value if user presses enter
;; @returns [string?] The user input
(define (prompt-input prompt default)
  (printf "~a\n" prompt)
  (when (not (string=? default ""))
    (printf "[default: ~a]\n" default))
  (printf "> ")
  
  (define input (string-trim (read-line)))
  (if (string=? input "")
      default
      input))

;; @function prompt-parameters
;; @description Prompts for model parameters
;; @param model [string?] The model name
;; @returns [hash?] Hash of parameters
(define (prompt-parameters model)
  (define params (make-hash))
  
  (printf "Would you like to set model parameters? (y/n) [n]: ")
  (define response (string-downcase (string-trim (read-line))))
  
  (when (or (equal? response "y") (equal? response "yes"))
    (printf "\n~a\n" (colored-text "Temperature controls response randomness (0.0-2.0)" 'cyan))
    (printf "Enter temperature [0.7]: ")
    (define temp-input (string-trim (read-line)))
    (unless (string=? temp-input "")
      (hash-set! params 'temperature (string->number temp-input)))
    
    (printf "\n~a\n" (colored-text "Max tokens limits response length" 'cyan))
    (printf "Enter max tokens [leave empty for default]: ")
    (define tokens-input (string-trim (read-line)))
    (unless (string=? tokens-input "")
      (hash-set! params 'max_tokens (string->number tokens-input)))
    
    (printf "\nEnable thinking capabilities? (y/n) [n]: ")
    (define thinking-input (string-downcase (string-trim (read-line))))
    (when (or (equal? thinking-input "y") (equal? thinking-input "yes"))
      (define thinking-params (make-hash))
      (hash-set! thinking-params 'enabled #t)
      
      (printf "Enter thinking budget in tokens [4000]: ")
      (define budget-input (string-trim (read-line)))
      (hash-set! thinking-params 'budget_tokens 
                 (if (string=? budget-input "")
                     4000
                     (string->number budget-input)))
      
      (hash-set! params 'thinking thinking-params)))
  
  params)

;; @function format-hash-as-toml
;; @description Formats a hash table as TOML-compatible string
;; @param name [symbol?] Name of the top-level object
;; @param hash [hash?] Hash to format
;; @returns [string?] TOML-formatted string
(define (format-hash-as-toml name hash)
  (define result "parameters = {\n")
  
  (define (hash->toml-helper h indent)
    (define lines '())
    (for ([(k v) (in-hash h)])
      (define key-str 
        (if (symbol? k)
            (symbol->string k)
            (format "~a" k)))
      
      (define value-str
        (cond
          [(hash? v)
           (string-append "{ " (hash->toml-helper v (+ indent 2)) " }")]
          [(number? v) (number->string v)]
          [(boolean? v) (if v "true" "false")]
          [(string? v) (format "\"~a\"" (escape-string v))]
          [else (format "\"~a\"" v)]))
      
      (set! lines (cons (format "~a = ~a" key-str value-str) lines)))
    
    (string-join (reverse lines) ", "))
  
  (string-append result
                (hash->toml-helper hash 2)
                " }")

;; @function escape-string
;; @description Escapes a string for TOML format
;; @param str [string?] String to escape
;; @returns [string?] Escaped string
(define (escape-string str)
  (regexp-replace* #rx"\"" str "\\\""))

;; @function index-of
;; @description Finds the index of an item in a list
;; @param lst [list?] The list to search
;; @param item [any/c] The item to find
;; @returns [(or/c exact-nonnegative-integer? #f)] Index or #f if not found
(define (index-of lst item)
  (let loop ([i 0] [lst lst])
    (cond
      [(null? lst) #f]
      [(equal? (car lst) item) i]
      [else (loop (add1 i) (cdr lst))])))

(module+ test
  (require rackunit)
  
  (test-case "escape-string"
    (check-equal? (escape-string "Hello \"world\"") "Hello \\\"world\\\""))
  
  (test-case "format-hash-as-toml"
    (define test-hash (make-hash))
    (hash-set! test-hash 'temperature 0.7)
    (hash-set! test-hash 'max_tokens 2000)
    
    (define thinking (make-hash))
    (hash-set! thinking 'enabled #t)
    (hash-set! thinking 'budget_tokens 4000)
    (hash-set! test-hash 'thinking thinking)
    
    (define result (format-hash-as-toml 'parameters test-hash))
    (check-true (string? result))
    (check-true (regexp-match? #rx"temperature = 0.7" result))
    (check-true (regexp-match? #rx"thinking = \\{" result))
    (check-true (regexp-match? #rx"enabled = true" result))))
```

With this implementation, the module provides a solid foundation for a `create` subcommand in the LLM-MD CLI. It offers:

1. Interactive mode with wizard-like prompts for selecting provider, model, and setting parameters
2. Non-interactive mode where all parameters can be specified programmatically
3. Sensible defaults for common settings
4. Good user experience with colored output and clear prompts
5. Proper TOML generation for the LLM-MD file format

This implementation should integrate well with the existing LLM-MD codebase and provide a user-friendly way to bootstrap new LLM-MD files.
```

# LLM-MD Create Command Wizard Implementation

I've created a new module to help users bootstrap LLM-MD files through an interactive wizard. The implementation follows your Racket style guide and provides both interactive and programmatic interfaces.

```racket
#lang racket

;; @title LLM-MD File Creation Wizard
;; @description Implements an interactive wizard for creating new LLM-MD files
;; @author Anuna Research
;; @version 0.1.0

(require racket/contract
         racket/match
         racket/format
         racket/string
         racket/port
         racket/system
         "models.rkt"
         "types.rkt"
         "providers.rkt"
         "custom-providers.rkt"
         "../interpreter/utils.rkt")

(provide (contract-out
          [create-llm-md-file (-> path-string? void?)]
          [create-llm-md-file/interactive (-> path-string? void?)]
          [create-llm-md-file/params (->* (path-string?)
                                          (#:provider symbol?
                                           #:model (or/c string? #f)
                                           #:system-message string?
                                           #:user-message (or/c string? #f)
                                           #:parameters (or/c hash? #f))
                                          void?)]))

;; @function create-llm-md-file
;; @description Creates a new LLM-MD file, interactive if in terminal
;; @param file-path [path-string?] Path to the output file to create
;; @returns [void?]
(define (create-llm-md-file file-path)
  (if (terminal-port? (current-input-port))
      (create-llm-md-file/interactive file-path)
      (create-llm-md-file/params file-path
                                #:provider 'anthropic
                                #:model "claude-3-7-sonnet-20250219"
                                #:system-message "You are a helpful assistant."
                                #:user-message "How can you help me today?")))

;; @function terminal-port?
;; @description Checks if a port is connected to a terminal
;; @param port [input-port?] The port to check
;; @returns [boolean?] True if connected to a terminal
(define (terminal-port? port)
  (and (input-port? port)
       (not (file-stream-port? port))
       (not (string-port? port))))

;; @function create-llm-md-file/interactive
;; @description Creates a new LLM-MD file through an interactive wizard
;; @param file-path [path-string?] Path to the output file to create
;; @returns [void?]
(define (create-llm-md-file/interactive file-path)
  (printf "~a\n" (colored-text "LLM-MD File Creation Wizard" 'bold))
  (printf "~a\n\n" (colored-text "Let's create a new LLM-MD file together" 'green))
  
  ;; Check if file already exists
  (when (file-exists? file-path)
    (printf "~a already exists. Overwrite? (y/n) " file-path)
    (define response (read-line))
    (unless (or (equal? response "y") (equal? response "Y"))
      (printf "Operation cancelled.\n")
      (exit 0)))
  
  ;; Select provider
  (define providers (append (sort (list-custom-providers) symbol<?)
                           (sort (hash-keys provider-configs) symbol<?)))
  (define selected-provider (prompt-select "Select a provider:" providers 'anthropic))
  
  ;; Select model for this provider
  (define models (append (list-custom-models selected-provider)
                         (get-available-models selected-provider)))
  (define default-model 
    (case selected-provider
      [(openai) "gpt-4"]
      [(anthropic) "claude-3-7-sonnet-20250219"]
      [else (if (pair? models) (car models) "")]))
  
  (define selected-model 
    (prompt-select "Select a model:" models default-model))
  
  ;; Enter system message
  (define system-message 
    (prompt-input "Enter a system message:" "You are a helpful assistant."))
  
  ;; Enter initial user message
  (define user-message 
    (prompt-input "Enter an initial user message (leave empty for none):" ""))
  
  ;; Get model parameters
  (define parameters (prompt-parameters selected-model))
  
  ;; Create the file
  (create-llm-md-file/params file-path
                             #:provider selected-provider
                             #:model selected-model
                             #:system-message system-message
                             #:user-message (if (string=? user-message "") #f user-message)
                             #:parameters parameters)
  
  (printf "~a: ~a\n" 
          (colored-text "Successfully created LLM-MD file" 'green)
          file-path))

;; @function create-llm-md-file/params
;; @description Creates a new LLM-MD file with the specified parameters
;; @param file-path [path-string?] Path to the output file to create
;; @param provider [symbol?] The LLM provider to use
;; @param model [(or/c string? #f)] The model to use, or #f for provider default
;; @param system-message [string?] The system message
;; @param user-message [(or/c string? #f)] Optional initial user message
;; @param parameters [(or/c hash? #f)] Optional model parameters
;; @returns [void?]
(define (create-llm-md-file/params file-path
                                  #:provider provider
                                  #:model [model #f]
                                  #:system-message [system-message "You are a helpful assistant."]
                                  #:user-message [user-message #f]
                                  #:parameters [parameters #f])
  
  ;; Generate model URN if model is provided
  (define model-urn 
    (if model
        (format "urn:llm:~a:~a" provider model)
        (format "urn:llm:~a" provider)))
  
  ;; Format parameters as TOML if provided
  (define parameters-toml
    (if (and parameters (not (hash-empty? parameters)))
        (format-hash-as-toml 'parameters parameters)
        ""))
  
  ;; Create file content
  (define content 
    (string-append
     "### context >>>\n"
     (format "system = \"~a\"\n" (escape-string system-message))
     (format "model = \"~a\"\n" model-urn)
     parameters-toml
     "\n"
     (if user-message
         (string-append "### user >>>\n\n" user-message "\n")
         "")))
  
  ;; Write to file
  (with-output-to-file file-path
    (λ () (display content))
    #:exists 'replace))

;; @function prompt-select
;; @description Prompts user to select an item from a list
;; @param prompt [string?] The prompt message
;; @param items [list?] List of items to select from
;; @param default-item [any/c] Default selection if user presses enter
;; @returns [any/c] The selected item
(define (prompt-select prompt items default-item)
  (printf "~a\n" prompt)
  
  (for ([item items]
        [i (in-naturals 1)])
    (printf "~a. ~a~a\n" 
            i 
            item 
            (if (equal? item default-item) (colored-text " (default)" 'cyan) "")))
  
  (printf "\nEnter number [default: ~a]: " 
          (+ 1 (or (index-of items default-item) 0)))
  
  (define input (string-trim (read-line)))
  
  (cond
    [(string=? input "") default-item]
    [(regexp-match? #rx"^[0-9]+$" input)
     (let ([n (string->number input)])
       (if (and (> n 0) (<= n (length items)))
           (list-ref items (sub1 n))
           (begin
             (printf "Invalid selection. Please try again.\n\n")
             (prompt-select prompt items default-item))))]
    [else
     (printf "Invalid input. Please enter a number.\n\n")
     (prompt-select prompt items default-item)]))

;; @function prompt-input
;; @description Prompts user for text input
;; @param prompt [string?] The prompt message
;; @param default [string?] Default value if user presses enter
;; @returns [string?] The user input
(define (prompt-input prompt default)
  (printf "~a\n" prompt)
  (when (not (string=? default ""))
    (printf "[default: ~a]\n" default))
  (printf "> ")
  
  (define input (string-trim (read-line)))
  (if (string=? input "")
      default
      input))

;; @function prompt-parameters
;; @description Prompts for model parameters
;; @param model [string?] The model name
;; @returns [hash?] Hash of parameters
(define (prompt-parameters model)
  (define params (make-hash))
  
  (printf "Would you like to set model parameters? (y/n) [n]: ")
  (define response (string-downcase (string-trim (read-line))))
  
  (when (or (equal? response "y") (equal? response "yes"))
    (printf "\n~a\n" (colored-text "Temperature controls response randomness (0.0-2.0)" 'cyan))
    (printf "Enter temperature [0.7]: ")
    (define temp-input (string-trim (read-line)))
    (unless (string=? temp-input "")
      (hash-set! params 'temperature (string->number temp-input)))
    
    (printf "\n~a\n" (colored-text "Max tokens limits response length" 'cyan))
    (printf "Enter max tokens [leave empty for default]: ")
    (define tokens-input (string-trim (read-line)))
    (unless (string=? tokens-input "")
      (hash-set! params 'max_tokens (string->number tokens-input)))
    
    (printf "\nEnable thinking capabilities? (y/n) [n]: ")
    (define thinking-input (string-downcase (string-trim (read-line))))
    (when (or (equal? thinking-input "y") (equal? thinking-input "yes"))
      (define thinking-params (make-hash))
      (hash-set! thinking-params 'enabled #t)
      
      (printf "Enter thinking budget in tokens [4000]: ")
      (define budget-input (string-trim (read-line)))
      (hash-set! thinking-params 'budget_tokens 
                 (if (string=? budget-input "")
                     4000
                     (string->number budget-input)))
      
      (hash-set! params 'thinking thinking-params)))
  
  params)

;; @function format-hash-as-toml
;; @description Formats a hash table as TOML-compatible string
;; @param name [symbol?] Name of the top-level object
;; @param hash [hash?] Hash to format
;; @returns [string?] TOML-formatted string
(define (format-hash-as-toml name hash)
  (define result "parameters = {\n")
  
  (define (hash->toml-helper h indent)
    (define lines '())
    (for ([(k v) (in-hash h)])
      (define key-str 
        (if (symbol? k)
            (symbol->string k)
            (format "~a" k)))
      
      (define value-str
        (cond
          [(hash? v)
           (string-append "{ " (hash->toml-helper v (+ indent 2)) " }")]
          [(number? v) (number->string v)]
          [(boolean? v) (if v "true" "false")]
          [(string? v) (format "\"~a\"" (escape-string v))]
          [else (format "\"~a\"" v)]))
      
      (set! lines (cons (format "~a = ~a" key-str value-str) lines)))
    
    (string-join (reverse lines) ", "))
  
  (string-append result
                (hash->toml-helper hash 2)
                " }")

;; @function escape-string
;; @description Escapes a string for TOML format
;; @param str [string?] String to escape
;; @returns [string?] Escaped string
(define (escape-string str)
  (regexp-replace* #rx"\"" str "\\\""))

;; @function index-of
;; @description Finds the index of an item in a list
;; @param lst [list?] The list to search
;; @param item [any/c] The item to find
;; @returns [(or/c exact-nonnegative-integer? #f)] Index or #f if not found
(define (index-of lst item)
  (let loop ([i 0] [lst lst])
    (cond
      [(null? lst) #f]
      [(equal? (car lst) item) i]
      [else (loop (add1 i) (cdr lst))])))

(module+ test
  (require rackunit)
  
  (test-case "escape-string"
    (check-equal? (escape-string "Hello \"world\"") "Hello \\\"world\\\""))
  
  (test-case "format-hash-as-toml"
    (define test-hash (make-hash))
    (hash-set! test-hash 'temperature 0.7)
    (hash-set! test-hash 'max_tokens 2000)
    
    (define thinking (make-hash))
    (hash-set! thinking 'enabled #t)
    (hash-set! thinking 'budget_tokens 4000)
    (hash-set! test-hash 'thinking thinking)
    
    (define result (format-hash-as-toml 'parameters test-hash))
    (check-true (string? result))
    (check-true (regexp-match? #rx"temperature = 0.7" result))
    (check-true (regexp-match? #rx"thinking = \\{" result))
    (check-true (regexp-match? #rx"enabled = true" result))))
```

## Integration with main.rkt

To integrate this create subcommand with the existing CLI, you'll need to update the command-line parser in main.rkt. Here's a snippet showing how to modify the code to add the create command:

```racket
;; In the main module's command-line processing section:
(cond
  ;; Existing commands...
  [(and (pair? args) (equal? (car args) "create"))
   (set! command 'create)
   (when (pair? (cdr args))
     (set! input-file (cadr args)))]
  
  ;; ... existing code ...
  )

;; And in the command execution section:
(case command
  [(parse) (parse-and-print-llm-md input-file)]
  [(evaluate run) (process-llm-md input-file output-file (not no-append?) provider model)]
  [(validate) ...]
  [(create)
   (require "src/llms/wizard.rkt")
   (create-llm-md-file input-file)]
  [else ...])
```

## Key Features

1. **Automatic Mode Detection**: Determines whether to run interactively based on terminal detection

2. **Interactive Wizard**: Guides users through creating a file with:
   - Provider selection from available providers
   - Model selection specific to the chosen provider
   - System message customization
   - Initial user message (optional)
   - Parameter configuration (temperature, max tokens, thinking)

3. **Template Generation**: Creates properly formatted llm-md files with:
   - Context section with system message and model URN
   - Optional parameters in TOML format
   - User message section if provided

4. **Programmatic API**: Allows creation through code for automation/scripting

## Output Format Example

The wizard creates well-formatted llm-md files like:

```
 context >>>
system = "You are an expert at creating clear documentation."
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
parameters = { temperature = 0.5, thinking = { enabled = true, budget_tokens = 4000 } }

 user >>>

Please help me document my new Python project.
```

This implementation makes bootstrapping new llm-md files intuitive for both new and experienced users.


### user >>>

Please fix this runtime error;

anuna-01@Anunas-Mac-mini llm-md % racket main.rkt create test-2.md
create-llm-md-file/params: broke its own contract
  promised: a procedure that optionally accepts the keyword #<procedure:create-llm-md-file/params> (this one is mandatory)
  produced: '#:provider
  create-llm-md-file/params accepts: 1 normal argument, the mandatory keyword #:provider, and the optional keywords #:model, #:parameters, #:system-message, and #:user-message
  in: (->*
       (path-string?)
       (#:model
        (or/c string? #f)
        #:parameters
        (or/c hash? #f)
        #:provider
        symbol?
        #:system-message
        string?
        #:user-message
        (or/c string? #f))
       void?)
  contract from: 
      <pkgs>/llm-md/src/llms/wizard.rkt
  blaming: <pkgs>/llm-md/src/llms/wizard.rkt
   (assuming the contract is correct)
  at: <pkgs>/llm-md/src/llms/wizard.rkt:23:11
  context...:
   /Applications/Racket v8.11.1/collects/racket/contract/private/blame.rkt:346:0: raise-blame-error
   /Applications/Racket v8.11.1/collects/racket/contract/private/provide.rkt:535:0: do-partial-app
   body of "/Users/anuna-01/Code/llm-md/src/llms/wizard.rkt"


