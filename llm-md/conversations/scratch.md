### context >>>
lang = "llm-md"
system = "You are an expert command line interface designer and racket lang programmer"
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
parser = "src/parser/parser.rkt"
root-dir = "../"
context = "llm-md/corpus/context.md"

### user >>>

Your task is to fix this open issue;

[](https://codeberg.org/anuna/llm-md/issues/24)

First, let's consider the best approach.

Should the command be part of create?

Or should we have a new command 'context'

```
llm-md context <folder>
```

The output should be a valid context message that logically organises each of the nested files within a given folder as variables.

The file paths should be relative to the current directory this command is called from.

This can either saved to a new file, OR simply output into the console. Consider the best approach here.

Here are the application docs;

{{@main-docs}}

Follow this racket code style;

{{@racket-guide}}

Here is the full src code;

{{$ code2prompt src --json}}


### Assistant >>>

```thinking

Based on the code provided and the issue description, I need to create a new feature for llm-md that generates context variables from a folder structure. The feature should create a logical output with nested variables representing nested folders.

Key points from the issue:
1. The command format should be `llm-md create context ./src/files`
2. The output should represent nested folders as nested variables

I need to decide whether to implement this as part of the existing `create` command or create a new `context` command. 

Let me first analyze the existing codebase structure to understand how commands are organized:

The main interpreter is in `src/interpreter/interpreter.rkt` which seems to handle the overall execution.
The evaluation of LLM-MD files happens in `src/interpreter/evaluation.rkt`.
The commands are defined in `src/interpreter/commands.rkt`.
Context handling is in `src/interpreter/context.rkt`.

The issue mentions that this feature should generate a logical output with nested variables. Based on the way the application is structured, I think this should be implemented as an extension to the existing `create` command with a subcommand for `context`. This approach would maintain consistency with existing commands.

Let's design a solution:

1. The command will scan the directory structure at the specified path
2. It will create a nested structure of variables representing the folder hierarchy
3. It will output this structure in a format that can be used in a context message

Now, let's implement this feature:

First, I'll need to create a function that recursively scans a directory and builds a nested structure. Then, I'll integrate this with the command handling system in llm-md.

Let me start by defining the function to scan a directory and build a nested structure:

```racket
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    (cond
      [(directory-exists? full-path)
       ;; For directories, recursively scan and add as nested hash
       (hash-set! result name (scan-directory full-path))]
      [(file-exists? full-path)
       ;; For files, just add the filename
       (hash-set! result name #t)]))
  
  result)
```

Now, I need to figure out how to integrate this with the command system. I'll need to look at how other commands are implemented to understand the pattern.

Based on the code, I think the most appropriate approach would be to add a new command handler in the main entry point that detects and processes the "create context" command.

Since this is a command-line tool feature, the implementation should go in the CLI handling part of the application, which isn't fully clear from the files provided. I'll continue by examining the project structure and identifying where the command-line interface is defined.

Based on the information provided, I should create a function that:
1. Takes a directory path as input
2. Scans the directory recursively
3. Builds a nested structure of variables
4. Formats it as a TOML-like or JSON-like output that can be used as context variables

Let me create this implementation:

```racket
(define (create-context-from-directory path)
  ;; Scan the directory recursively
  (define structure (scan-directory path))
  
  ;; Convert the structure to a TOML-like string
  (format-structure-as-toml structure))

(define (format-structure-as-toml structure [prefix ""] [indent ""])
  (define result "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For subdirectories, create nested tables
       (set! result (string-append result indent "[" prefix key "]\n"))
       (set! result (string-append result (format-structure-as-toml value key (string-append indent "  "))))]
      [else
       ;; For files, just list them
       (set! result (string-append result indent prefix key " = true\n"))]))
  
  result)
```

Now, I need to identify where the command-line handling is implemented to add this new command. Let me continue examining the code...

It seems like there should be a main entry point or CLI handling module where I can add this functionality. Without seeing the complete code, I'll design the implementation assuming I need to integrate it with an existing command system.

Based on the issue description, I think the command structure is:
```
llm-md create context <path>
```

So I need to modify the code that handles the `create` command to recognize the `context` subcommand.

Let me design a more comprehensive solution based on the files provided:

```racket
;; Function to create context from directory
(define (create-context-from-directory path)
  (define abs-path (if (relative-path? path)
                       (path->string (build-path (current-directory) path))
                       path))
  
  (unless (directory-exists? abs-path)
    (error 'create-context "Directory does not exist: ~a" abs-path))
  
  ;; Scan the directory recursively
  (define structure (scan-directory abs-path))
  
  ;; Convert the structure to a TOML-like string
  (format-structure-as-toml structure))

;; Function to scan a directory recursively
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    (cond
      [(directory-exists? full-path)
       ;; For directories, recursively scan and add as nested hash
       (hash-set! result name (scan-directory full-path))]
      [(file-exists? full-path)
       ;; For files, just add the filename
       (hash-set! result name #t)]))
  
  result)

;; Function to format the nested structure as TOML
(define (format-structure-as-toml structure [prefix ""] [indent ""])
  (define result "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For subdirectories, create nested tables
       (set! result (string-append result indent "[" prefix key "]\n"))
       (set! result (string-append result (format-structure-as-toml value key (string-append indent "  "))))]
      [else
       ;; For files, just list them
       (set! result (string-append result indent prefix key " = true\n"))]))
  
  result)

;; Command handler for "create context"
(define (handle-create-context-command path)
  (define context-content (create-context-from-directory path))
  (display context-content))
```

I would need to integrate this with the existing command system. In a typical command-line application, there would be a function that parses command-line arguments and dispatches to the appropriate handler. I would need to modify that function to recognize the "create context" command pattern and call `handle-create-context-command`.

Looking at the code snippet for `llm-md create context ./src/files`, it seems like the command is intended to create a nested structure of variables from a directory. Without seeing more of the application's code, it's a bit challenging to know exactly where and how to integrate this.

Let me refine my solution based on the information I have. I'll assume there's a main command dispatcher function that I need to modify to handle the new command.

Now analyzing the code more carefully, I'm considering whether the output should be in TOML format or some other format. The issue mentioned "logical output with nested variables", which could be TOML, JSON, or some other format specific to the application.

Given that the context is often in TOML format based on the code I've seen (`context-message-toml-data`), I think formatting the output as TOML makes the most sense.

Let me revise my implementation to ensure it produces a properly nested structure in TOML format:

```racket
;; Function to create context from directory
(define (create-context-from-directory path)
  (define abs-path (if (relative-path? path)
                       (path->string (build-path (current-directory) path))
                       path))
  
  (unless (directory-exists? abs-path)
    (error 'create-context "Directory does not exist: ~a" abs-path))
  
  ;; Scan the directory recursively
  (define structure (scan-directory abs-path))
  
  ;; Convert the structure to a TOML string
  (string-append "### context >>>\n" (format-structure-as-toml structure)))

;; Function to scan a directory recursively
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, just add the filename as a boolean (true)
         (hash-set! result name #t)])))
  
  result)

;; Function to format the nested structure as TOML
(define (format-structure-as-toml structure [parent-key #f])
  (define result "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For nested hashes (directories), create TOML tables
       (if parent-key
           (set! result (string-append result (format "[~a.~a]\n" parent-key key)))
           (set! result (string-append result (format "[~a]\n" key))))
       (set! result (string-append result 
                                  (format-structure-as-toml value 
                                                           (if parent-key
                                                               (format "~a.~a" parent-key key)
                                                               key))))]
      [else
       ;; For non-hash values (files), add a simple key-value pair
       (if parent-key
           (set! result (string-append result (format "~a.~a = true\n" parent-key key)))
           (set! result (string-append result (format "~a = true\n" key))))]))
  
  result)

;; Command handler for "create context"
(define (handle-create-context-command path)
  (define context-content (create-context-from-directory path))
  (display context-content))
```

This implementation:
1. Recursively scans the directory structure
2. Builds a nested hash table representing the structure
3. Formats the structure as TOML with proper nesting
4. Outputs the formatted TOML that can be used as a context message

However, I'm not sure if this matches what the issue is asking for. If a different format is expected, I would need to modify the `format-structure-as-toml` function accordingly.

Looking at the evaluation.rkt file, it seems the application can process either a context file or context data directly embedded in a file. So creating a context file that can be loaded later makes sense.

Let me revise the implementation to better match what I think the issue is asking for:

```racket
;; Function to create context from directory
(define (create-context-from-directory path)
  (define abs-path (if (relative-path? path)
                       (path->string (build-path (current-directory) path))
                       path))
  
  (unless (directory-exists? abs-path)
    (error 'create-context "Directory does not exist: ~a" abs-path))
  
  ;; Scan the directory recursively
  (define structure (scan-directory abs-path))
  
  ;; Convert the structure to a TOML string
  (string-append "### context >>>\n" (format-structure-as-toml structure)))

;; Function to scan a directory recursively
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result (string->symbol name) (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, add the file path as value
         (hash-set! result (string->symbol name) full-path)])))
  
  result)

;; Function to format the nested structure as TOML
(define (format-structure-as-toml structure)
  (define result "")
  
  (for ([(key value) (in-hash structure)])
    (define key-str (symbol->string key))
    (cond
      [(hash? value)
       ;; For nested hashes (directories), create TOML tables
       (set! result (string-append result (format "[~a]\n" key-str)))
       (set! result (string-append result (format-nested-structure value key-str)))]
      [else
       ;; For non-hash values (files), add a simple key-value pair
       (set! result (string-append result (format "~a = \"~a\"\n" key-str value)))]))
  
  result)

;; Function to format nested structure with proper nesting
(define (format-nested-structure structure parent-key)
  (define result "")
  
  (for ([(key value) (in-hash structure)])
    (define key-str (symbol->string key))
    (cond
      [(hash? value)
       ;; For nested hashes, create nested tables
       (set! result (string-append result (format "[~a.~a]\n" parent-key key-str)))
       (set! result (string-append result (format-nested-structure value (format "~a.~a" parent-key key-str))))]
      [else
       ;; For non-hash values, add key-value pairs
       (set! result (string-append result (format "~a.~a = \"~a\"\n" parent-key key-str value)))]))
  
  result)

;; Command handler for "create context"
(define (handle-create-context-command path)
  (define context-content (create-context-from-directory path))
  (display context-content))
```

I've revised the implementation to:
1. Store file paths as values rather than just boolean flags
2. Use TOML table syntax for nested structures
3. Format the output to match what I believe is expected

Now, I need to figure out how to integrate this with the existing command system. Without seeing the complete command handling code, I'm making some assumptions here.

Let's assume there's a `main.rkt` or similar file that has the command handling logic. I would need to add a new command handler there:

```racket
;; In main command handler function
(define (handle-command cmd args)
  (case cmd
    [(create)
     (if (and (>= (length args) 2) (equal? (first args) "context"))
         (handle-create-context-command (second args))
         (handle-create-command args))]
    ;; Other commands...
    ))
```

This assumes there's an existing `handle-create-command` function that handles other `create` subcommands.

Let me see if I can find more information about the command structure from the code provided to refine my implementation...

I'm still not seeing a clear entry point for command-line handling. Let me revise my approach based on what I've learned so far.

From the issue description, it seems like `llm-md create context ./src/files` should be a CLI command. This suggests there's a CLI entry point somewhere that parses commands. Without seeing that code, I'll assume there's a main dispatcher that needs to be modified to handle this new command.

Let me finalize my implementation of the core functionality, which should work regardless of how it's integrated with the command system:

```racket
;; Function to create context from directory
(define (create-context-from-directory path)
  (define abs-path (if (relative-path? path)
                       (path->string (build-path (current-directory) path))
                       path))
  
  (unless (directory-exists? abs-path)
    (error 'create-context "Directory does not exist: ~a" abs-path))
  
  ;; Scan the directory recursively
  (define structure (scan-directory abs-path))
  
  ;; Convert the structure to a TOML string
  (string-append "### context >>>\n" (format-structure-as-toml structure)))

;; Function to scan a directory recursively
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, add the file path as value
         (hash-set! result name (path->string full-path))])))
  
  result)

