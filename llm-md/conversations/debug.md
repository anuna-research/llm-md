### context >>>
lang = "llm-md"
system = "You are an expert racket lang developer."
joker = "llm-md/conversations/test-agent.md"
sad-ai = "llm-md/conversations/sad-ai.md"
chain-convo = "llm-md/conversations/chain-convo.md"
model = "urn:llm:anthropic:claude-opus-4-20250514"
parameters = { temperature = 1, max_tokens = 12000, thinking = { type = "enabled", budget_tokens = 8000 } }
cli-guide = "llm-md/corpus/CLI-GUIDE.md"
dsl-guide = "llm-md/corpus/DSL-GUIDE.md"
llm-md-docs = "docs/llm-md.txt"
racket-guide = "llm-md/corpus/RACKET-GUIDE.md"
main-app = "./main.rkt"
cli = "./cli.rkt"
man-page = "man/llm-md.1.md"
readme = "README.md"
user-docs = "pollen/user-docs.html.pm"
tech-docs =  "scribblings/index.scrbl"
main-docs = "docs/llm-md.md"
parser = "src/parser/parser.rkt"
ast = "src/parser/ast.rkt"
parser-tools-docs = "llm-md/corpus/parser-tools.md"
lexer = "src/parser/lexer.rkt"
release-script = "src/scripts/release.sh"
wizard = "src/llms/wizard.rkt"
commands = "src/interpreter/commands.rkt"
example-py = "examples/example.py"
example-apply = "examples/patch-test.md"
root-dir = "../"
context = "llm-md/corpus/context.md"
patch = true

### user >>> 

Your task is to apply our patch system directive to any agent, if the patch mode is set in the agent-definition, OR if the patch mode is set at the top level file.

The system message is set in the context as the variable system.

The patch mode directive is here;

{{@src.interpreter.constants}}

The agent chain is here;

{{@src.interpreter.agent-chain}}

The patch mode is set incorrecty in the evaluation module;

{{@src.interpreter.evaluation}}

and this system message is consumed in send-prompt;

{{@src.llms.api}}

Create regression tests for agent-chain.

Ensure the patch directive is appropriately applied.

Follow our racket code style guide;

{{@racket-guide}}


### Assistant >>>

