### context >>>
lang = "llm-md"
system = "You are an expert racket lang developer."
model = "urn:llm:anthropic:claude-sonnet-4-20250514"
parameters = { temperature = 1, max_tokens = 15000, thinking = { type = "enabled", budget_tokens = 9000 } }
context = "llm-md/corpus/context.md"
root-dir = "../"
patch = true

### user >>> 

Create a basic test for our prompt subcommand in

{{@src.cli}}

Here is our racket code guide;

{{@docs.racket-guide}}


### assistant >>>

```thinking

The user wants me to create a basic test for the "prompt" subcommand in the CLI. Looking at the code, I can see:

1. There's already a `module+ test` section at the end of the file (lines 828-1025)
2. The `prompt` subcommand is handled by the `extract-prompt-from-llm-md` function (lines 76-113)
3. The function is already exported in the contract (line 52)
4. There are already some basic tests but no specific tests for the `extract-prompt-from-llm-md` function

Looking at the `extract-prompt-from-llm-md` function, I can see it:
- Takes a file path as input
- Parses the LLM-MD file
- Creates a minimal environment 
- Evaluates the LLM-MD file to get the conversation
- Creates a JSON representation with messages and system_message
- Outputs the JSON to stdout

I need to create a test that:
1. Tests the basic functionality of `extract-prompt-from-llm-md`
2. Tests error handling for non-existent files
3. Maybe tests the JSON output format

Looking at the existing tests, I can see they're using:
- `test-case` for organizing tests
- `check-equal?` for value comparisons
- `check-exn` for exception testing
- Mock functions like `make-test-conversation`

For testing the `extract-prompt-from-llm-md` function, I'll need to:
1. Create a temporary test file with LLM-MD content
2. Test that it can extract the prompt correctly
3. Test error handling
4. Validate the JSON output structure

I need to be careful about:
- The function outputs to stdout via `displayln`, so I'll need to capture that output
- The function requires actual file I/O, so I'll need temporary files
- The function depends on the parser and evaluation modules


I'll start by designing test cases that cover different scenarios. I'll create a sample LLM-MD file with a clear conversation structure to validate the prompt extraction. The test will involve creating a temporary file, running the extraction function, and verifying the output matches expected JSON format. I'll include edge cases like empty files, files with minimal content, and files with complex conversation structures to ensure robust testing.
```

Looking at the CLI code, I can see that the `prompt` subcommand uses the `extract-prompt-from-llm-md` function, but there are no specific tests for it yet. Let me add comprehensive tests for this functionality.