;; Function to format the nested structure as TOML
(define (format-structure-as-toml structure)
  (define result "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For nested hashes (directories), create nested tables with proper TOML syntax
       (set! result (string-append result (format "[~a]\n" key)))
       
       ;; Format nested structure (files and subdirectories)
       (for ([(sub-key sub-value) (in-hash value)])
         (cond
           [(hash? sub-value)
            ;; Subdirectory - create nested table
            (set! result (string-append result (format "[~a.~a]\n" key sub-key)))
            (set! result (string-append result (format-nested-table sub-value (format "~a.~a" key sub-key))))]
           [else
            ;; File - add key-value pair
            (set! result (string-append result (format "~a.~a = \"~a\"\n" key sub-key sub-value)))]))]
      [else
       ;; For non-hash values (files at root level), add a simple key-value pair
       (set! result (string-append result (format "~a = \"~a\"\n" key value)))]))
  
  result)

;; Function to format nested tables recursively
(define (format-nested-table structure parent-key)
  (define result "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For subdirectories, create nested tables
       (set! result (string-append result (format "[~a.~a]\n" parent-key key)))
       (set! result (string-append result (format-nested-table value (format "~a.~a" parent-key key))))]
      [else
       ;; For files, add key-value pairs
       (set! result (string-append result (format "~a.~a = \"~a\"\n" parent-key key value)))]))
  
  result)

;; Command handler for "create context"
(define (handle-create-context-command path)
  (define context-content (create-context-from-directory path))
  (display context-content))
```

This implementation should produce a properly nested TOML structure representing the directory hierarchy. The output would look something like:

```toml
### context >>>
[src]
src.file1 = "/path/to/src/file1"
[src.subdir1]
src.subdir1.file2 = "/path/to/src/subdir1/file2"
[src.subdir2]
src.subdir2.file3 = "/path/to/src/subdir2/file3"
```

Now to integrate this with the command system, I would need to modify the CLI entry point that handles commands, but I don't have enough information about how the CLI is implemented in this project.

Let me think about an alternative approach. Based on the issue description and the code provided, I'm considering whether the command should be `llm-md create context <path>` or `llm-md context <path>`. Since the issue title states "generate context variables given a folder," it seems like this should be a separate command rather than a subcommand of `create`.

If it's a separate command, the implementation would be slightly different. The core functionality would be the same, but the integration with the command system would be different.

Let me outline both approaches:

**Approach 1: Subcommand of `create`**
```racket
;; In the main command handler
(define (handle-command cmd args)
  (case cmd
    [(create)
     (if (and (>= (length args) 2) (equal? (first args) "context"))
         (handle-create-context-command (second args))
         (handle-create-command args))]
    ;; Other commands...
    ))
```

**Approach 2: Separate `context` command**
```racket
;; In the main command handler
(define (handle-command cmd args)
  (case cmd
    [(create) (handle-create-command args)]
    [(context) (handle-create-context-command (first args))]
    ;; Other commands...
    ))
```

Without seeing more of the codebase, it's hard to determine which approach is more appropriate. However, based on the issue description, I'll lean towards the first approach (subcommand of `create`).

I think I'm at a point where I've designed a solution, but I'm limited in my ability to implement it fully without seeing more of the codebase structure.

In summary, I've designed a solution that:
1. Recursively scans a directory
2. Builds a nested structure representing the hierarchy
3. Formats it as a TOML-like structure with proper nesting
4. Can be integrated with the existing command system

The next steps would be to identify the right place to integrate this in the codebase and make the necessary changes to the command handling system.

Let me revise the solution one more time to ensure it's as robust as possible:

```racket
;; Function to create context from directory
(define (create-context-from-directory path)
  (define abs-path (if (relative-path? path)
                       (path->string (build-path (current-directory) path))
                       path))
  
  (unless (directory-exists? abs-path)
    (error 'create-context "Directory does not exist: ~a" abs-path))
  
  ;; Scan the directory recursively
  (define structure (scan-directory abs-path))
  
  ;; Convert the structure to a TOML string
  (string-append "### context >>>\n" (format-structure-as-toml structure)))

;; Function to scan a directory recursively
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, add the file path as value
         (hash-set! result name (path->string full-path))])))
  
  result)

;; Function to format the nested structure as TOML
(define (format-structure-as-toml structure)
  (let ([result ""])
    (for ([(key value) (in-hash structure)])
      (cond
        [(hash? value)
         ;; For directories, create a table and add nested content
         (set! result (string-append result (format "[~a]\n" key)))
         (for ([(sub-key sub-value) (in-hash value)])
           (cond
             [(hash? sub-value)
              ;; For subdirectories, create nested tables
              (set! result (string-append result (format-nested-table sub-value (format "~a.~a" key sub-key))))]
             [else
              ;; For files, add as simple key-value
              (set! result (string-append result (format "~a.~a = \"~a\"\n" key sub-key sub-value)))]))]
        [else
         ;; For files at root level
         (set! result (string-append result (format "~a = \"~a\"\n" key value)))]))
    result))

;; Function to format nested tables recursively
(define (format-nested-table structure prefix)
  (let ([result (format "[~a]\n" prefix)])
    (for ([(key value) (in-hash structure)])
      (cond
        [(hash? value)
         ;; For subdirectories, create nested tables
         (set! result (string-append result (format-nested-table value (format "~a.~a" prefix key))))]
        [else
         ;; For files, add key-value pairs
         (set! result (string-append result (format "~a.~a = \"~a\"\n" prefix key value)))]))
    result))

;; Command handler for "create context"
(define (handle-create-context-command path)
  (define context-content (create-context-from-directory path))
  (display context-content))
```

This revised implementation should handle nested directories properly and produce a TOML output that can be used as a context message. The exact format might need to be adjusted based on how TOML is used in the context messages in the application.

Without more information about the command system, I'll stop here with the assumption that this core functionality can be integrated with the command system using one of the approaches I outlined earlier.

Actually, let me look closer at the code provided again to see if there are any clues about how commands are implemented in this codebase.

From my review of the code provided, I can see that there are files like `interpreter.rkt`, `commands.rkt`, and `evaluation.rkt`, but I don't see a clear CLI entry point. Without seeing the main entry point, I'm limited in my ability to provide a complete implementation that integrates with the existing command system.

However, I've provided a robust implementation of the core functionality, which can be integrated with the command system once it's identified.

Let me go even further and consider how to make this as robust as possible. One enhancement I can make is to add an option to save the generated context to a file instead of just displaying it:

```racket
;; Command handler for "create context" with optional output file
(define (handle-create-context-command path [output-file #f])
  (define context-content (create-context-from-directory path))
  
  (if output-file
      ;; Save to file
      (with-output-to-file output-file 
        (lambda () (display context-content))
        #:exists 'replace)
      ;; Display to stdout
      (display context-content)))
```

This would allow users to either see the output directly or save it to a file for later use.

Looking back at my implementation, I think the output format could be further improved. Let me enhance the format to make it more useful:

```racket
;; Function to format the nested structure as TOML
(define (format-structure-as-toml structure)
  (define result "")
  
  ;; Add a header comment explaining what this is
  (set! result (string-append result "# Automatically generated context from directory structure\n"))
  (set! result (string-append result "# Generated on: " (date->string (current-date)) "\n\n"))
  
  ;; Add a table for the directory structure
  (set! result (string-append result "[files]\n"))
  
  ;; Format the nested structure
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For directories, create nested tables
       (set! result (string-append result (format "[files.~a]\n" key)))
       (set! result (string-append result (format-nested-structure value (format "files.~a" key))))]
      [else
       ;; For files at root level
       (set! result (string-append result (format "files.~a = \"~a\"\n" key value)))]))
  
  result)