```thinking

Looking at the code, I need to:

1. Understand the issue: The patch mode directive needs to be appropriately applied to agents
2. The patch mode is set incorrectly in the evaluation module
3. I need to ensure that the patch directive is added to the system message when:
   - The patch mode is set in the agent definition
   - OR the patch mode is set at the top level file

Let me analyze the current flow:
1. In `evaluation.rkt`, the patch mode is checked from the main TOML data using `(get-hash-value main-toml-data "patch" #f)`
2. If patch mode is enabled, it appends the patch-mode-directive to the system message
3. However, this only handles the top-level file case, not the agent-specific case

Looking at `agent-chain.rkt`, when resolving agents:
- In `resolve-llm-md-source`, it reads an agent's LLM-MD file and extracts the system message
- It doesn't check for patch mode in the agent's context
- In `execute-agent-element`, it uses the agent's system message directly

The issue is that agent-specific patch mode settings are not being handled. I need to:
1. Update `resolve-llm-md-source` to check for patch mode in the agent's TOML data
2. Apply the patch directive to the agent's system message if patch mode is enabled
3. Also need to ensure that if patch mode is set at the top level, it cascades to agents that don't have their own system message

Let me also create regression tests to ensure this works correctly.
```

Looking at the code, I can see that the patch mode directive is only being applied in the main evaluation module but not when resolving individual agents. The issue is in `agent-chain.rkt` where agent-specific configurations are resolved but the patch mode isn't being checked or applied.

Here are the necessary changes:

#### -- Begin Patch --
##### Update: ./src/interpreter/agent-chain.rkt
```diff
          racket/exn ; For exn->string
          racket/hash) ; For hash-union
 
 (provide (contract-out
           [execute-agent-chain (-> agent-chain? any/c environment? any/c)]
           [resolve-agent-specification
            (->* (any/c environment?) (exact-nonnegative-integer? (or/c string? #f)) (or/c hash? #f))]
           [execute-agent-element (-> agent-element? any/c environment? any/c)]
           [current-get-agent-definition-proc
            (parameter/c (-> string? environment? (or/c hash? #f)))]))
 
 ;; ===== Parameters for Testing =====
 
 ;; These parameters allow tests to mock external dependencies
 (define current-send-prompt-proc (make-parameter send-prompt))
 (define current-get-agent-definition-proc (make-parameter get-agent-definition))
 
 ;; ===== Helpers   =====
 
 ;; content->string : any -> string
 (define (content->string x)
   (cond
     [(conversation? x) ; you might in the future feed a whole
      (string-join ; conversation down the chain – support it
       (for/list ([m (conversation-messages x)])
         (format "~a: ~a" (hash-ref m 'role) (hash-ref m 'content)))
       "\n")]
     [(list? x) (string-join (map content->string x) "\n")]
     [else (format "~a" x)]))
 
 ;; ===== Constants =====
 
 (define MAX-AGENT-RESOLUTION-DEPTH 5)
 
+;; Helper to check if patch mode is enabled and apply patch directive
+;; apply-patch-mode-if-enabled : string? hash? environment? -> string?
+(define (apply-patch-mode-if-enabled base-system-msg toml-data env)
+  (define patch-enabled-in-toml? 
+    (or (hash-ref toml-data 'patch #f)
+        (hash-ref toml-data "patch" #f)))
+  (define patch-enabled-in-env?
+    (lookup-variable/default "patch" env #f))
+  (if (or patch-enabled-in-toml? patch-enabled-in-env?)
+      (string-append base-system-msg "\n\n" patch-mode-directive)
+      base-system-msg))
+
 ;; ===== Default Model & System Message Functions =====
```
#### -- End Patch --

#### -- Begin Patch --
##### Update: ./src/interpreter/agent-chain.rkt
```diff
   ;; -- 4 --------------------------------------------------------------------
   ;; extract data we need ----------------------------------------------------
   (define provider-str
     (lookup-variable/default "llm-provider"
                              sub-env
                              (lookup-variable/default "llm-provider" parent-env "anthropic")))
   (define provider
     (if (symbol? provider-str)
         provider-str
         (string->symbol provider-str)))
 
   (define model-urn (lookup-variable "llm-model" sub-env))
   (define model-id
     (cond
       [(and model-urn (regexp-match #rx"^urn:llm:[^:]+:(.*)$" model-urn))
        =>
        (λ (m) (second m))]
       [else model-urn]))
 
-  (define system-msg
+  (define base-system-msg
     (lookup-variable/default
      "system_message"
      sub-env
      (lookup-variable/default "system" sub-env "You are a helpful assistant.")))
+
+  ;; Extract TOML data from the sub-environment's context
+  (define sub-toml-data
+    (let ([contexts (filter context-message? (llm-md-file-messages ast))])
+      (if (and contexts (pair? contexts))
+          (context-message-toml-data (first contexts))
+          (make-hash))))
+
+  ;; Apply patch mode if enabled in agent's context or parent environment
+  (define system-msg
+    (apply-patch-mode-if-enabled base-system-msg sub-toml-data parent-env))
 
   (define params (lookup-variable/default "parameters" sub-env (make-hash)))
```
#### -- End Patch --

#### -- Begin Patch --
##### Update: ./src/interpreter/agent-chain.rkt
```diff
              (begin
                (log-debug "Resolved agent '~a' from context definition (depth ~a)" name depth)
                (let ([provider-val (hash-ref agent-def 'provider)])
-                 (let ([final-hash (hash 'provider
+                 (let* ([base-system-msg (hash-ref agent-def 'system_message "Default system prompt.")]
+                        ;; Check if patch mode is enabled in the agent definition or environment
+                        [patch-enabled? (or (hash-ref agent-def 'patch #f)
+                                            (lookup-variable/default "patch" env #f))]
+                        [final-system-msg (if patch-enabled?
+                                              (string-append base-system-msg "\n\n" patch-mode-directive)
+                                              base-system-msg)]
+                        [final-hash (hash 'provider
                                      (if (string? provider-val)
                                          (string->symbol provider-val)
                                          provider-val)
                                      'model
                                      (hash-ref agent-def 'model)
                                      'system_message
-                                     (hash-ref agent-def 'system_message "Default system prompt.")
+                                     final-system-msg
                                      'parameters
                                      (hash-ref agent-def 'parameters (make-hash)))])
                   final-hash))]
```
#### -- End Patch --

#### -- Begin Patch --
##### Update: ./src/interpreter/agent-chain.rkt
```diff
          ;; Case 6: Fallback - treat 'name' as a model ID using default provider
          [else
            (log-warning
             "Agent specification '~s' (depth ~a) not found as defined agent, URN, file, or URL. Treating as model name."
             name
             depth)
            (let* ([default-provider-str (lookup-variable/default "llm-provider" env "anthropic")]
                   [default-provider (if (string? default-provider-str)
                                         (string->symbol default-provider-str)
-                                        default-provider-str)])
+                                        default-provider-str)]
+                  [base-system-msg (lookup-variable/default
+                                    "system_message"
+                                    env
+                                    (lookup-variable/default "system" env "You are a helpful assistant."))]
+                  ;; Check if patch mode is enabled in environment
+                  [patch-enabled? (lookup-variable/default "patch" env #f)]
+                  [final-system-msg (if patch-enabled?
+                                        (string-append base-system-msg "\n\n" patch-mode-directive)
+                                        base-system-msg)])
              (hash 'provider
                    default-provider
                    'model
                    name ; Treat the name as the model ID
                    'system_message
-                   (lookup-variable/default
-                    "system_message"
-                    env
-                    (lookup-variable/default "system" env "You are a helpful assistant."))
+                   final-system-msg
                    'parameters
                    (make-hash)))]))]))
```
#### -- End Patch --

#### -- Begin Patch --
##### Update: ./src/interpreter/agent-chain.rkt
```diff
     ;; Case 2: spec is "assistant" or empty string (default agent from main context)
     [(or (string=? name "") (string=? name "assistant"))
       (log-debug "Resolving to default 'assistant' agent (depth ~a)" depth)
       (let* ([main-provider-str (lookup-variable/default "llm-provider" env "anthropic")]
              [main-provider (if (string? main-provider-str)
                                 (string->symbol main-provider-str)
                                 main-provider-str)]
              [main-model (lookup-variable/default "llm-model" env #f)]
-             [main-system-message
+             [base-main-system-message
               (lookup-variable/default
                "system_message"
                env
                (lookup-variable/default "system" env "You are a helpful assistant."))]
+             ;; Check if patch mode is enabled in environment
+             [patch-enabled? (lookup-variable/default "patch" env #f)]
+             [main-system-message (if patch-enabled?
+                                      (string-append base-main-system-message "\n\n" patch-mode-directive)
+                                      base-main-system-message)]
              [main-parameters (lookup-variable/default "parameters" env (make-hash))])
```
#### -- End Patch --

#### -- Begin Patch --
##### Update: ./src/interpreter/agent-chain.rkt
```diff
     ;; Case 3: spec is an LLM-MD URN (string)
     [(string-prefix? name "urn:llm:")
       (log-debug "Attempting to resolve URN: ~a (depth ~a)" name depth)
       (with-handlers ([exn:fail? (lambda (e)
                                    (log-error "Failed to parse URN '~a': ~a" name (exn-message e))
                                    #f)])
         (let* ([parsed-urn (parse-llm-urn name)]
                [provider (llm-urn-provider parsed-urn)]
-               [model (llm-urn-model parsed-urn)])
+               [model (llm-urn-model parsed-urn)]
+               [base-system-msg (get-default-system-message-for-model provider model env)]
+               ;; Check if patch mode is enabled in environment
+               [patch-enabled? (lookup-variable/default "patch" env #f)]
+               [final-system-msg (if patch-enabled?
+                                     (string-append base-system-msg "\n\n" patch-mode-directive)
+                                     base-system-msg)])
           (if (and provider model (not (string=? model "")))
               (begin
                 (log-debug "Resolved agent from URN: ~a" name)
                 (hash 'provider
                       provider
                       'model
                       model
                       'system_message
-                      (get-default-system-message-for-model provider model env)
+                      final-system-msg
                       'parameters
                       (make-hash)))
```
#### -- End Patch --

Now let's add the tests:

#### -- Begin Patch --
##### Update: ./src/interpreter/agent-chain.rkt
```diff
   (test-case "get-default-system-message-for-model returns appropriate messages"
     (define env (make-environment #f))
     (check-equal? (get-default-system-message-for-model 'openai "gpt-4" env)
                   "You are a helpful assistant powered by OpenAI.")
     (check-equal? (get-default-system-message-for-model 'anthropic "claude-3" env)
                   "You are Claude, a helpful AI assistant created by Anthropic.")
     (check-equal? (get-default-system-message-for-model 'unknown "unknown-model" env)
-                  "You are a helpful assistant.")))
+                  "You are a helpful assistant."))
+
+  ;; Tests for patch mode functionality
+  (test-case "patch mode applied to assistant agent when enabled in environment"
+    (parameterize ([current-send-prompt-proc mock-send-prompt]
+                   [current-get-agent-definition-proc mock-get-agent-definition])
+      (define env (make-environment #f))
+      (define-variable! "patch" #t env)
+      (define agent-spec (agent (agent-id "assistant")))
+      (define result (resolve-agent-specification agent-spec env))
+      (check-true (hash? result))
+      (check-true (string-contains? (hash-ref result 'system_message) patch-mode-directive))))
+
+  (test-case "patch mode applied to defined agent when enabled in definition"
+    (define (mock-get-agent-with-patch name env)
+      (if (string=? name "patch-agent")
+          (hash 'provider 'openai
+                'model "gpt-4"
+                'system_message "Test system message"
+                'patch #t
+                'parameters (hash))
+          #f))
+    (parameterize ([current-send-prompt-proc mock-send-prompt]
+                   [current-get-agent-definition-proc mock-get-agent-with-patch])
+      (define env (make-environment #f))
+      (define agent-spec (agent (agent-id "patch-agent")))
+      (define result (resolve-agent-specification agent-spec env))
+      (check-true (hash? result))
+      (check-true (string-contains? (hash-ref result 'system_message) patch-mode-directive))))
+
+  (test-case "patch mode not applied when disabled"
+    (parameterize ([current-send-prompt-proc mock-send-prompt]
+                   [current-get-agent-definition-proc mock-get-agent-definition])
+      (define env (make-environment #f))
+      (define agent-spec (agent (agent-id "joker")))
+      (define result (resolve-agent-specification agent-spec env))
+      (check-true (hash? result))
+      (check-false (string-contains? (hash-ref result 'system_message) "When suggesting changes"))))
+
+  (test-case "patch mode cascades from environment to agent without own system message"
+    (parameterize ([current-send-prompt-proc mock-send-prompt]
+                   [current-get-agent-definition-proc mock-get-agent-definition])
+      (define env (make-environment #f))
+      (define-variable! "patch" #t env)
+      ;; Using a URN which creates a default system message
+      (define result (resolve-agent-specification "urn:llm:openai:gpt-4" env))
+      (check-true (hash? result))
+      (check-true (string-contains? (hash-ref result 'system_message) patch-mode-directive))))
+
+  (test-case "patch mode applied to fallback model specification"
+    (parameterize ([current-send-prompt-proc mock-send-prompt]
+                   [current-get-agent-definition-proc mock-get-agent-definition])
+      (define env (make-environment #f))
+      (define-variable! "patch" #t env)
+      ;; This will fall back to treating "unknown-model" as a model ID
+      (define agent-spec (agent (agent-id "unknown-model")))
+      (define result (resolve-agent-specification agent-spec env))
+      (check-true (hash? result))
+      (check-true (string-contains? (hash-ref result 'system_message) patch-mode-directive)))))
```
#### -- End Patch --

### user >>>

Patches 3-6 from the previous message did not apply correctly.

Please review

{{@src.interpreter.agent-chain}}

And provide the correct patches.


### Assistant >>>

```thinking

Looking at the current file, I see that the previous patches 1 and 2 were already applied successfully. The issue is that the remaining patches need to be updated to work with the current state of the file.

Let me identify what needs to be fixed:

1. The `apply-patch-mode-if-enabled` function has already been added (lines 60-70).
2. The `resolve-llm-md-source` function already has the patch mode logic applied (lines 220-229).
3. What's missing is applying patch mode to the other cases in `resolve-agent-name`:
   - Case 1: "assistant" or empty string (around line 265)
   - Case 2: URN case (around line 289)
   - Case 3: Defined agent case (around line 313)
   - Case 6: Fallback case (around line 356)

I need to update these cases to check for patch mode and apply the directive.
```

Looking at the current file, I can see that the first two patches were successfully applied. Now I need to update the remaining cases in `resolve-agent-name` to properly handle patch mode. Here are the corrected patches:

#### -- Begin Patch --
##### Update: ./src/interpreter/agent-chain.rkt
```diff
     ;; Case 1: spec is "assistant" or empty string (default agent from main context)
     [(or (string=? name "") (string=? name "assistant"))
      (log-debug "Resolving to default 'assistant' agent (depth ~a)" depth)
      (let* ([main-provider-str (lookup-variable/default "llm-provider" env "anthropic")]
             [main-provider (if (string? main-provider-str)
                                (string->symbol main-provider-str)
                                main-provider-str)]
             [main-model (lookup-variable/default "llm-model" env #f)]
-             [main-system-message
+             [base-main-system-message
               (lookup-variable/default
                "system_message"
                env
                (lookup-variable/default "system" env "You are a helpful assistant."))]
+             ;; Check if patch mode is enabled in environment
+             [patch-enabled? (lookup-variable/default "patch" env #f)]
+             [main-system-message (if patch-enabled?
+                                      (string-append base-main-system-message "\n\n" patch-mode-directive)
+                                      base-main-system-message)]
              [main-parameters (lookup-variable/default "parameters" env (make-hash))])
        (hash 'provider
              main-provider
              'model
              (or main-model (get-default-model-for-provider main-provider))
              'system_message
              main-system-message
              'parameters
              main-parameters))]
```
#### -- End Patch --

#### -- Begin Patch --
##### Update: ./src/interpreter/agent-chain.rkt
```diff
     ;; Case 2: spec is an LLM-MD URN (string)
     [(string-prefix? name "urn:llm:")
      (log-debug "Attempting to resolve URN: ~a (depth ~a)" name depth)
      (with-handlers ([exn:fail? (lambda (e)
                                   (log-error "Failed to parse URN '~a': ~a" name (exn-message e))
                                   #f)])
        (let* ([parsed-urn (parse-llm-urn name)]
               [provider (llm-urn-provider parsed-urn)]
-               [model (llm-urn-model parsed-urn)])
+               [model (llm-urn-model parsed-urn)]
+               [base-system-msg (get-default-system-message-for-model provider model env)]
+               ;; Check if patch mode is enabled in environment
+               [patch-enabled? (lookup-variable/default "patch" env #f)]
+               [final-system-msg (if patch-enabled?
+                                     (string-append base-system-msg "\n\n" patch-mode-directive)
+                                     base-system-msg)])
          (if (and provider model (not (string=? model "")))
              (begin
                (log-debug "Resolved agent from URN: ~a" name)
                (hash 'provider
                      provider
                      'model
                      model
                      'system_message
-                      (get-default-system-message-for-model provider model env)
+                      final-system-msg
                      'parameters
                      (make-hash)))
              (begin
                (log-error "Invalid URN for agent (missing model): ~a" name)
                #f))))]
```
#### -- End Patch --

#### -- Begin Patch --
##### Update: ./src/interpreter/agent-chain.rkt
```diff
          [agent-def
           (log-debug "Resolved agent '~a' from context definition (depth ~a)" name depth)
           (let ([provider-val (hash-ref agent-def 'provider)])
-             (let ([final-hash (hash 'provider
+             (let* ([base-system-msg (hash-ref agent-def 'system_message "Default system prompt.")]
+                    ;; Check if patch mode is enabled in the agent definition or environment
+                    [patch-enabled? (or (hash-ref agent-def 'patch #f)
+                                        (lookup-variable/default "patch" env #f))]
+                    [final-system-msg (if patch-enabled?
+                                          (string-append base-system-msg "\n\n" patch-mode-directive)
+                                          base-system-msg)]
+                    [final-hash (hash 'provider
                                      (if (string? provider-val)
                                          (string->symbol provider-val)
                                          provider-val)
                                      'model
                                      (hash-ref agent-def 'model)
                                      'system_message
-                                     (hash-ref agent-def 'system_message "Default system prompt.")
+                                     final-system-msg
                                      'parameters
                                      (hash-ref agent-def 'parameters (make-hash)))])
               final-hash))]
```
#### -- End Patch --

#### -- Begin Patch --
##### Update: ./src/interpreter/agent-chain.rkt
```diff
          ;; Case 6: Fallback - treat 'name' as a model ID using default provider
          [else
            (log-warning
             "Agent specification '~s' (depth ~a) not found as defined agent, URN, file, or URL. Treating as model name."
             name
             depth)
            (let* ([default-provider-str (lookup-variable/default "llm-provider" env "anthropic")]
                   [default-provider (if (string? default-provider-str)
                                         (string->symbol default-provider-str)
-                                        default-provider-str)])
+                                        default-provider-str)]
+                  [base-system-msg (lookup-variable/default
+                                    "system_message"
+                                    env
+                                    (lookup-variable/default "system" env "You are a helpful assistant."))]
+                  ;; Check if patch mode is enabled in environment
+                  [patch-enabled? (lookup-variable/default "patch" env #f)]
+                  [final-system-msg (if patch-enabled?
+                                        (string-append base-system-msg "\n\n" patch-mode-directive)
+                                        base-system-msg)])
              (hash 'provider
                    default-provider
                    'model
                    name ; Treat the name as the model ID
                    'system_message
-                   (lookup-variable/default
-                    "system_message"
-                    env
-                    (lookup-variable/default "system" env "You are a helpful assistant."))
+                   final-system-msg
                    'parameters
                    (make-hash)))]))]))
```
#### -- End Patch --

These patches ensure that:
1. The assistant/default agent checks for patch mode in the environment
2. URN-based agents check for patch mode in the environment
3. Defined agents check for patch mode in both their definition and the environment
4. Fallback model specifications check for patch mode in the environment

The tests at the end of the file remain unchanged as they were already correctly added.

### user >>>

These patches did not apply correctly.

Please review agent-chain and provide the correct patches.

{{@src.interpreter.agent-chain}}


### Assistant >>>

```thinking

Looking at the current file, I can see that:

1. The `apply-patch-mode-if-enabled` function has already been added (lines 60-70).
2. The `resolve-llm-md-source` function already has the patch mode logic applied (lines 220-229).
3. The tests for patch mode functionality have already been added (lines 931-987).

Now I need to check the `resolve-agent-name` function to see which cases still need the patch mode logic applied:

1. Case 1 (assistant/empty string) - Lines 265-286: Currently doesn't check for patch mode
2. Case 2 (URN) - Lines 288-310: Currently doesn't check for patch mode
3. Case 3 (defined agent) - Lines 312-329: Currently doesn't check for patch mode
4. Case 6 (fallback) - Lines 356-376: Currently doesn't check for patch mode

Let me create the correct patches for these cases.
```

Looking at the current file, I can see that the `apply-patch-mode-if-enabled` function and tests have been added, but the patch mode logic hasn't been applied to all cases in `resolve-agent-name`. Here are the correct patches:

#### -- Begin Patch --
##### Update: ./src/interpreter/agent-chain.rkt
```diff
     ;; Case 1: spec is "assistant" or empty string (default agent from main context)
     [(or (string=? name "") (string=? name "assistant"))
      (log-debug "Resolving to default 'assistant' agent (depth ~a)" depth)
      (let* ([main-provider-str (lookup-variable/default "llm-provider" env "anthropic")]
             [main-provider (if (string? main-provider-str)
                                (string->symbol main-provider-str)
                                main-provider-str)]
             [main-model (lookup-variable/default "llm-model" env #f)]
-             [main-system-message
+             [base-main-system-message
               (lookup-variable/default
                "system_message"
                env
                (lookup-variable/default "system" env "You are a helpful assistant."))]
+             ;; Check if patch mode is enabled in environment
+             [patch-enabled? (lookup-variable/default "patch" env #f)]
+             [main-system-message (if patch-enabled?
+                                      (string-append base-main-system-message "\n\n" patch-mode-directive)
+                                      base-main-system-message)]
              [main-parameters (lookup-variable/default "parameters" env (make-hash))])
        (hash 'provider
              main-provider
              'model
              (or main-model (get-default-model-for-provider main-provider))
              'system_message
              main-system-message
              'parameters
              main-parameters))]
```
#### -- End Patch --

#### -- Begin Patch --
##### Update: ./src/interpreter/agent-chain.rkt
```diff
     ;; Case 2: spec is an LLM-MD URN (string)
     [(string-prefix? name "urn:llm:")
      (log-debug "Attempting to resolve URN: ~a (depth ~a)" name depth)
      (with-handlers ([exn:fail? (lambda (e)
                                   (log-error "Failed to parse URN '~a': ~a" name (exn-message e))
                                   #f)])
        (let* ([parsed-urn (parse-llm-urn name)]
               [provider (llm-urn-provider parsed-urn)]
-               [model (llm-urn-model parsed-urn)])
+               [model (llm-urn-model parsed-urn)]
+               [base-system-msg (get-default-system-message-for-model provider model env)]
+               ;; Check if patch mode is enabled in environment
+               [patch-enabled? (lookup-variable/default "patch" env #f)]
+               [final-system-msg (if patch-enabled?
+                                     (string-append base-system-msg "\n\n" patch-mode-directive)
+                                     base-system-msg)])
          (if (and provider model (not (string=? model "")))
              (begin
                (log-debug "Resolved agent from URN: ~a" name)
                (hash 'provider
                      provider
                      'model
                      model
                      'system_message
-                      (get-default-system-message-for-model provider model env)
+                      final-system-msg
                      'parameters
                      (make-hash)))
              (begin
                (log-error "Invalid URN for agent (missing model): ~a" name)
                #f))))]
```
#### -- End Patch --

#### -- Begin Patch --
##### Update: ./src/interpreter/agent-chain.rkt
```diff
          [agent-def
           (log-debug "Resolved agent '~a' from context definition (depth ~a)" name depth)
-           (let ([provider-val (hash-ref agent-def 'provider)])
-             (let ([final-hash (hash 'provider
+           (let* ([provider-val (hash-ref agent-def 'provider)]
+                  [base-system-msg (hash-ref agent-def 'system_message "Default system prompt.")]
+                  ;; Check if patch mode is enabled in the agent definition or environment
+                  [patch-enabled? (or (hash-ref agent-def 'patch #f)
+                                      (lookup-variable/default "patch" env #f))]
+                  [final-system-msg (if patch-enabled?
+                                        (string-append base-system-msg "\n\n" patch-mode-directive)
+                                        base-system-msg)])
+             (let ([final-hash (hash 'provider
                                      (if (string? provider-val)
                                          (string->symbol provider-val)
                                          provider-val)
                                      'model
                                      (hash-ref agent-def 'model)
                                      'system_message
-                                     (hash-ref agent-def 'system_message "Default system prompt.")
+                                     final-system-msg
                                      'parameters
                                      (hash-ref agent-def 'parameters (make-hash)))])
               final-hash))]
```
#### -- End Patch --

#### -- Begin Patch --
##### Update: ./src/interpreter/agent-chain.rkt
```diff
          ;; Case 6: Fallback - treat 'name' as a model ID using default provider
          [else
            (log-warning
             "Agent specification '~s' (depth ~a) not found as defined agent, URN, file, or URL. Treating as model name."
             name
             depth)
            (let* ([default-provider-str (lookup-variable/default "llm-provider" env "anthropic")]
                   [default-provider (if (string? default-provider-str)
                                         (string->symbol default-provider-str)
-                                        default-provider-str)])
+                                        default-provider-str)]
+                  [base-system-msg (lookup-variable/default
+                                    "system_message"
+                                    env
+                                    (lookup-variable/default "system" env "You are a helpful assistant."))]
+                  ;; Check if patch mode is enabled in environment
+                  [patch-enabled? (lookup-variable/default "patch" env #f)]
+                  [final-system-msg (if patch-enabled?
+                                        (string-append base-system-msg "\n\n" patch-mode-directive)
+                                        base-system-msg)])
              (hash 'provider
                    default-provider
                    'model
                    name ; Treat the name as the model ID
                    'system_message
-                   (lookup-variable/default
-                    "system_message"
-                    env
-                    (lookup-variable/default "system" env "You are a helpful assistant."))
+                   final-system-msg
                    'parameters
                    (make-hash)))]))]))
```
#### -- End Patch --

#### -- Begin Patch --
##### Update: ./src/interpreter/agent-chain.rkt
```diff
 (require racket/contract
          "environment.rkt"
          "../llms/api.rkt"
          "../llms/utils.rkt" ; For parse-llm-urn
          "../llms/types.rkt"
          "../parser/ast.rkt"
          "../logging.rkt"
          "../interpreter/evaluation.rkt" ; For evaluate-llm-md
          "../interpreter/utils.rkt" ; For resolve-file-path
          "../interpreter/types.rkt"
          "../parser/parser.rkt" ; For parse-llm-md
          "agent-definitions.rkt" ; For get-agent-definition
+         "constants.rkt" ; For patch-mode-directive
          net/http-client ; For fetching URLs
          net/url ; For parsing URL strings
          racket/exn ; For exn->string
          racket/hash) ; For hash-union
```
#### -- End Patch --

These patches ensure that:
1. The assistant/default agent checks for patch mode in the environment
2. URN-based agents check for patch mode in the environment
3. Defined agents check for patch mode in both their definition and the environment
4. Fallback model specifications check for patch mode in the environment
5. The constants module is imported to access `patch-mode-directive`

### user >>>