#### -- Begin Patch --
##### Update: ./src/cli.rkt
```diff
   ;; Tests for process-llm-md
   (test-case "process-llm-md fails on non-existent file"
     (check-exn exn:fail? (λ () (process-llm-md "nonexistent-file.md")))))
+
+  ;; Tests for extract-prompt-from-llm-md
+  (test-case "extract-prompt-from-llm-md fails on non-existent file"
+    (check-exn exn:fail? (λ () (extract-prompt-from-llm-md "nonexistent-file.md"))))
+
+  (test-case "extract-prompt-from-llm-md processes valid file"
+    ;; Create a temporary test file
+    (define temp-file (make-temporary-file "test-llm-md-~a.md"))
+    (with-handlers ([exn:fail? (λ (e) 
+                                 (when (file-exists? temp-file)
+                                   (delete-file temp-file))
+                                 (raise e))])
+      ;; Write test content to the file
+      (with-output-to-file temp-file
+        #:exists 'replace
+        (λ ()
+          (displayln "## system >>>")
+          (displayln "")
+          (displayln "You are a helpful assistant.")
+          (displayln "")
+          (displayln "## user >>>")
+          (displayln "")
+          (displayln "Hello, how are you?")))
+      
+      ;; Capture output from extract-prompt-from-llm-md
+      (define output
+        (with-output-to-string
+          (λ ()
+            (extract-prompt-from-llm-md temp-file))))
+      
+      ;; Clean up
+      (delete-file temp-file)
+      
+      ;; Verify output is valid JSON
+      (check-true (string? output))
+      (check-true (> (string-length (string-trim output)) 0))
+      
+      ;; Parse the JSON to verify structure
+      (define parsed-json (string->jsexpr (string-trim output)))
+      (check-true (hash? parsed-json))
+      (check-true (hash-has-key? parsed-json 'messages))
+      (check-true (hash-has-key? parsed-json 'system_message))
+      
+      ;; Verify system message
+      (check-equal? (hash-ref parsed-json 'system_message) "You are a helpful assistant.")
+      
+      ;; Verify messages structure
+      (define messages (hash-ref parsed-json 'messages))
+      (check-true (list? messages))
+      (check-true (> (length messages) 0))
+      
+      ;; Verify first message is the user message
+      (define first-message (car messages))
+      (check-true (hash? first-message))
+      (check-true (hash-has-key? first-message 'role))
+      (check-true (hash-has-key? first-message 'content))
+      (check-equal? (hash-ref first-message 'role) "user")
+      (check-equal? (hash-ref first-message 'content) "Hello, how are you?")))
+
+  (test-case "extract-prompt-from-llm-md handles file with variables"
+    ;; Create a temporary test file with variables
+    (define temp-file (make-temporary-file "test-llm-md-vars-~a.md"))
+    (with-handlers ([exn:fail? (λ (e) 
+                                 (when (file-exists? temp-file)
+                                   (delete-file temp-file))
+                                 (raise e))])
+      ;; Write test content with variables
+      (with-output-to-file temp-file
+        #:exists 'replace
+        (λ ()
+          (displayln "## context >>>")
+          (displayln "")
+          (displayln "{{define: name \"Test User\"}}")
+          (displayln "")
+          (displayln "## system >>>")
+          (displayln "")
+          (displayln "You are a helpful assistant.")
+          (displayln "")
+          (displayln "## user >>>")
+          (displayln "")
+          (displayln "Hello, my name is {{name}}.")))
+      
+      ;; Capture output
+      (define output
+        (with-output-to-string
+          (λ ()
+            (extract-prompt-from-llm-md temp-file))))
+      
+      ;; Clean up
+      (delete-file temp-file)
+      
+      ;; Verify output and variable substitution
+      (check-true (string? output))
+      (define parsed-json (string->jsexpr (string-trim output)))
+      (check-true (hash? parsed-json))
+      
+      ;; Check that variable was substituted
+      (define messages (hash-ref parsed-json 'messages))
+      (define user-message (car messages))
+      (check-equal? (hash-ref user-message 'content) "Hello, my name is Test User.")))
+
+  ;; Test command-line argument parsing for prompt command
+  (test-case "process-args recognizes prompt command"
+    (define result (test-process-args '("prompt" "test.md")))
+    (check-equal? (hash-ref result 'command) 'prompt)
+    (check-equal? (hash-ref result 'input-file) "test.md")))
 
 ;; @section Examples of usage
 ;;
```
#### -- End Patch --

This patch adds comprehensive tests for the `prompt` subcommand functionality:

1. **Basic error handling test**: Verifies that `extract-prompt-from-llm-md` properly raises an exception for non-existent files.

2. **Valid file processing test**: Creates a temporary LLM-MD file with system and user messages, then:
   - Captures the JSON output from `extract-prompt-from-llm-md`
   - Verifies the output is valid JSON
   - Checks the JSON structure has required keys (`messages`, `system_message`)
   - Validates the system message content
   - Verifies the messages list structure and content

3. **Variable substitution test**: Tests that the prompt extraction correctly handles LLM-MD files with variables by:
   - Creating a file with a context section defining a variable
   - Using the variable in a user message
   - Verifying that the variable is properly substituted in the output

4. **Command parsing test**: Ensures the command-line argument parser correctly recognizes the `prompt` command.

The tests follow the established patterns in the codebase and use proper cleanup with `with-handlers` to ensure temporary files are deleted even if tests fail. They also use the existing test infrastructure and follow the Racket style guide for test organization.

### user >>>