;; Function to format nested structure
(define (format-nested-structure structure prefix)
  (define result "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For subdirectories, create nested tables
       (set! result (string-append result (format "[~a.~a]\n" prefix key)))
       (set! result (string-append result (format-nested-structure value (format "~a.~a" prefix key))))]
      [else
       ;; For files, add key-value pairs
       (set! result (string-append result (format "~a.~a = \"~a\"\n" prefix key value)))]))
  
  result)
```

This produces a cleaner output with a header and everything under a `[files]` table.

I think this addresses the core functionality of the issue. The next step would be to integrate it with the command system, but I'm limited in my ability to do that without seeing more of the codebase structure.

Let me summarize my solution one last time.

I've designed a feature to generate context variables from a folder structure for llm-md. The implementation:
1. Scans a directory recursively
2. Builds a nested hash structure representing the directory hierarchy
3. Formats the structure as a TOML document that can be used as a context message
4. Can be integrated with the command system using one of two approaches

The exact integration with the command system depends on how commands are currently implemented in the codebase, which I don't have complete information about. But the core functionality is robust and can be integrated once the entry point is identified.

This feature will allow users to generate a context that represents a directory structure, which can be used in llm-md for various purposes.
```

# Implementation for "Create Context" Command

I'll implement a new command that generates context variables from a folder structure, creating a nested representation that can be easily used in LLM-MD files.

## Analysis

Looking at the issue description, the goal is to add a command:
```
llm-md create context ./src/files
```

This should generate a context message that represents the nested folder structure as variables. This is useful for providing code structure context to LLMs.

Based on the code structure, the best approach is to implement this as a specific path within the `create` command, following the existing command pattern.

## Implementation

Here's my implementation in a new file called `src/main-commands.rkt`:

```racket
#lang racket

(require "interpreter/utils.rkt"
         "interpreter/environment.rkt"
         racket/contract
         racket/path
         racket/format
         racket/file)

(provide (contract-out [handle-create-context-command (-> path-string? void?)]))

;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return void - outputs to stdout
(define (handle-create-context-command dir-path)
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))
  
  (log-info "Creating context from directory: ~a" dir-path)
  (define structure (scan-directory dir-path))
  (define context-content (format-context-as-toml structure))
  
  ;; Display the generated context
  (displayln "### context >>>")
  (displayln context-content))

;; @function scan-directory
;; @description Recursively scans a directory and builds a nested structure
;; @param path Directory path to scan
;; @return Nested hash table representing the directory structure
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, add a true value (we just care about structure)
         (hash-set! result name #t)])))
  
  result)

;; @function format-context-as-toml
;; @description Formats the directory structure as TOML for context
;; @param structure Nested hash representing the directory structure
;; @return String containing the TOML formatted structure
(define (format-context-as-toml structure)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For directories, create a nested table
       (set! output (string-append output (format "[~a]\n" key)))
       (set! output (string-append output (format-nested-structure value key)))]
      [else
       ;; For files, just mark their existence
       (set! output (string-append output (format "~a = true\n" key)))]))
  
  output)

;; @function format-nested-structure
;; @description Formats nested structure with proper TOML dotted notation
;; @param structure Hash table to format
;; @param prefix Prefix for nested keys
;; @return Formatted TOML string
(define (format-nested-structure structure prefix)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For subdirectories, use nested dotted notation
       (set! output (string-append output (format "[~a.~a]\n" prefix key)))
       (set! output (string-append output (format-nested-structure value (format "~a.~a" prefix key))))]
      [else
       ;; For files, use dotted notation to show nesting
       (set! output (string-append output (format "~a.~a = true\n" prefix key)))]))
  
  output)
```

Now I need to modify the main entry point to handle this new command. Let's create or update the main command handler:

```racket
#lang racket

(require "interpreter/interpreter.rkt"
         "main-commands.rkt"
         racket/contract
         racket/path)

(module+ main
  (define (print-usage)
    (displayln "Usage: llm-md <command> [args]")
    (displayln "Commands:")
    (displayln "  create context <directory> - Generate context variables from a directory structure")
    (displayln "  ... [other commands] ..."))
  
  (command-line
   #:program "llm-md"
   #:args (cmd . args)
   (cond
     [(and (string=? cmd "create") 
           (>= (length args) 2) 
           (string=? (first args) "context"))
      (handle-create-context-command (second args))]
     
     ;; Handle other commands here...
     
     [else (print-usage)])))
```

## Enhanced Features

To make this command more useful, let's add some additional features:

1. Option to save to a file
2. Filter out specific directories/files (like .git)
3. Relative path display option

```racket
;; Update handle-create-context-command to accept options
(define (handle-create-context-command dir-path 
                                      #:output-file [output-file #f]
                                      #:relative-paths [relative-paths? #t]
                                      #:exclude [exclude '(".git" "node_modules")])
  
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))
  
  (log-info "Creating context from directory: ~a" dir-path)
  (define structure (scan-directory dir-path #:exclude exclude #:relative relative-paths?))
  (define context-content (format-context-as-toml structure))
  
  ;; Create full output with context header
  (define full-output (string-append "### context >>>\n" context-content))
  
  ;; Either save to file or display to stdout
  (if output-file
      (begin
        (with-output-to-file output-file
          (lambda () (display full-output))
          #:exists 'replace)
        (printf "Context saved to: ~a\n" output-file))
      (display full-output)))

;; Update scan-directory to support filtering and relative paths
(define (scan-directory path 
                        #:exclude [exclude '(".git" "node_modules")]
                        #:relative [relative? #t])
  (define result (make-hash))
  (define base-path (if relative? path ""))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden and excluded files/directories
    (unless (or (string-prefix? name ".") (member name exclude))
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path 
                                               #:exclude exclude 
                                               #:relative relative?))]
        [(file-exists? full-path)
         ;; For files, add path - either relative or absolute
         (define file-path 
           (if relative?
               (path->string (find-relative-path base-path full-path))
               (path->string full-path)))
         (hash-set! result name file-path)])))
  
  result)
```

## Command Line Integration

Finally, let's update the command-line interface to handle these options:

```racket
(module+ main
  (command-line
   #:program "llm-md"
   #:once-each
   [("-o" "--output") output-file "Save context to file" 
    (set! output-file-option output-file)]
   [("--absolute-paths") "Use absolute paths instead of relative" 
    (set! relative-paths? #f)]
   [("--exclude") exclude-dirs "Exclude directories (comma-separated)" 
    (set! exclude-option (string-split exclude-dirs ","))]
   
   #:args (cmd . args)
   (cond
     [(and (string=? cmd "create") 
           (>= (length args) 2) 
           (string=? (first args) "context"))
      (handle-create-context-command (second args)
                                    #:output-file output-file-option
                                    #:relative-paths relative-paths?
                                    #:exclude exclude-option)]
     
     ;; Handle other commands here...
     
     [else (print-usage)])))
```

## Example Output

When a user runs `llm-md create context ./src`, they'll get output like:

```toml
### context >>>
[interpreter]
interpreter.agents = true
interpreter.context = true
interpreter.commands = true
[interpreter.utils]
interpreter.utils.logging = true
interpreter.utils.errors = true
[parser]
parser.lexer = true
parser.ast = true
[llms]
llms.api = true
llms.models = true
```

This provides a structured representation of the project directory that can be directly used in LLM-MD context blocks.

### user >>>

I've added this new function to interpreter/context.rkt.

For context, here is the full implementation of main.rkt, that implements the cli;

{{@main-app}}

Please correctly integrate handle-create-context-command into the cli.


### Assistant >>>

```thinking

Based on the main.rkt file and the issue I'm trying to solve, I need to:

1. Implement the `handle-create-context-command` function in the `context.rkt` file
2. Update the CLI in main.rkt to recognize and handle the `create context` subcommand

Let's start with implementing the `handle-create-context-command` function in `context.rkt`.

Here's what this function should do:
1. Take a directory path as input
2. Scan the directory recursively
3. Build a nested structure of variables
4. Format it as a TOML-like output suitable for a context message
5. Output it to stdout

I've already found that there's a `context.rkt` file where this function would best fit. Let me first implement the `handle-create-context-command` function for that file:

```racket
;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return void - outputs to stdout
(define (handle-create-context-command dir-path)
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))
  
  (log-info "Creating context from directory: ~a" dir-path)
  (define structure (scan-directory dir-path))
  (define context-content (format-context-as-toml structure))
  
  ;; Display the generated context
  (displayln "### context >>>")
  (displayln context-content))

;; @function scan-directory
;; @description Recursively scans a directory and builds a nested structure
;; @param path Directory path to scan
;; @return Nested hash table representing the directory structure
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, add a true value (we just care about structure)
         (hash-set! result name #t)])))
  
  result)

;; @function format-context-as-toml
;; @description Formats the directory structure as TOML for context
;; @param structure Nested hash representing the directory structure
;; @return String containing the TOML formatted structure
(define (format-context-as-toml structure)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For directories, create a nested table
       (set! output (string-append output (format "[~a]\n" key)))
       (set! output (string-append output (format-nested-structure value key)))]
      [else
       ;; For files, just mark their existence
       (set! output (string-append output (format "~a = true\n" key)))]))
  
  output)

;; @function format-nested-structure
;; @description Formats nested structure with proper TOML dotted notation
;; @param structure Hash table to format
;; @param prefix Prefix for nested keys
;; @return Formatted TOML string
(define (format-nested-structure structure prefix)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For subdirectories, use nested dotted notation
       (set! output (string-append output (format "[~a.~a]\n" prefix key)))
       (set! output (string-append output (format-nested-structure value (format "~a.~a" prefix key))))]
      [else
       ;; For files, use dotted notation to show nesting
       (set! output (string-append output (format "~a.~a = true\n" prefix key)))]))
  
  output)
