### context >>>
lang = "llm-md"
system = "You are an expert racket lang programmer"
model = "urn:llm:anthropic:claude-sonnet-4-20250514"
parameters = { temperature = 1, max_tokens = 64000, thinking = { type = "enabled", budget_tokens = 12000 } }
cli-guide = "llm-md/corpus/CLI-GUIDE.md"
dsl-guide = "llm-md/corpus/DSL-GUIDE.md"
llm-md-docs = "docs/llm-md.txt"
racket-guide = "llm-md/corpus/RACKET-GUIDE.md"
main-app = "./main.rkt"
man-page = "man/llm-md.1.md"
readme = "README.md"
user-docs = "pollen/user-docs.html.pm"
tech-docs =  "scribblings/index.scrbl"
main-docs = "docs/tech-docs.md"
make-docs = "scripts/make-docs.sh"
install-script = "scripts/install.sh"
root-dir = "../"
context = "llm-md/corpus/context.md"
patch = true

### user >>>

Your task is to create a new subcommand 'prompt'

[](https://codeberg.org/anuna/llm-md/issues/50)

'prompt' should evaluate the llm-md file and send the result to stdout.

here is our interpreter code;

{{@src.interpreter.evaluation}}

Here is our cli code;

{{@src.cli}}

Follow our racket code style guide;

{{@racket-guide}}


### assistant >>>

```thinking

Looking at the issue, they want to create a new subcommand 'prompt' that:

1. Evaluates the llm-md file 
2. Sends the result to stdout

From the issue description:
> option to provide raw prompt to stdout, without evaluating

Wait, this is a bit confusing. The issue says "without evaluating" but the task says "'prompt' should evaluate the llm-md file and send the result to stdout".

Looking more carefully at the GitHub issue, it says:
> option to provide raw prompt to stdout, without evaluating

So it seems like they want to output the raw prompt that would be sent to the LLM, but WITHOUT actually calling the LLM. This makes sense - you'd want to see what prompt would be generated from your llm-md file without actually making an API call.

Looking at the existing code:

1. In `evaluation.rkt`, there's the `evaluate-llm-md` function that takes an AST and environment and returns a `conversation?` struct
2. The `conversation?` struct contains messages and a system message
3. There's already a `conversation->json` function that serializes a conversation to JSON

So for the 'prompt' subcommand, I need to:

1. Parse the llm-md file 
2. Evaluate it to get the conversation (but don't make any LLM calls)
3. Output the conversation as JSON to stdout

Looking at the existing CLI code, I need to:

1. Add 'prompt' to the list of valid commands 
2. Add a case for the 'prompt' command in the main processing logic
3. Create a function that does the prompt extraction and outputs to stdout

Let me look at how other commands work:

- `parse` calls `parse-and-print-llm-md` 
- `evaluate`/`run` calls `process-llm-md`
- `validate` calls `validate-llm-md`

So I should create a new function like `extract-prompt-from-llm-md` that:


1. Parses the file
2. Evaluates it to get the conversation 
3. Outputs the conversation as JSON to stdout

I'll leverage the `evaluate-llm-md` function, which perfectly handles the evaluation without LLM calls. The function returns both the conversation and environment, so I can directly use the conversation. I'll use `conversation->json` to serialize it and then output to stdout, creating a straightforward way to preview the generated prompt structure.

The implementation requires careful attention to Racket's conventions. I'll design a function that follows existing patterns - taking a file path, processing it, and producing a predictable output. The contract will specify a path string input and void return, matching other CLI utility functions in the project.

My approach involves creating a modular function that integrates cleanly with the existing CLI infrastructure, adding the 'prompt' command to extract and display prompt JSON efficiently.

Key implementation steps include file validation, parsing the markdown, generating the initial conversation environment, and converting the result to a JSON representation for stdout output. I'll need to leverage existing parsing and evaluation utilities while creating a streamlined extraction mechanism.

The function design will prioritize simplicity and adherence to the project's established code style, ensuring it fits seamlessly into the current command processing workflow.
```

Looking at the issue description, you want to create a 'prompt' subcommand that evaluates the llm-md file and outputs the resulting conversation (the prompt that would be sent to the LLM) to stdout without actually making any LLM API calls.

Here are the patches to implement this:

#### -- Begin Patch --
##### Update: ./src/cli.rkt
```diff
 (provide (contract-out [parse-and-print-llm-md (-> path-string? void?)]
                        [process-llm-md
                         (->* (path-string?)
                              ((or/c #f path-string?) boolean?
                                                      symbol?
                                                      (or/c #f string?)
                                                      #:splice-content (or/c #f string?)
                                                      #:last-messages
                                                      (or/c #f exact-nonnegative-integer?))
                              void?)]
                        [process-llm-md-ast
                         (->* (llm-md-file?)
                              (symbol? (or/c #f string?)
                                       #:splice-content (or/c #f string?)
                                       #:last-messages (or/c #f exact-nonnegative-integer?))
                              conversation?)]
                        [format-assistant-response (-> conversation? string?)]
-                        [validate-llm-md (-> path-string? boolean?)]))
+                        [validate-llm-md (-> path-string? boolean?)]
+                        [extract-prompt-from-llm-md (-> path-string? void?)]))
```
#### -- End Patch --

#### -- Begin Patch --
##### Update: ./src/cli.rkt
```diff
   (unless (file-exists? file-path)
     (raise-user-error 'validate-llm-md "File does not exist: ~a" file-path))

   (log-info "Validating syntax of file: ~a" file-path)
   (with-handlers ([exn:fail:llm-md? (λ (e)
                                       (log-error "LLM-MD syntax error: ~a" (exn-message e))
                                       #f)]
                   [exn:fail? (λ (e)
                                (log-error "General syntax validation error: ~a" (exn-message e))
                                #f)])
     (with-input-from-file
      file-path
      (λ ()
        (let-values ([(ast start-pos end-pos) (parse-llm-md (current-input-port))])
          (log-info "Syntax is valid.")
          #t)))))

+;; @function extract-prompt-from-llm-md
+;; @description Extracts the raw prompt from an LLM-MD file and outputs it as JSON to stdout
+;; @param file-path [path-string?] Path to the LLM-MD file to process
+;; @return [void?] Outputs the conversation JSON to stdout
+(define/contract (extract-prompt-from-llm-md file-path)
+  (-> path-string? void?)
+  (unless (file-exists? file-path)
+    (raise-user-error 'extract-prompt-from-llm-md "File does not exist: ~a" file-path))
+
+  (log-info "Extracting prompt from file: ~a" file-path)
+  (with-handlers ([exn:fail:llm-md? (λ (e)
+                                      (log-error "LLM-MD parse error: ~a" (exn-message e))
+                                      (raise e))]
+                  [exn:fail? (λ (e)
+                               (log-error "Error extracting prompt: ~a" (exn-message e))
+                               (raise e))])
+    (with-input-from-file
+     file-path
+     (λ ()
+       (let-values ([(ast start-pos end-pos) (parse-llm-md (current-input-port))])
+         ;; Create a minimal environment for evaluation
+         (define initial-env (make-environment))
+         
+         ;; Evaluate the LLM-MD file to get the conversation
+         (define-values (conversation populated-env) 
+           (evaluate-llm-md ast initial-env))
+         
+         ;; Output the conversation as JSON to stdout
+         (displayln (conversation->json conversation)))))))
+
 ;; Function to check for updates
 (define (check-for-updates [silent? #f])
```
#### -- End Patch --

#### -- Begin Patch --
##### Update: ./src/cli.rkt
```diff
 ;; Display help message with command usage information
 (define (show-usage)
   (displayln "Usage: llm-md <command> [options] [file]")
   (displayln "")
   (displayln "Commands:")
   (displayln "  parse     Parse an LLM-MD file and print its AST")
   (displayln "  evaluate  Process an LLM-MD file (default if command omitted)")
   (displayln "  run       Alias for 'evaluate'")
+  (displayln "  prompt    Extract raw prompt from LLM-MD file as JSON to stdout")
   (displayln "  validate  Check syntax without executing the file")
   (displayln "  create    Wizard to generate a new llm-md file")
   (displayln "  create context   Generate context from directory structure")
   (displayln "  apply     Apply changes to a text file from an assistant's response")
   (displayln "  patch     Alias for 'apply'")
   (displayln "  revert    Revert code changes previously applied with 'apply'")
   (displayln "  update    Update to the latest version")
   (displayln "  version   Display the current version")
   (displayln "  help      Show this help message")
   (displayln "")
   (displayln "Options:")
   (displayln "  -i, --input FILE       Input LLM-MD file to process")
   (displayln "  -o, --output FILE      Save output to specified file or '-' to pipe to STDOUT")
   (displayln "  --no-append            Don't append response to input file")
   (displayln "  -d, --verbose            Show detailed error information")
   (displayln "  --provider PROVIDER    LLM provider to use (anthropic, openai)")
   (displayln "  --model MODEL          Model to use (defaults to provider's default)")
   (displayln "  -v, --version          Display the current version")
   (displayln "  --check-update         Check if a new version is available")
   (displayln "")
   (displayln "Examples:")
   (displayln "  llm-md parse file.md             Parse and print AST")
   (displayln "  llm-md evaluate file.md          Evaluate file (with default settings)")
   (displayln "  llm-md run file.md -o out.json   Evaluate and save to JSON")
+  (displayln "  llm-md prompt file.md            Extract prompt as JSON to stdout")
   (displayln "  llm-md validate file.md          Check syntax without executing")
   (displayln "  llm-md file.md                   Same as 'evaluate file.md' (for compatibility)")
   (displayln
    "  llm-md file.md -o -              Process file and output last assistant message to STDOUT")
   (displayln "  echo 'hello world' | llm-md input.md   Splice 'hello world' into {{@input}}")
   (displayln "  llm-md input.md --splice hello-world.txt   Splice 'hello world' into {{@input}}")
   (displayln "  llm-md apply file.md              Apply changes from the conversation")
   (displayln "  llm-md patch file.md              Apply changes from the conversation")
   (displayln "  llm-md revert file.md             Revert all changes from the conversation")
   (displayln "  llm-md revert file.md file.txt    Revert changes to a specific file")
   (displayln "  llm-md create context ./src/files   Generate context from directory structure")
   (displayln "  llm-md file.md --last-messages=4   Process only the last 4 messages")
   (displayln "  llm-md file.md --tail=10           Process only the last 10 messages")
   (displayln "")
   (displayln "For backward compatibility, flags like -p/--parse are still supported:")
   (displayln "  llm-md -p file.md                Same as 'parse file.md'")
   (displayln " Visit https://llm.md for further documentation"))
```
#### -- End Patch --

#### -- Begin Patch --
##### Update: ./src/cli.rkt
```diff
               ;; Handle command and input file after processing all options
               [(and (not (string-prefix? arg "-"))
                     (not command)
                     (member arg
                             '("parse" "evaluate"
                                       "run"
+                                      "prompt"
                                       "validate"
                                       "help"
                                       "apply"
                                       "patch"
                                       "revert"
                                       "version"
                                       "update")))
                (set! command (string->symbol arg))
                (loop rest)]
```
#### -- End Patch --

#### -- Begin Patch --
##### Update: ./src/cli.rkt
```diff
     ;; Ensure we have an input file for commands that need it
-     [(and (member command '(parse evaluate run validate)) (not input-file))
+     [(and (member command '(parse evaluate run prompt validate)) (not input-file))
      (log-error "Error: Input file is required for this command")
      (exit 1)])
```
#### -- End Patch --

#### -- Begin Patch --
##### Update: ./src/cli.rkt
```diff
   ;; Process the command
   (with-error-handling
    (λ ()
      (case command
        [(parse) (parse-and-print-llm-md input-file)]
+        [(prompt) (extract-prompt-from-llm-md input-file)]
        [(evaluate run)
         (process-llm-md input-file
                         output-file
                         (not no-append?)
                         provider
                         model
                         #:splice-content splice-content-value
                         #:last-messages last-messages)]
```
#### -- End Patch --

#### -- Begin Patch --
##### Update: ./src/cli.rkt
```diff
                 ;; Handle command and input file after processing all options
                 [(and (not (string-prefix? arg "-"))
                       (not command)
                       (member arg
                               '("parse" "evaluate"
                                         "run"
+                                        "prompt"
                                         "validate"
                                         "help"
                                         "create"
                                         "patch"
                                         "apply"
                                         "revert"
                                         "version"
                                         "update")))
                  (set! command (string->symbol arg))
                  (loop rest)]
```
#### -- End Patch --

This implementation:

1. **Adds the `extract-prompt-from-llm-md` function** that parses an LLM-MD file, evaluates it to get the conversation structure, and outputs it as JSON to stdout without making any LLM API calls.

2. **Updates the CLI argument processing** to recognize 'prompt' as a valid command in both the main processing logic and the test helper function.

3. **Updates the help text** to document the new 'prompt' command with description and usage example.

4. **Adds proper contracts and documentation** following the Racket style guide with @function, @description, @param, and @return annotations.

5. **Includes error handling** consistent with other CLI functions.

The 'prompt' command will now work like this:
```bash
llm-md prompt file.md
```

This will output the JSON representation of the conversation that would be sent to the LLM, including the system message and all user messages, but without actually making any API calls to the LLM provider.

### user >>>