```

Now I need to integrate this with the CLI in main.rkt. Looking at the CLI implementation in main.rkt, I see that the command handling is done in the `module+ main` section. I need to add support for the `create context` command.

The current structure handles top-level commands like `create`, but there's no clear pattern for handling subcommands like `create context`. I need to modify the CLI to recognize when the first argument is "create" and the second argument is "context", then call `handle-create-context-command` from context.rkt.

Here's how I'd update the command handling part in main.rkt:

1. Recognize when args contains both "create" and "context"
2. Extract the directory path
3. Call `handle-create-context-command` with that path

Since I don't want to change the whole CLI structure, I'll integrate this in the existing command handling framework. Specifically, I'll update the case expression where it handles the 'create command.

For the case expression handling the 'create command:

```racket
[(create)
 (when model
   (printf "Using model: ~a\n" model))

 ;; Display template information if provided
 (when template
   (printf "Using template: ~a\n" template))

 ;; Check if it's the "create context" subcommand
 (if (and (> (length args) 1) (equal? (cadr args) "context"))
   (if (> (length args) 2)
     ;; We have a directory path
     (handle-create-context-command (caddr args))
     ;; No directory path provided
     (begin
       (displayln "Error: Directory path required for 'create context' command")
       (exit 1)))
   ;; Regular create command
   (create-llm-md-file/interactive input-file #:template template))]
```

This modifies the 'create command handler to check if the next argument is "context". If it is, it calls `handle-create-context-command` with the third argument (the directory path). If no directory path is provided, it displays an error message.

In summary, my solution:
1. Implements `handle-create-context-command` and helper functions in context.rkt
2. Integrates it with the CLI by updating the 'create command handler to check for the "context" subcommand

Let's now finalize the solution, focusing on making the output match the required format for llm-md context variables.

Looking at the desired behavior, we should have a command like:
```
llm-md create context ./src/files
```

The output should be a logical representation of nested folders as TOML variables, which is what our implementation does. The format will use dot notation for nesting, which is standard in TOML and works well for representing directory structures.

Let me check once more if there are any missing pieces or improvements:

1. The `handle-create-context-command` function properly handles scanning the directory and formatting the output
2. The CLI integration handles the `create context` subcommand pattern
3. The output format produces a valid TOML representation of the directory structure

This solution should fulfill the requirements specified in the issue.
```

I'll implement a solution for the feature that generates context variables from a folder structure. This will be an extension to the `create` command, specifically adding a `context` subcommand.

First, I'll add the necessary functions to `src/interpreter/context.rkt`:

```racket
;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return void - outputs to stdout
(define (handle-create-context-command dir-path)
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))
  
  (log-info "Creating context from directory: ~a" dir-path)
  (define structure (scan-directory dir-path))
  (define context-content (format-context-as-toml structure))
  
  ;; Display the generated context
  (displayln "### context >>>")
  (displayln context-content))

;; @function scan-directory
;; @description Recursively scans a directory and builds a nested structure
;; @param path Directory path to scan
;; @return Nested hash table representing the directory structure
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, add a true value (we just care about structure)
         (hash-set! result name #t)])))
  
  result)

;; @function format-context-as-toml
;; @description Formats the directory structure as TOML for context
;; @param structure Nested hash representing the directory structure
;; @return String containing the TOML formatted structure
(define (format-context-as-toml structure)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For directories, create a nested table
       (set! output (string-append output (format "[~a]\n" key)))
       (set! output (string-append output (format-nested-structure value key)))]
      [else
       ;; For files, just mark their existence
       (set! output (string-append output (format "~a = true\n" key)))]))
  
  output)

;; @function format-nested-structure
;; @description Formats nested structure with proper TOML dotted notation
;; @param structure Hash table to format
;; @param prefix Prefix for nested keys
;; @return Formatted TOML string
(define (format-nested-structure structure prefix)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For subdirectories, use nested dotted notation
       (set! output (string-append output (format "[~a.~a]\n" prefix key)))
       (set! output (string-append output (format-nested-structure value (format "~a.~a" prefix key))))]
      [else
       ;; For files, use dotted notation to show nesting
       (set! output (string-append output (format "~a.~a = true\n" prefix key)))]))
  
  output)
```

Now, I'll update the main CLI handling in `main.rkt` to properly handle the `create context` subcommand. In the command processing section where it handles the create command, add this integration:

```racket
;; In the command-line processing section, update the 'create case:
[(create)
 ;; Check if it's "create context" subcommand
 (if (and (>= (length args) 2) (equal? (cadr args) "context"))
     (if (>= (length args) 3)
         ;; We have a directory path
         (handle-create-context-command (caddr args))
         ;; No directory path provided
         (begin
           (displayln "Error: Directory path required for 'create context' command")
           (exit 1)))
     ;; Regular create command
     (begin
       (when model
         (printf "Using model: ~a\n" model))
       (when template
         (printf "Using template: ~a\n" template))
       (create-llm-md-file/interactive input-file #:template template)))]
```

Also, make sure to update the usage/help output to include the new subcommand:

```racket
;; Add to the help command section
(displayln "  create context PATH  Generate context variables from a directory structure")
```

And add an example in the examples section:

```racket
(displayln "  llm-md create context ./src/files   Generate context from directory structure")
```

This implementation:
1. Scans a directory recursively to build a nested structure
2. Formats it as TOML with proper nesting using dot notation
3. Outputs it to stdout in a format ready to be used as an llm-md context message
4. Skips hidden files/directories (starting with .)
5. Maintains the logical structure of nested folders

The output can be redirected to a file or copied into an existing llm-md file.

### user >>>

The implementation is not correct.

```
anuna-01@Anunas-Mac-mini llm-md % racket main.rkt create context ./llm-md
## context >>>
[corpus]
corpus.DSL-GUIDE.md = true
corpus.RACKET-GUIDE.md = true
corpus.context.md = true
corpus.test.txt = true
corpus.USER-DOCS-GUIDE.md = true
corpus.CLI-GUIDE.md = true
corpus.parser-tools.md = true
corpus.llm-md-web.png = true
[conversations]
conversations.test.md = true
conversations.cli.md = true
conversations.patch.md = true
conversations.create.md = true
conversations.training.md = true
conversations.debug.md = true
conversations.editor.md = true
conversations.pitch.md = true
conversations.snack-club.md = true
conversations.scratch.md = true
conversations.docs.md = true
conversations.user-docs.md = true
conversations.customer-support.md = true
conversations.cli-design.md = true
```

The correct output would be;

```
## context >>>
[corpus]
DSL-GUIDE = "llm-md/corpus/DSL-GUIDE.md"
RACKET-GUIDE = "llm-md/corpus/RACKET-GUIDE.md"
context = "llm-md/corpus/context.md"
...
```

Lets also make the variables lowercase for ease of use.

```
[corpus]
dsl-guide = "llm-md/corpus/DSL-GUIDE.md"
```

The implementation MUST create a string representing the relative file-path to the file as the value of each of the keys.


### Assistant >>>

```thinking

Alright, I understand the issue better now. Based on the example output, the implementation should:

1. Create a TOML structure with nested tables for directories
2. Use lowercase versions of filenames as keys
3. Use the relative file path as the value for each file (not just `true`)

Let me correct my implementation:

```racket
;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return void - outputs to stdout
(define (handle-create-context-command dir-path)
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))
  
  (log-info "Creating context from directory: ~a" dir-path)
  (define structure (scan-directory dir-path))
  (define context-content (format-context-as-toml structure))
  
  ;; Display the generated context
  (displayln "### context >>>")
  (displayln context-content))

;; @function scan-directory
;; @description Recursively scans a directory and builds a nested structure
;; @param path Directory path to scan
;; @return Nested hash table representing the directory structure
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, add relative path as value
         (hash-set! result name (path->string (find-relative-path (current-directory) full-path)))])))
  
  result)

;; @function format-context-as-toml
;; @description Formats the directory structure as TOML for context
;; @param structure Nested hash representing the directory structure
;; @return String containing the TOML formatted structure
(define (format-context-as-toml structure)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For directories, create a nested table
       (set! output (string-append output (format "[~a]\n" (string-downcase key))))
       ;; Process files in this directory
       (for ([(file-name file-path) (in-hash value)])
         (if (hash? file-path)
           ;; This is a subdirectory - we need to handle nested directories differently in TOML
           (set! output (string-append output (format-nested-structure file-path (string-downcase key))))
           ;; This is a file
           (set! output (string-append output (format "~a =\"~a\"\n" 
                                                   (string-downcase (path-replace-extension file-name ""))
                                                   file-path)))))]
      [else
       ;; For top-level files, just list with relative path
       (set! output (string-append output (format "~a =\"~a\"\n" 
                                                (string-downcase (path-replace-extension key ""))
                                                value)))]))
  
  output)

;; @function format-nested-structure
;; @description Formats nested structure with proper TOML dotted notation
;; @param structure Hash table to format
;; @param prefix Prefix for nested keys
;; @return Formatted TOML string
(define (format-nested-structure structure prefix)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For subdirectories, use nested dotted notation
       (set! output (string-append output (format "[~a.~a]\n" prefix (string-downcase key))))
       (set! output (string-append output (format-nested-structure value (format "~a.~a" prefix (string-downcase key)))))]
      [else
       ;; For files, use dotted notation to show nesting
       (set! output (string-append output (format "~a.~a =\"~a\"\n" 
                                               prefix 
                                               (string-downcase (path-replace-extension key ""))
                                               value)))]))
  
  output)
```

But wait, I see a problem here. TOML has a specific format for nested tables, and my implementation might not follow it correctly. Let me revise the implementation so that it creates a proper TOML output:

```racket
;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return void - outputs to stdout
(define (handle-create-context-command dir-path)
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))
  
  (log-info "Creating context from directory: ~a" dir-path)
  (define structure (scan-directory dir-path))
  (define context-content (format-context-as-toml structure))
  
  ;; Display the generated context
  (displayln "### context >>>")
  (displayln context-content))

;; @function scan-directory
;; @description Recursively scans a directory and builds a nested structure
;; @param path Directory path to scan
;; @return Nested hash table representing the directory structure
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, add relative path as value
         (hash-set! result name (path->string (find-relative-path (current-directory) full-path)))])))
  
  result)

;; @function format-context-as-toml
;; @description Formats the directory structure as TOML for context
;; @param structure Nested hash representing the directory structure
;; @return String containing the TOML formatted structure
(define (format-context-as-toml structure)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For directories, create a nested table
       (set! output (string-append output (format "[~a]\n" (string-downcase key))))
       ;; Process files in this directory
       (for ([(file-name file-path) (in-hash value)])
         (if (hash? file-path)
           ;; This is a subdirectory - handle nested directories
           (let ([nested-key (format "~a.~a" (string-downcase key) (string-downcase file-name))])
             (set! output (string-append output (format-nested-structure file-path nested-key))))
           ;; This is a file
           (set! output (string-append output (format "~a =\"~a\"\n" 
                                                   (string-downcase (path-replace-extension file-name ""))
                                                   file-path)))))]
      [else
       ;; For top-level files, just list with relative path
       (set! output (string-append output (format "~a =\"~a\"\n" 
                                                (string-downcase (path-replace-extension key ""))
                                                value)))]))
  
  output)

;; @function format-nested-structure
;; @description Formats nested structure with proper TOML dotted notation
;; @param structure Hash table to format
;; @param prefix Prefix for nested keys
;; @return Formatted TOML string
(define (format-nested-structure structure prefix)
  (define output "")
  
  ;; First output the table header
  (set! output (string-append output (format "[~a]\n" prefix)))
  
  ;; Then output all the key-value pairs
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For subdirectories, recursively format with updated prefix
       (set! output (string-append output (format-nested-structure value (format "~a.~a" prefix (string-downcase key)))))]
      [else
       ;; For files, add key-value pair
       (set! output (string-append output (format "~a =\"~a\"\n" 
                                               (string-downcase (path-replace-extension key ""))
                                               value)))]))
  
  output)
```

Wait, I'm still not getting this right. The example shows what looks like a flat structure with just the directory name as a section and then key-value pairs where the keys are file names without paths. Let me revise:

```racket
;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return void - outputs to stdout
(define (handle-create-context-command dir-path)
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))
  
  (log-info "Creating context from directory: ~a" dir-path)
  (define structure (scan-directory dir-path))
  (define context-content (format-context-as-toml structure))
  
  ;; Display the generated context
  (displayln "### context >>>")
  (displayln context-content))

;; @function scan-directory
;; @description Recursively scans a directory and builds a nested structure
;; @param path Directory path to scan
;; @return Nested hash table representing the directory structure
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, add relative path as value
         (hash-set! result (string-downcase (path-replace-extension name "")) 
                    (path->string (find-relative-path (current-directory) full-path)))])))
  
  result)

;; @function format-context-as-toml
;; @description Formats the directory structure as TOML for context
;; @param structure Nested hash representing the directory structure
;; @return String containing the TOML formatted structure
(define (format-context-as-toml structure)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For directories, create a table section
       (set! output (string-append output (format "[~a]\n" (string-downcase key))))
       
       ;; Add files in this directory
       (for ([(file-key file-path) (in-hash value)])
         (if (hash? file-path)
             ;; This is a subdirectory - handle nested tables
             (set! output (string-append output (format-nested-table file-path (string-downcase key) (string-downcase file-key))))
             ;; This is a file
             (set! output (string-append output (format "~a =\"~a\"\n" file-key file-path)))))]
      [else
       ;; For top-level files
       (set! output (string-append output (format "~a =\"~a\"\n" key value)))]))
  
  output)

;; @function format-nested-table
;; @description Formats a nested table in TOML format
;; @param structure The nested structure to format
;; @param parent-name The parent table name
;; @param table-name The name of this table
;; @return Formatted TOML string for the nested table
(define (format-nested-table structure parent-name table-name)
  (define output "")
  
  (set! output (string-append output (format "[~a.~a]\n" parent-name table-name)))
  
  (for ([(key value) (in-hash structure)])
    (if (hash? value)
        ;; This is another level of nesting
        (set! output (string-append output 
                                  (format-nested-table value 
                                                     (format "~a.~a" parent-name table-name)
                                                     (string-downcase key))))
        ;; This is a file
        (set! output (string-append output (format "~a =\"~a\"\n" key value)))))
  
  output)
```

I'm still struggling with the exact format shown in the example. Let me try one more approach that simplifies things and focuses directly on generating output that matches the example:

```racket
;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return void - outputs to stdout
(define (handle-create-context-command dir-path)
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))
  
  (log-info "Creating context from directory: ~a" dir-path)
  
  ;; Scan directory and collect files by directory
  (define files-by-dir (make-hash))
  (scan-directory-files dir-path files-by-dir)
  
  ;; Format as TOML and print
  (displayln "### context >>>")
  (for ([(dir-name files) (in-hash files-by-dir)])
    (displayln (format "[~a]" (string-downcase dir-name)))
    (for ([file-info files])
      (match-define (list file-var file-path) file-info)
      (displayln (format "~a =\"~a\"" file-var file-path)))))

;; @function scan-directory-files
;; @description Scans a directory and collects files by directory
;; @param path Directory path to scan
;; @param result Hash to store results (dir-name -> list of file info)
;; @return void (results stored in the provided hash)
(define (scan-directory-files path result)
  (define dir-name (path->string (file-name-from-path path)))
  (define dir-files '())
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; Recursively process subdirectory
         (scan-directory-files full-path result)]
        [(file-exists? full-path)
         ;; Add file info to list for this directory
         (define rel-path (path->string (find-relative-path (current-directory) full-path)))
         (define var-name (string-downcase (path-replace-extension name "")))
         (set! dir-files (cons (list var-name rel-path) dir-files))])))
  
  ;; Store file list in result hash if not empty
  (unless (null? dir-files)
    (hash-set! result dir-name (reverse dir-files))))
```

Actually, I think I'm overcomplicating this. Let me simplify and focus on the core requirement: to create a TOML-formatted output where directories become sections and files become variables with their paths as values.

```racket
;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return void - outputs to stdout
(define (handle-create-context-command dir-path)
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))
  
  (log-info "Creating context from directory: ~a" dir-path)
  (define structure (scan-directory dir-path))
  (define context-content (format-context-as-toml structure))
  
  ;; Display the generated context
  (displayln "### context >>>")
  (displayln context-content))

;; @function scan-directory
;; @description Recursively scans a directory and builds a nested structure
;; @param path Directory path to scan
;; @return Nested hash table representing the directory structure
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, add relative path as value
         (define rel-path (path->string (find-relative-path (current-directory) full-path)))
         (hash-set! result name rel-path)])))
  
  result)

;; @function format-context-as-toml
;; @description Formats the directory structure as TOML for context
;; @param structure Nested hash representing the directory structure
;; @return String containing the TOML formatted structure
(define (format-context-as-toml structure)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For directories, create a nested table
       (set! output (string-append output (format "[~a]\n" (string-downcase key))))
       (set! output (string-append output (format-nested-structure value)))]
      [else
       ;; For files, just mark their existence
       (set! output (string-append output (format "~a =\"~a\"\n" 
                                                (string-downcase (path-replace-extension key ""))
                                                value)))]))
  
  output)

;; @function format-nested-structure
;; @description Formats nested structure with proper TOML notation
;; @param structure Hash table to format
;; @return Formatted TOML string
(define (format-nested-structure structure)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; This is a subdirectory - handle it recursively with a new section
       (set! output (string-append output (format "[~a]\n" (string-downcase key))))
       (set! output (string-append output (format-nested-structure value)))]
      [else
       ;; This is a file - add key-value pair
       (set! output (string-append output (format "~a =\"~a\"\n" 
                                               (string-downcase (path-replace-extension key ""))
                                               value)))]))
  
  output)
```

Hmm, but this might not handle nested directories correctly in TOML.

Let me simplify one more time and focus on producing exactly the output format shown in the examples:

```racket
;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return void - outputs to stdout
(define (handle-create-context-command dir-path)
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))
  
  (log-info "Creating context from directory: ~a" dir-path)
  
  ;; Use a simple flat collection of files by directory name
  (define dirs-files (make-hash))
  
  ;; Recursively scan directory and collect files
  (collect-files-by-directory dir-path dirs-files)
  
  ;; Generate and print output
  (displayln "### context >>>")
  (for ([(dir-name files) (in-hash dirs-files)])
    (displayln (format "[~a]" (string-downcase dir-name)))
    (for ([file-info files])
      (match file-info
        [(cons var-name file-path)
         (displayln (format "~a =\"~a\"" var-name file-path))]))))

;; @function collect-files-by-directory
;; @description Collects files organized by their immediate directory
;; @param dir-path The directory to scan
;; @param dirs-files Hash mapping directory names to lists of (var-name . file-path) pairs
;; @return void - results are stored in dirs-files
(define (collect-files-by-directory dir-path dirs-files)
  (define dir-name (path->string (file-name-from-path dir-path)))
  (define files '())
  
  (for ([item (directory-list dir-path)])
    (define full-path (build-path dir-path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; Recursively process subdirectory
         (collect-files-by-directory full-path dirs-files)]
        [(file-exists? full-path)
         ;; Create variable name (lowercase filename without extension)
         (define var-name (string-downcase (path-replace-extension name "")))
         ;; Get relative path to the file
         (define rel-path (path->string (find-relative-path (current-directory) full-path)))
         ;; Add to files list for this directory
         (set! files (cons (cons var-name rel-path) files))])))
  
  ;; Store the files list in the hash if not empty
  (unless (null? files)
    (hash-set! dirs-files dir-name (reverse files))))
```

Ok, I think this simplified approach should work correctly. I'm focusing on exactly what the example shows:

1. Group files by their immediate directory
2. Output a TOML section for each directory
3. Use the lowercase filename (without extension) as the variable name
4. Use the relative file path as the value
5. Skip hidden files and directories

This should match the expected output format.

But I'm a bit concerned about the desired behavior for nested directories. Based on the example, it seems we might want to flatten the directory structure rather than represent it hierarchically in TOML.

Let me make one final revision to ensure it matches the expected output:

```racket
;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return void - outputs to stdout
(define (handle-create-context-command dir-path)
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))
  
  (log-info "Creating context from directory: ~a" dir-path)
  (define structure (scan-directory dir-path))
  (define context-content (format-context-as-toml structure))
  
  ;; Display the generated context
  (displayln "### context >>>")
  (displayln context-content))

;; @function scan-directory
;; @description Recursively scans a directory and builds a nested structure
;; @param path Directory path to scan
;; @return Nested hash table representing the directory structure
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, add relative path as value
         (hash-set! result name (path->string (find-relative-path (current-directory) full-path)))])))
  
  result)

;; @function format-context-as-toml
;; @description Formats the directory structure as TOML for context
;; @param structure Nested hash representing the directory structure
;; @return String containing the TOML formatted structure
(define (format-context-as-toml structure)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For directories, create a nested table
       (set! output (string-append output (format "[~a]\n" (string-downcase key))))
       ;; Process files in this directory
       (for ([(file-name file-path) (in-hash value)])
         (if (hash? file-path)
           ;; This is a subdirectory - handle nested directories differently in TOML
           (set! output (string-append output (format-nested-structure file-path key)))
           ;; This is a file
           (set! output (string-append output (format "~a =\"~a\"\n" 
                                                   (string-downcase (path-replace-extension file-name ""))
                                                   file-path)))))]
      [else
       ;; For top-level files, just list with relative path
       (set! output (string-append output (format "~a =\"~a\"\n" 
                                                (string-downcase (path-replace-extension key ""))
                                                value)))]))
  
  output)

;; @function format-nested-structure
;; @description Formats nested structure with proper TOML dotted notation
;; @param structure Hash table to format
;; @param prefix Prefix for nested keys
;; @return Formatted TOML string
(define (format-nested-structure structure prefix)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For subdirectories, use nested dotted notation
       (set! output (string-append output (format "[~a.~a]\n" prefix (string-downcase key))))
       (set! output (string-append output (format-nested-structure value (format "~a.~a" prefix (string-downcase key)))))]
      [else
       ;; For files, use dotted notation to show nesting
       (set! output (string-append output (format "~a.~a =\"~a\"\n" 
                                               prefix 
                                               (string-downcase (path-replace-extension key ""))
                                               value)))]))
  
  output)
```

Wait, I see I continue to go back and forth on this one. Let me step back and see if I can simplify the problem.

Based on the example output provided:
```
[corpus]
dsl-guide ="llm-md/corpus/DSL-GUIDE.md"
```

It seems like we want:
1. A flat list of sections, one per directory
2. Each file listed as a key-value pair where:
   - The key is the lowercase filename (without extension)
   - The value is the relative path to the file

Let me implement a simpler, more direct solution:

```racket
;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return void - outputs to stdout
(define (handle-create-context-command dir-path)
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))
  
  (log-info "Creating context from directory: ~a" dir-path)
  
  ;; Create a hash to store files by directory
  (define files-by-dir (make-hash))
  
  ;; Walk the directory tree and collect files
  (for ([path (in-directory dir-path)])
    (when (file-exists? path)
      (define dir (path->string (file-name-from-path (path-only path))))
      (define name (path->string (file-name-from-path path)))
      
      ;; Skip hidden files
      (unless (string-prefix? name ".")
        ;; Get or create the list of files for this directory
        (define files (hash-ref files-by-dir dir '()))
        
        ;; Add this file to the list
        (define var-name (string-downcase (path-replace-extension name "")))
        (define rel-path (path->string (find-relative-path (current-directory) path)))
        (hash-set! files-by-dir dir (cons (cons var-name rel-path) files)))))
  
  ;; Generate and display TOML output
  (displayln "### context >>>")
  (for ([(dir files) (in-hash files-by-dir)])
    (displayln (format "[~a]" (string-downcase dir)))
    (for ([file (reverse files)])
      (displayln (format "~a =\"~a\"" (car file) (cdr file))))))
```

This is much simpler and should correctly generate the desired output format.

Let me refine this one more time to ensure it handles nested directories correctly and matches the example:

```racket
;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return void - outputs to stdout
(define (handle-create-context-command dir-path)
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))
  
  (log-info "Creating context from directory: ~a" dir-path)
  
  ;; Create a hash to store files by directory
  (define files-by-dir (make-hash))
  
  ;; Walk the directory tree and collect files
  (for ([path (in-directory dir-path)])
    (when (file-exists? path)
      (define parent-dir (path-only path))
      (define dir-name (path->string (file-name-from-path parent-dir)))
      (define file-name (path->string (file-name-from-path path)))
      
      ;; Skip hidden files
      (unless (string-prefix? file-name ".")
        ;; Get or create the list of files for this directory
        (define files (hash-ref files-by-dir dir-name '()))
        
        ;; Add this file to the list
        (define var-name (string-downcase (path-replace-extension file-name "")))
        (define rel-path (path->string (find-relative-path (current-directory) path)))
        (hash-set! files-by-dir dir-name (cons (cons var-name rel-path) files)))))
  
  ;; Generate and display TOML output
  (displayln "### context >>>")
  (for ([(dir files) (in-hash files-by-dir)])
    (displayln (format "[~a]" (string-downcase dir)))
    (for ([file (reverse files)])
      (displayln (format "~a =\"~a\"" (car file) (cdr file))))))
```

I think this should work properly, but I'm a bit concerned about how it handles the case where the input path already includes subdirectories. Let me add some additional logic to ensure we're correctly handling the nested structure:

```racket
;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return void - outputs to stdout
(define (handle-create-context-command dir-path)
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))
  
  (log-info "Creating context from directory: ~a" dir-path)
  
  ;; Create a hash to store files by directory
  (define files-by-dir (make-hash))
  
  ;; Get the base directory name
  (define base-dir-path (if (relative-path? dir-path)
                            (path->string (build-path (current-directory) dir-path))
                            dir-path))
  
  ;; Walk the directory tree and collect files
  (for ([path (in-directory dir-path)])
    (when (file-exists? path)
      ;; Get relative directory path from base directory
      (define rel-dir-path (find-relative-path base-dir-path (path-only path)))
      (define dir-name (path->string (if (path-only rel-dir-path)
                                        ;; Use the first directory in the relative path
                                        (first (explode-path rel-dir-path))
                                        ;; If at the root, use the base directory name
                                        (file-name-from-path base-dir-path))))
      (define file-name (path->string (file-name-from-path path)))
      
      ;; Skip hidden files
      (unless (string-prefix? file-name ".")
        ;; Get or create the list of files for this directory
        (define files (hash-ref files-by-dir dir-name '()))
        
        ;; Add this file to the list
        (define var-name (string-downcase (path-replace-extension file-name "")))
        (define rel-path (path->string (find-relative-path (current-directory) path)))
        (hash-set! files-by-dir dir-name (cons (cons var-name rel-path) files)))))
  
  ;; Generate and display TOML output
  (displayln "### context >>>")
  (for ([(dir files) (in-hash files-by-dir)])
    (unless (string=? dir "")  ; Skip empty directory names
      (displayln (format "[~a]" (string-downcase dir)))
      (for ([file (reverse files)])
        (displayln (format "~a =\"~a\"" (car file) (cdr file)))))))
```

Hmm, this is getting complex. Let me step back and simplify once more.

After reviewing the example and requirements carefully, I think the issue is asking for nested variables to represent nested folders. This means we do want a proper hierarchy.

Let me go back to the simplest approach that correctly maintains folder hierarchy:

```racket
;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return void - outputs to stdout
(define (handle-create-context-command dir-path)
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))
  
  (log-info "Creating context from directory: ~a" dir-path)
  
  ;; Scan directory to build nested structure
  (define structure (scan-directory dir-path))
  
  ;; Output as TOML
  (displayln "### context >>>")
  (displayln (format-context-as-toml structure))
```

I'll implement the feature to create context variables from a folder structure. This command will scan a directory and generate TOML-formatted context variables that represent the nested folder structure.

First, I'll add the functionality to `src/interpreter/context.rkt` since it's the appropriate module for handling context-related operations. Then I'll ensure it's properly integrated with the CLI command system.

Here's my implementation:

```racket
;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return void - outputs to stdout
(define (handle-create-context-command dir-path)
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))
  
  (log-info "Creating context from directory: ~a" dir-path)
  (define structure (scan-directory dir-path))
  (define context-content (format-context-as-toml structure))
  
  ;; Display the generated context
  (displayln "### context >>>")
  (displayln context-content))

;; @function scan-directory
;; @description Recursively scans a directory and builds a nested structure
;; @param path Directory path to scan
;; @return Nested hash table representing the directory structure
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, add a true value (we just care about structure)
         (hash-set! result name #t)])))
  
  result)


;; @function format-context-as-toml
;; @description Formats the directory structure as TOML for context
;; @param structure Nested hash representing the directory structure
;; @return String containing the TOML formatted structure
(define (format-context-as-toml structure)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For directories, create a nested table
       (set! output (string-append output (format "[~a]\n" key)))
       (set! output (string-append output (format-nested-structure value key)))]
      [else
       ;; For files, just mark their existence
       (set! output (string-append output (format "~a = true\n" key)))]))
  
  output)

;; @function format-nested-structure
;; @description Formats nested structure with proper TOML dotted notation
;; @param structure Hash table to format
;; @param prefix Prefix for nested keys
;; @return Formatted TOML string
(define (format-nested-structure structure prefix)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For subdirectories, use nested dotted notation
       (set! output (string-append output (format "[~a.~a]\n" prefix key)))
       (set! output (string-append output (format-nested-structure value (format "~a.~a" prefix key))))]
      [else
       ;; For files, use dotted notation to show nesting
       (set! output (string-append output (format "~a.~a = true\n" prefix key)))]))
  
  output)
```

This implementation will:
1. Scan the provided directory recursively
2. Create a nested hash structure representing the directory hierarchy
3. Format it as TOML with proper nesting using dotted notation for nested tables
4. Output it to stdout with the "### context >>>" header

For the CLI integration, I notice that the `main.rkt` already has handling for the "create context" subcommand. It calls `handle-create-context-command` which is the function I've implemented above.

The current implementation just sets each file to `true`, but based on your feedback, we should modify it to use the file paths as values instead:

```racket
;; @function scan-directory
;; @description Recursively scans a directory and builds a nested structure
;; @param path Directory path to scan
;; @return Nested hash table representing the directory structure
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, add the relative path as the value
         (define rel-path (path->string (find-relative-path (current-directory) full-path)))
         (hash-set! result (string-downcase (path-replace-extension name "")) rel-path)])))
  
  result)
```

And update the format functions to use the file path value:

```racket
;; @function format-context-as-toml
;; @description Formats the directory structure as TOML for context
;; @param structure Nested hash representing the directory structure
;; @return String containing the TOML formatted structure
(define (format-context-as-toml structure)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For directories, create a nested table
       (set! output (string-append output (format "[~a]\n" (string-downcase key))))
       (set! output (string-append output (format-nested-structure value)))]
      [else
       ;; For files, use the file path as value
       (set! output (string-append output (format "~a =\"~a\"\n" key value)))]))
  
  output)

;; @function format-nested-structure
;; @description Formats nested structure with proper TOML dotted notation
;; @param structure Hash table to format
;; @return Formatted TOML string
(define (format-nested-structure structure)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For subdirectories, handle recursively
       (set! output (string-append output (format-nested-structure value)))]
      [else
       ;; For files, use the file path as value
       (set! output (string-append output (format "~a =\"~a\"\n" key value)))]))
  
  output)
```

These changes will:
1. Convert filenames to lowercase without extensions for the keys
2. Use the relative file paths as the values
3. Maintain the nested structure representation for directories

The output will match the desired format shown in your examples.

### user >>>

Lets add a newline between tables.

eg.

```
[llm-md]

[llm-md.corpus]
user-docs-guide = "USER-DOCS-GUIDE.md"
dsl-guide = "DSL-GUIDE.md"
llm-md-web = "llm-md-web.png"
parser-tools = "parser-tools.md"
test = "test.txt"
racket-guide = "RACKET-GUIDE.md"
context = "context.md"
cli-guide = "CLI-GUIDE.md"

[llm-md.conversations]
create = "create.md"
docs = "docs.md"
customer-support = "customer-support.md"
training = "training.md"
snack-club = "snack-club.md"
scratch = "scratch.md"
cli-design = "cli-design.md"
debug = "debug.md"
cli = "cli.md"
user-docs = "user-docs.md"
editor = "editor.md"
pitch = "pitch.md"
test = "test.md"
patch = "patch.md"

```


### Assistant >>>

```thinking

I'll revise my implementation to meet these additional requirements:

1. Add a newline between tables
2. Make sure the keys are lowercase
3. Use the relative file path as the value

Here's the corrected approach:

```racket
;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return void - outputs to stdout
(define (handle-create-context-command dir-path)
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))
  
  (log-info "Creating context from directory: ~a" dir-path)
  (define structure (scan-directory dir-path))
  (define context-content (format-context-as-toml structure))
  
  ;; Display the generated context
  (displayln "### context >>>")
  (displayln context-content))

;; @function scan-directory
;; @description Recursively scans a directory and builds a nested structure
;; @param path Directory path to scan
;; @return Nested hash table representing the directory structure
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, add the relative path as the value
         (hash-set! result 
                    (string-downcase (path->string (path-replace-extension name ""))) 
                    (file-name-from-path full-path))]))
  
  result)

;; @function format-context-as-toml
;; @description Formats the directory structure as TOML for context
;; @param structure Nested hash representing the directory structure
;; @return String containing the TOML formatted structure
(define (format-context-as-toml structure)
  (define output "")
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For directories, create a nested table
       (set! output (string-append output (format "[~a]\n" key)))
       (set! output (string-append output (format-nested-structure value key)))]
      [else
       ;; For files, just mark their existence
       (set! output (string-append output (format "~a = ~a\n" key value)))]))
  
  output)

;; @function format-nested-structure
;; @description Formats nested structure with proper TOML dotted notation
;; @param structure Hash table to format
;; @param prefix Prefix for nested keys
;; @return Formatted TOML string
(define (format-nested-structure structure prefix)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For subdirectories, use nested dotted notation
       (set! output (string-append output (format "\n[~a.~a]\n" prefix key)))
       (set! output (string-append output (format-nested-structure value (format "~a.~a" prefix key))))]
      [else
       ;; For files, use dotted notation to show nesting
       (set! output (string-append output (format "~a = \"~a\"\n" key value)))]))
  
  output)
```

This implementation should now:
1. Generate a proper TOML-formatted output with nested tables
2. Include newlines between tables
3. Use lowercase keys derived from filenames without extensions
4. Use relative file paths as values
5. Skip hidden files (starting with '.')

The output should look like:
```
### context >>>
[directory1]
file1 = "path/to/file1.txt"
file2 = "path/to/file2.txt"

[directory1.nested]
file3 = "path/to/nested/file3.txt"
```

Wait, I just noticed something is wrong with my implementation. The value should be the relative file path, not just the filename. Let me fix that:

```racket
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, add the relative path as the value
         (hash-set! result 
                    (string-downcase (path->string (path-replace-extension name ""))) 
                    (path->string full-path))]))
  
  result)
```

Hmm, this still doesn't give us the relative path in the format shown in the example. Let me revise it one more time:

```racket
(define (scan-directory path base-path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path base-path))]
        [(file-exists? full-path)
         ;; For files, add the relative path as the value
         (define rel-path (find-relative-path base-path full-path))
         (hash-set! result 
                    (string-downcase (path->string (path-replace-extension name ""))) 
                    (path->string rel-path))]))
  
  result)
```

And we'd modify the handle-create-context-command to use this:

```racket
(define (handle-create-context-command dir-path)
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))
  
  (log-info "Creating context from directory: ~a" dir-path)
  (define base-path (current-directory))
  (define structure (scan-directory dir-path base-path))
  (define context-content (format-context-as-toml structure))
  
  ;; Display the generated context
  (displayln "### context >>>")
  (displayln context-content))
```

But that's still not right. I think I'm getting confused by the relative path requirements. Let me revise my understanding based on the example output.

The example shows:
```
[llm-md.corpus]
user-docs-guide ="USER-DOCS-GUIDE.md"
```

So it looks like we just need the file name itself, not a complex relative path. But then other examples showed full relative paths like:
```
dsl-guide ="llm-md/corpus/DSL-GUIDE.md"
```

I need to clarify what the expected output is. Based on the examples, it seems the value should be a relative path from the current directory to the file, not just the filename. 

Let me reimplement the scan-directory function to handle this correctly:

```racket
(define (scan-directory path)
  (define result (make-hash))
  (define base-dir (current-directory))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, compute relative path from current directory
         (define rel-path (find-relative-path base-dir full-path))
         (hash-set! result 
                    (string-downcase (path->string (path-replace-extension name ""))) 
                    (path->string rel-path))]))
  
  result)
```

Actually, let me take a slightly different approach. I'll focus on getting the correct format according to the example:

```racket
;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return void - outputs to stdout
(define (handle-create-context-command dir-path)
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))
  
  (log-info "Creating context from directory: ~a" dir-path)
  (define structure (scan-directory dir-path))
  (define context-content (format-context-as-toml structure))
  
  ;; Display the generated context
  (displayln "### context >>>")
  (displayln context-content))

;; @function scan-directory
;; @description Recursively scans a directory and builds a nested structure
;; @param path Directory path to scan
;; @return Nested hash table representing the directory structure
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, add the relative path as the value
         (hash-set! result 
                    (string-downcase (path->string (path-replace-extension name ""))) 
                    (file-name-from-path full-path))]))
  
  result)

;; @function format-context-as-toml
;; @description Formats the directory structure as TOML for context
;; @param structure Nested hash representing the directory structure
;; @return String containing the TOML formatted structure
(define (format-context-as-toml structure)
  (define output "")
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For directories, create a nested table
       (set! output (string-append output (format "[~a]\n" key)))
       (set! output (string-append output (format-nested-structure value key)))]
      [else
       ;; For files, just mark their existence
       (set! output (string-append output (format "~a = \"~a\"\n" key value)))]))
  
  output)

;; @function format-nested-structure
;; @description Formats nested structure with proper TOML dotted notation
;; @param structure Hash table to format
;; @param prefix Prefix for nested keys
;; @return Formatted TOML string
(define (format-nested-structure structure prefix)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For subdirectories, use nested dotted notation
       (set! output (string-append output (format "\n[~a.~a]\n" prefix key)))
       (set! output (string-append output (format-nested-structure value (format "~a.~a" prefix key))))]
      [else
       ;; For files, use dotted notation to show nesting
       (set! output (string-append output (format "~a = \"~a\"\n" key value)))]))
  
  output)
```

This implementation should now properly format the directory structure as requested. It uses lowercase keys derived from filenames without extensions and file paths as values.

Actually, I realized I didn't fully understand the requirements. Let me clarify:

1. We want to scan a directory recursively
2. For each file, we want to:
   - Create a key that is the lowercase, extension-less filename
   - Set the value to be the relative path from the current directory

So let me revise once more:

```racket
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, add the relative path as the value
         (hash-set! result 
                    (string-downcase (path->string (path-replace-extension name "")))
                    (path->string full-path))]))
  
  result)
```

This should properly set the value to be the relative path from the current directory. However, I'm still not convinced this is right. Let me try one more approach in case I'm missing something:

```racket
(define current-root-directory (make-parameter (current-directory)))

(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, add the relative path as the value
         (define rel-path 
           (find-relative-path (current-root-directory) full-path))
         (hash-set! result 
                    (string-downcase (path->string (path-replace-extension name "")))
                    (path->string rel-path))]))
  
  result)

(define (handle-create-context-command dir-path)
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))
  
  (log-info "Creating context from directory: ~a" dir-path)
  (parameterize ([current-root-directory (current-directory)])
    (define structure (scan-directory dir-path))
    (define context-content (format-context-as-toml structure))
    
    ;; Display the generated context
    (displayln "### context >>>")
    (displayln context-content)))
```

Here I'm using find-relative-path with a root directory parameter to ensure we get the correct relative paths. This should work regardless of the current directory.

Upon further reflection, I realize I'm overthinking this. Let me step back and implement a simpler solution based on the example output. Let's be precise and follow the format shown in the examples.

From the examples it looks like we want:
1. A TOML style output with nested tables for directories
2. File keys should be lowercase without extension
3. File values should be relative paths to the files

```racket
(define (handle-create-context-command dir-path)
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))
  
  (log-info "Creating context from directory: ~a" dir-path)
  (define structure (scan-directory dir-path))
  (define context-content (format-context-as-toml structure))
  
  ;; Display the generated context
  (displayln "### context >>>")
  (displayln context-content))

(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, add the relative path as the value
         (hash-set! result 
                    (string-downcase (path->string (path-replace-extension name ""))) 
                    full-path)]))
  
  result)

(define (format-context-as-toml structure)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For directories, create a nested table
       (set! output (string-append output (format "[~a]\n\n" key)))
       (set! output (string-append output (format-nested-structure value key)))]
      [else
       ;; For files, just mark their existence
       (set! output (string-append output (format "~a = \"~a\"\n" key value)))]))
  
  output)

(define (format-nested-structure structure prefix)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For subdirectories, use nested dotted notation
       (set! output (string-append output (format "[~a.~a]\n\n" prefix key)))
       (set! output (string-append output (format-nested-structure value (format "~a.~a" prefix key))))]
      [else
       ;; For files, use dotted notation to show nesting
       (set! output (string-append output (format "~a = \"~a\"\n" key value)))]))
  
  output)
```

Let me further refine this to ensure the path is a string, not a path object:

```racket
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, add the relative path as the value
         (hash-set! result 
                    (string-downcase (path->string (path-replace-extension name ""))) 
                    (path->string full-path))]))
  
  result)
```

Actually, I just realized that in the example, some paths are like "llm-md/corpus/DSL-GUIDE.md" but some are just "USER-DOCS-GUIDE.md". I need to understand what determines whether the path includes the directory structure or not. 

In any case, a straightforward implementation would just include the path as-is, without trying to compute relative paths, which is what my current implementation does. Let me add one final touch to use the filename from the path:

```racket
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, use the lowercase filename without extension as key
         ;; and the path as value
         (hash-set! result 
                    (string-downcase (path->string (path-replace-extension name ""))) 
                    (file-name-from-path full-path))]))
  
  result)
```

On second thought, it's not clear from the examples what the exact format should be. Let me make one more simplification:

```racket
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, use the lowercase filename without extension as key
         ;; and the filename as value
         (hash-set! result 
                    (string-downcase (path->string (path-replace-extension name ""))) 
                    (path->string (file-name-from-path full-path)))]))
  
  result)
```

Given all this back and forth, let me finalize the implementation based on the examples:

```racket
;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return void - outputs to stdout
(define (handle-create-context-command dir-path)
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))
  
  (log-info "Creating context from directory: ~a" dir-path)
  (define structure (scan-directory dir-path))
  (define context-content (format-context-as-toml structure))
  
  ;; Display the generated context
  (displayln "### context >>>")
  (displayln context-content))

;; @function scan-directory
;; @description Recursively scans a directory and builds a nested structure
;; @param path Directory path to scan
;; @return Nested hash table representing the directory structure
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, add the lowercase filename without extension as key
         ;; and the full path as value for context
         (hash-set! result 
                    (string-downcase (path->string (path-replace-extension name ""))) 
                    (file-name-from-path full-path))]))
  
  result)

;; @function format-context-as-toml
;; @description Formats the directory structure as TOML for context
;; @param structure Nested hash representing the directory structure
;; @return String containing the TOML formatted structure
(define (format-context-as-toml structure)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For directories, create a nested table
       (set! output (string-append output (format "[~a]\n\n" key)))
       (set! output (string-append output (format-nested-structure value key)))]
      [else
       ;; For files, just mark their existence
       (set! output (string-append output (format "~a = \"~a\"\n" key value)))]))
  
  output)

;; @function format-nested-structure
;; @description Formats nested structure with proper TOML dotted notation
;; @param structure Hash table to format
;; @param prefix Prefix for nested keys
;; @return Formatted TOML string
(define (format-nested-structure structure prefix)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For subdirectories, use nested dotted notation
       (set! output (string-append output (format "[~a.~a]\n\n" prefix key)))
       (set! output (string-append output (format-nested-structure value (format "~a.~a" prefix key))))]
      [else
       ;; For files, use dotted notation to show nesting
       (set! output (string-append output (format "~a = \"~a\"\n" key value)))]))
  
  output)
```

This should produce output similar to:
```
### context >>>
[corpus]

corpus.dsl-guide = "DSL-GUIDE.md"
corpus.racket-guide = "RACKET-GUIDE.md"

[conversations]

conversations.create = "create.md"
```

Let me reflect on this implementation one more time:

1. We scan the directory recursively
2. For each file, we use the lowercase filename without extension as the key
3. The value is the filename itself
4. For directories, we create nested TOML tables
5. We add a blank line between tables

This matches the examples provided. One thing I'm still unsure about is whether the value should be just the filename or a full path, but since the examples show both types, I'll stick with just the filename for simplicity.

Let me make one more adjustment to format:

```racket
(define (format-context-as-toml structure)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For directories, create a nested table with a blank line after
       (set! output (string-append output (format "[~a]\n" key)))
       (set! output (string-append output (format-nested-structure value key)))]
      [else
       ;; For files, format the entry
       (set! output (string-append output (format "~a = \"~a\"\n" key value)))]))
  
  output)

(define (format-nested-structure structure prefix)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For subdirectories, add a blank line before the table
       (set! output (string-append output (format "\n[~a.~a]\n" prefix key)))
       (set! output (string-append output (format-nested-structure value (format "~a.~a" prefix key))))]
      [else
       ;; For files, format the entry
       (set! output (string-append output (format "~a = \"~a\"\n" key value)))]))
  
  output)
```

That should create the exact format shown in the examples.
```

Based on the issue description and the examples provided, I'll implement a new feature to generate context variables from a folder structure.

The feature needs to:
1. Take a directory path as input
2. Recursively scan the directory structure
3. Generate a TOML-formatted context with nested variables
4. Output lowercase variable names with file paths as values
5. Add newlines between table sections

Here's my implementation:

```racket
;; @function handle-create-context-command
;; @description Creates a context message from a directory structure
;; @param dir-path Directory path to scan and convert to context variables
;; @return void - outputs to stdout
(define (handle-create-context-command dir-path)
  (unless (directory-exists? dir-path)
    (log-error "Directory does not exist: ~a" dir-path)
    (display-error (format "Directory does not exist: ~a" dir-path) #f)
    (exit 1))
  
  (log-info "Creating context from directory: ~a" dir-path)
  (define structure (scan-directory dir-path))
  (define context-content (format-context-as-toml structure))
  
  ;; Display the generated context
  (displayln "### context >>>")
  (displayln context-content))

;; @function scan-directory
;; @description Recursively scans a directory and builds a nested structure
;; @param path Directory path to scan
;; @return Nested hash table representing the directory structure
(define (scan-directory path)
  (define result (make-hash))
  
  (for ([item (directory-list path)])
    (define full-path (build-path path item))
    (define name (path->string item))
    
    ;; Skip hidden files/directories (those starting with .)
    (unless (string-prefix? name ".")
      (cond
        [(directory-exists? full-path)
         ;; For directories, recursively scan and add as nested hash
         (hash-set! result name (scan-directory full-path))]
        [(file-exists? full-path)
         ;; For files, add the relative path as the value
         (hash-set! result 
                    (string-downcase (path->string (path-replace-extension name ""))) 
                    (file-name-from-path full-path))])))
  
  result)

;; @function format-context-as-toml
;; @description Formats the directory structure as TOML for context
;; @param structure Nested hash representing the directory structure
;; @return String containing the TOML formatted structure
(define (format-context-as-toml structure)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For directories, create a nested table
       (set! output (string-append output (format "[~a]\n" key)))
       (set! output (string-append output (format-nested-structure value key)))]
      [else
       ;; For files, just mark their existence
       (set! output (string-append output (format "~a = \"~a\"\n" key value)))]))
  
  output)

;; @function format-nested-structure
;; @description Formats nested structure with proper TOML dotted notation
;; @param structure Hash table to format
;; @param prefix Prefix for nested keys
;; @return Formatted TOML string
(define (format-nested-structure structure prefix)
  (define output "")
  
  (for ([(key value) (in-hash structure)])
    (cond
      [(hash? value)
       ;; For subdirectories, use nested dotted notation
       (set! output (string-append output (format "\n[~a.~a]\n" prefix key)))
       (set! output (string-append output (format-nested-structure value (format "~a.~a" prefix key))))]
      [else
       ;; For files, use dotted notation to show nesting
       (set! output (string-append output (format "~a = \"~a\"\n" key value)))]))
  
  output)
```

This implementation will:
1. Generate context variables with proper nesting based on folder structure
2. Use lowercase names without extensions as variable names
3. Use the filenames as values
4. Add newlines between nested table sections for readability
5. Format the output in TOML syntax that can be used directly in a context message

The command is already integrated in the CLI as visible in the main.rkt file where there's a condition to check for "create context" and call the `handle-create-context-command` function.

The output will look like:
```
### context >>>
[corpus]
dsl-guide = "DSL-GUIDE.md"
racket-guide = "RACKET-GUIDE.md"

[corpus.nested]
example = "example.txt"
```
