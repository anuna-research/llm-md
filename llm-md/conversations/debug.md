### context >>>
lang = "llm-md"
system = "You are an expert racket lang developer."
model = "urn:llm:anthropic:claude-opus-4-20250514"
parameters = { temperature = 1, max_tokens = 32000, thinking = { type = "enabled", budget_tokens = 12000 } }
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

### user >>>

Refactor evaluate-llm-md

in 

{{@src.interpreter.evaluation}}

follow this code style;

{{@racket-guide}}

The current funciton is too long and confusing and also doesn't work.


### Assistant >>>

```thinking

Looking at the `evaluate-llm-md` function, I can see several issues:

1. It's extremely long (over 300 lines) and has too many responsibilities
2. It has complex nested error handling
3. It contains deep nesting and hard-to-follow control flow
4. It mixes concerns: context file processing, TOML parsing, variable definitions, parameter handling, provider extraction, agent registration, message processing, etc.

The user mentioned it doesn't work, which could be due to the complexity making it hard to debug.

I should refactor this into smaller, focused functions that each handle a specific responsibility. Here's my plan:

1. Extract system message extraction logic
2. Extract context file processing logic
3. Extract model parameter handling
4. Extract global config loading
5. Extract variable definition logic
6. Extract message processing logic
7. Simplify the main evaluate-llm-md function to orchestrate these pieces

Let me create a patch that refactors this function following the Racket style guide.
```

Looking at the `evaluate-llm-md` function, it's indeed too long and handles too many responsibilities. I'll refactor it into smaller, focused functions following the Racket style guide.

#### -- Begin Patch --
##### Update: ./src/interpreter/evaluation.rkt
```diff
 ;; Default system message when no TOML context message is defined.
 (define default-system-message "You are a helpful AI assistant.")
 
+;; Extract system message from TOML data
+(define (extract-system-message toml-data)
+  (let ([system-value (get-hash-value toml-data "system" "")]
+        [system-message-value (get-hash-value toml-data "system_message" "")])
+    (cond
+      [(and (string? system-value) (not (string=? system-value ""))) system-value]
+      [(and (string? system-message-value) (not (string=? system-message-value ""))) system-message-value]
+      [else default-system-message])))
+
+;; Apply patch mode directive if enabled
+(define (apply-patch-mode base-message toml-data)
+  (if (get-hash-value toml-data "patch" #f)
+      (string-append base-message "\n\n" patch-mode-directive)
+      base-message))
+
+;; Process model parameters from context
+(define (process-model-parameters model-urn parameters)
+  (when (and model-urn (string? model-urn)
+             (hash? parameters) (not (hash-empty? parameters))
+             (regexp-match? #rx"^urn:llm:" model-urn))
+    (define match (regexp-match #rx"^urn:llm:([^:]+):(.*)$" model-urn))
+    (when match
+      (define model-name (list-ref match 2))
+      (unless (string=? model-name "")
+        (log-info "Associating parameters with model ~s" model-name)
+        (set-model-parameters! model-name parameters)))))
+
+;; Process models array from context
+(define (process-models-array models-list env)
+  (when (and (list? models-list) (not (null? models-list)))
+    (log-debug "Processing 'models' array from context.")
+    (for ([model-def models-list]
+          #:when (hash? model-def))
+      (with-handlers ([exn:fail? 
+                       (lambda (e) 
+                         (log-error "Error processing model definition: ~a" 
+                                    (exn-message e)))])
+        (define alias-name (get-hash-value model-def "name" #f))
+        (define urn (get-hash-value model-def "urn" #f))
+        (define params (get-hash-value model-def "parameters" #f))
+        
+        (when (and alias-name urn)
+          (log-debug "Defining model alias: ~a = ~s" alias-name urn)
+          (define-variable! alias-name urn env)
+          (process-model-parameters urn params))))))
+
+;; Load variables from a hash into environment
+(define (load-hash-into-env hash-data env #:skip-keys [skip-keys '()])
+  (for ([(key value) (in-hash hash-data)])
+    (let ([var-name (cond
+                      [(symbol? key) (symbol->string key)]
+                      [(string? key) key]
+                      [else (format "~s" key)])])
+      (unless (member var-name skip-keys)
+        (log-debug "Defining variable: ~a = ~s" var-name value)
+        (define-variable! var-name value env)))))
+
+;; Process nested context files
+(define (process-nested-contexts context-file-spec env)
+  (when context-file-spec
+    (log-info "Processing nested contexts: ~a" context-file-spec)
+    (define context-configs (process-context-files context-file-spec))
+    (for ([config context-configs])
+      (load-hash-into-env config env #:skip-keys '("context")))))
+
+;; Setup root directory if specified
+(define (setup-root-directory env)
+  (define root-dir-val (lookup-variable/default "root-dir" env #f))
+  (when (and root-dir-val (string? root-dir-val))
+    (log-info "Setting root directory: ~a" root-dir-val)
+    (with-handlers ([exn? 
+                     (lambda (e)
+                       (log-error "Failed to set root directory: ~a" 
+                                  (exn-message e)))])
+      (define absolute-root-dir
+        (path->string 
+         (simplify-path 
+          (if (relative-path? root-dir-val)
+              (build-path (current-directory) root-dir-val)
+              (string->path root-dir-val))
+          #f)))
+      (current-root-directory absolute-root-dir)
+      (log-info "Root directory set to: ~s" absolute-root-dir))))
+
+;; Process messages to create conversation
+(define (process-messages ast env)
+  (for/list ([msg (llm-md-file-messages ast)]
+             #:when (not (context-message? msg)))
+    (let* ([result (interpret-message msg env)]
+           [agent-part (if (list? result) (first result) result)]
+           [content-part (if (and (list? result) (pair? (rest result))) 
+                            (second result) 
+                            "")])
+      (define role
+        (cond
+          [(list? agent-part) (string-downcase (car agent-part))]
+          [(symbol? agent-part) (string-downcase (symbol->string agent-part))]
+          [else (string-downcase (format "~a" agent-part))]))
+      
+      (define processed-content
+        (cond
+          [(and (list? content-part)
+                (ormap (λ (item)
+                         (or (and (list? item) (eq? (car item) 'image))
+                             (and (hash? item)
+                                  (member (hash-ref item 'type #f) 
+                                          '("image" "image_url")))))
+                       content-part))
+           content-part]
+          [(list? content-part)
+           (string-join (map (lambda (x) 
+                              (if (string? x) x (format "~a" x)))
+                            (flatten content-part)) " ")]
+          [(string? content-part) content-part]
+          [else (format "~a" content-part)]))
+      
+      (hash 'role role 'content processed-content))))
+
 ;; Function to parse a TOML file
 (define (parse-toml-file path)
   (if (file-exists? path)
       (with-handlers ([exn:fail? (lambda (e)
                                    (log-error "TOML parse error in context message: ~a"
                                               (exn-message e))
-                                   (context-message (hash)))])
+                                   (make-hash))])
         (define content (file->string path))
         (log-debug "Reading TOML content from ~a" path)
         (with-input-from-string content (λ () (parse-toml (current-input-port)))))
       (begin
         (log-debug "TOML file not found: ~a" path)
         (make-hash))))
 
 ;; Function to read global config from ~/.llmmdrc
 (define (read-global-config)
   (define config-path (build-path (find-system-path 'home-dir) ".llmmdrc"))
   (log-debug "Checking for global config at: ~a" config-path)
   (if (file-exists? config-path)
       (begin
         (log-info "Found global config at: ~a" config-path)
         (parse-toml-file config-path))
       (begin
         (log-debug "No global config found at: ~a" config-path)
         (make-hash))))
 
 ;; Function to parse a context file and return its TOML data
 (define (read-context-file path)
   (log-debug "read-context-file: Called for path: ~s" path)
   (define file-path (resolve-file-path path)) ; resolve-file-path is in src/interpreter/utils.rkt
   (log-debug "read-context-file: Resolved path for '~s' to '~s'" path file-path)
 
   (if file-path
       (with-handlers
           ([#t ; Catch any error, not just exn:fail?
             (lambda (e)
               (log-error
                "!!! CRITICAL ERROR during read-context-file for ~a (resolved: ~a): ~s. Stacktrace: ~a"
                path
                file-path
                (exn-message e)
                (exn->string e)) ; Log full stacktrace
               (make-hash))]) ; Return empty hash to allow continuation if possible
         (log-info "Parsing context file: ~a (exists: ~s)" file-path (file-exists? file-path))
 
         (log-debug "read-context-file: Attempting to read content of ~s into string..." file-path)
         (define content (file->string file-path))
         (log-debug "read-context-file: Successfully read ~a chars from ~s. Content (first 200): ~s"
                    (string-length content)
                    file-path
                    (substring content 0 (min 200 (string-length content))))
 
         (log-debug "read-context-file: About to call parse-llm-md for the content of ~s" file-path)
         (define-values (ast start end)
           (with-input-from-string content (lambda () (parse-llm-md (current-input-port)))))
         (log-debug "read-context-file: Successfully parsed AST from ~s" file-path)
 
         (define context-msg
           (let ([contexts (filter context-message? (llm-md-file-messages ast))])
             (and (pair? contexts) (first contexts))))
         (if context-msg
             (begin
               (log-debug "Found context message in file: ~a" file-path)
               (context-message-toml-data context-msg))
             (begin
               (log-debug "No context message found in file: ~a" file-path)
               (make-hash))))
       (begin
         (log-error "Context file not found (original path: ~a, resolved: ~s)" path file-path)
         (make-hash))))
 
 ;; Function to process context files
 (define (process-context-files context-value)
   (log-debug "Processing context value: ~a" context-value)
 
   ;; Use parameterize to temporarily set root directory to current directory
   ;; when resolving context file paths
   (parameterize ([current-root-directory (current-directory)])
     (cond
       [(string? context-value)
        (log-debug "Context is a single file path")
        (list (read-context-file context-value))]
       [(list? context-value)
        (log-debug "Context is a list of file paths")
        (map read-context-file context-value)]
       [else
        (log-debug "Context value is not a string or list, ignoring")
        '()])))
 
 ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
 ;; Function: evaluate-llm-md
 ;;
 ;; @description
 ;;   Evaluates a parsed LLM‑MD file (AST) in the provided interpreter environment.
 ;;   It populates an environment with context variables and interprets messages.
 ;;
 ;; @param ast A parsed LLM‑MD file (llm-md-file?)
 ;; @param initial-env The initial interpreter environment (environment?)
 ;; @return (values conversation? environment?)
 ;;          A conversation? struct and the populated environment?.
 (define (evaluate-llm-md ast
                          initial-env
                          #:input-content [input-content #f])
   (unless (llm-md-file? ast)
     (error 'evaluate-llm-md "Expected llm-md-file? instance, got: ~v" ast))
 
-  (with-handlers ([exn:fail? ; Catch general Racket errors during evaluation
-                   (lambda (e)
-                     (log-error "Error during LLM-MD evaluation: ~a\nStacktrace:\n~a"
-                                (exn-message e)
-                                (exn->string e))
-                     ;; Return default/empty values to allow graceful failure if possible
-                     (values (make-conversation '() "Error in evaluation")
-                             (or initial-env (make-environment))))] ; return initial or fresh env
-                  [exn? ; Catch any other Racket exception
-                   (lambda (e)
-                     (log-error "Unexpected Racket error during LLM-MD evaluation: ~a\nStacktrace:\n~a"
-                                (exn-message e)
-                                (exn->string e))
-                     (values (make-conversation '() "Unexpected error in evaluation")
-                             (or initial-env (make-environment))))])
-
-    (with-new-context
-        "global"
-      (lambda ()
-        (log-debug "evaluate-llm-md: THUNK_A entered")
-        (define current-ctx (current-execution-context))
-        (log-debug "evaluate-llm-md: current-ctx retrieved: ~s. Is execution-context? ~s" current-ctx
-                   (execution-context? current-ctx))
-
-        (define populated-env (execution-context-variables current-ctx))
-        (log-debug "evaluate-llm-md: populated-env defined: ~s. Is environment? ~s" populated-env (environment? populated-env))
-
-        ;; Merge CLI-set provider/model from initial-env into populated-env
-        (log-debug "Merge CLI provider/model into populated-env")
-        (define cli-provider (lookup-variable/default "llm-provider" initial-env #f))
-        (define cli-model (lookup-variable/default "llm-model" initial-env #f))
-
-        (when cli-provider
-          (log-debug "Defining llm-provider from CLI: ~s in populated-env" cli-provider)
-          (define-variable! "llm-provider" cli-provider populated-env))
-        (when cli-model
-          (log-debug "Defining llm-model from CLI: ~s in populated-env" cli-model)
-          (define-variable! "llm-model" cli-model populated-env))
-
-        ;; Extract context message from the AST
-        (log-debug "Extract context msg from AST")
-        (define context-msg
-          (let ([contexts (filter context-message? (llm-md-file-messages ast))])
-            (and (pair? contexts) (first contexts))))
-
-        (define main-toml-data (if context-msg (context-message-toml-data context-msg) (make-hash)))
-
-        ;; Check if patch mode is enabled in context variables
-        (log-debug "Check patch mode")
-        (define patch-mode-enabled? (get-hash-value main-toml-data "patch" #f))
-
-        ;; Get base system message
-        (log-debug "Get base system message")
-        (define base-system-msg
-          (if context-msg ; Check context-msg, not main-toml-data, as main-toml-data is never #f
-              (let ([system-value (get-hash-value main-toml-data "system" "")]
-                    [system-message-value (get-hash-value main-toml-data "system_message" "")])
-                (log-debug "TOML data from main context-msg: ~a" main-toml-data)
-                (cond
-                  [(and (string? system-value) (not (string=? system-value ""))) system-value]
-                  [(and (string? system-message-value) (not (string=? system-message-value ""))) system-message-value]
-                  [else default-system-message]))
-              default-system-message))
-
-        (define system-msg
-          (if patch-mode-enabled?
-              (string-append base-system-msg "\n\n" patch-mode-directive)
-              base-system-msg))
-
-        (log-debug "Register agents from context (if any from main TOML)")
-        (when context-msg ; (or use main-toml-data if it's guaranteed to be from context-msg)
-          (register-agent-from-context main-toml-data populated-env))
-
-        (log-debug "Set input content")
-        (when input-content
-          (log-info "Defining 'input' variable in populated-env with: ~s" input-content)
-          (define-variable! "input" input-content populated-env))
-
-        (log-debug "Loading global configuration into populated-env")
-        (define global-config (read-global-config))
-        (for ([(key value) (in-hash global-config)])
-          (let ([var-name (if (symbol? key) (symbol->string key) key)])
-            (log-debug "Defining global variable in populated-env: ~a = ~s" var-name value)
-            (define-variable! var-name value populated-env)))
-
-        (define main-context-file-spec (get-hash-value main-toml-data "context" #f))
-        (when main-context-file-spec
-          (log-info "Found 'context' key in main context message: ~a. Processing nested contexts." main-context-file-spec)
-          (define context-configs (process-context-files main-context-file-spec))
-          (for ([config context-configs])
-            (for ([(key value) (in-hash config)])
-              (define var-name-str (if (symbol? key) (symbol->string key) (if (string? key) key (format "~s" key))))
-              (if (string=? var-name-str "context")
-                  (log-warning "Skipping 'context' key from nested context file '~a' to prevent recursion. Value: ~s"
-                               (cond [(string? main-context-file-spec) main-context-file-spec]
-                                     [(and (list? main-context-file-spec) (pair? main-context-file-spec)) (car main-context-file-spec)]
-                                     [else "unknown"])
-                               value)
-                  (begin
-                    (log-debug "Defining variable from nested context in populated-env: ~a = ~s" var-name-str value)
-                    (define-variable! var-name-str value populated-env))))))
-
-        (log-debug "Defining local context variables from main file in populated-env")
-        (for ([(key value) (in-hash main-toml-data)])
-          (define var-name (if (symbol? key) (symbol->string key) key))
-          (unless (or (equal? var-name "context") (equal? var-name 'context))
-            (log-debug "Defining local variable in populated-env: ~a = ~s" var-name value)
-            (define-variable! var-name value populated-env)))
-
-        (define root-dir-val (lookup-variable/default "root-dir" populated-env #f))
-
-        (when (and root-dir-val (string? root-dir-val))
-          (log-info "evaluate-llm-md: Attempting to set current-root-directory parameter with value: ~a" root-dir-val)
-          (define absolute-root-dir #f) ; Initialize
-          (with-handlers ([exn? (lambda (e)
-                                  (log-error "evaluate-llm-md: ERROR calculating absolute-root-dir from '~s'. CWD: '~s'. Error: ~a"
-                                             root-dir-val (path->string (current-directory)) (exn-message e))
-                                  (set! absolute-root-dir #f))]) ; Ensure it's #f on error
-            (set! absolute-root-dir
-                  (if (relative-path? root-dir-val)
-                      (path->string (simplify-path (build-path (current-directory) root-dir-val) #f))
-                      (path->string (simplify-path (string->path root-dir-val) #f)))))
-
-          (if absolute-root-dir
-              (begin
-                (log-info "evaluate-llm-md: Absolute root directory calculated as: ~s" absolute-root-dir)
-                (current-root-directory absolute-root-dir) ; This is the parameter call
-                (log-info "evaluate-llm-md: current-root-directory parameter successfully set."))
-              (log-error "evaluate-llm-md: Failed to calculate absolute-root-dir. current-root-directory parameter not set.")))
-        (log-info "evaluate-llm-md: Finished processing root-dir.") ; Key checkpoint
-
-        (when context-msg
-          (log-info "evaluate-llm-md: Attempting to extract custom providers from main TOML.")
-          (with-handlers ([exn:fail? (lambda (e) (log-error "Error registering custom providers: ~a" (exn-message e)) #f)])
-            (extract-providers-from-context main-toml-data))
-          (log-info "evaluate-llm-md: Finished extracting custom providers.")) ; Key checkpoint
-
-        ;; Associate top-level "parameters" with the top-level "model" URN.
-        (define top-level-model-urn (lookup-variable/default "model" populated-env #f))
-        (define top-level-parameters (lookup-variable/default "parameters" populated-env #f))
-        (log-info "evaluate-llm-md: Top-level model URN: ~s, Top-level parameters: ~s" top-level-model-urn (if (hash? top-level-parameters) (hash-keys top-level-parameters) top-level-parameters))
-
-        (when (and top-level-model-urn (string? top-level-model-urn)
-                   (hash? top-level-parameters) (not (hash-empty? top-level-parameters))
-                   (regexp-match? #rx"^urn:llm:" top-level-model-urn))
-          (log-info "evaluate-llm-md: Conditions met to associate top-level parameters.")
-          (with-handlers ([exn:fail? (lambda (e) (log-error "Error associating top-level parameters with model ~s: ~a" top-level-model-urn (exn-message e)))])
-            (define match (regexp-match #rx"^urn:llm:([^:]+):(.*)$" top-level-model-urn))
-            (when match
-              (define model-name-from-urn (list-ref match 2))
-              (if (string=? model-name-from-urn "")
-                  (log-warning "Top-level model URN '~a' does not specify a model name; cannot associate parameters." top-level-model-urn)
-                  (begin
-                    (log-info "Associating top-level 'parameters' with model ~s (from URN ~s)" model-name-from-urn top-level-model-urn)
-                    (set-model-parameters! model-name-from-urn top-level-parameters)
-                    (log-info "evaluate-llm-md: Successfully called set-model-parameters! for top-level model.")))))) ; Key checkpoint
-        (log-info "evaluate-llm-md: Finished associating top-level parameters.")
-
-        ;; Process the 'models' array for aliases and their specific parameters
-        (define models-list-val (lookup-variable/default "models" populated-env '()))
-        (when (and (list? models-list-val) (not (null? models-list-val)))
-          (log-debug "Processing 'models' array from context.")
-          (for ([model-def models-list-val])
-            (when (hash? model-def)
-              (with-handlers ([exn:fail? (lambda (e) (log-error "Error processing model definition from 'models' array: ~a" (exn-message e)))])
-                (define model-alias-name (get-hash-value model-def "name" #f))
-                (define model-urn-val (get-hash-value model-def "urn" #f))
-                (define model-specific-params (get-hash-value model-def "parameters" #f))
-                (when (and model-alias-name model-urn-val)
-                  (log-debug "Defining model alias in populated-env: ~a = ~s" model-alias-name model-urn-val)
-                  (define-variable! model-alias-name model-urn-val populated-env)
-                  (when (and (hash? model-specific-params) (not (hash-empty? model-specific-params))
-                             (regexp-match? #rx"^urn:llm:" model-urn-val))
-                    (define match (regexp-match #rx"^urn:llm:([^:]+):(.*)$" model-urn-val))
-                    (when match
-                      (define model-id-for-params (list-ref match 2))
-                      (if (string=? model-id-for-params "")
-                          (log-warning "Model URN '~a' for alias '~a' does not specify a model name; cannot associate parameters." model-urn-val model-alias-name)
-                          (begin
-                            (log-info "Associating parameters for model alias ~a (for URN model ~s from URN ~s)" model-alias-name model-id-for-params model-urn-val)
-                            (set-model-parameters! model-id-for-params model-specific-params))))))))))
-
-        ;; Ensure "llm-model" in populated-env reflects the final default model URN
-        ;; This is important if the 'model' key was only in global/nested context and not local.
-        (log-debug "Set top-level-model ~a" top-level-model-urn)
-        (when top-level-model-urn
-          (define-variable! "llm-model" top-level-model-urn populated-env))
-
-        (log-debug "Processing non-context (agent) messages.")
-        (define message-hashes
-          (for/list ([msg (llm-md-file-messages ast)]
-                     #:when (not (context-message? msg)))
-            (let* ([result (interpret-message msg populated-env)]
-                   [agent-part (if (list? result) (first result) result)]
-                   [content-part (if (and (list? result) (pair? (rest result))) (second result) "")])
-              (define role
-                (cond
-                  [(list? agent-part) (string-downcase (car agent-part))]
-                  [(symbol? agent-part) (string-downcase (symbol->string agent-part))]
-                  [else (string-downcase (format "~a" agent-part))]))
-              (define processed-content
-                (cond
-                  [(and (list? content-part)
-                        (ormap (λ (item)
-                                 (or (and (list? item) (eq? (car item) 'image))
-                                     (and (hash? item)
-                                          (or (equal? (hash-ref item 'type #f) "image")
-                                              (equal? (hash-ref item 'type #f) "image_url")))))
-                               content-part))
-                   content-part]
-                  [(list? content-part)
-                   (string-join (map (lambda (x) (if (string? x) x (format "~a" x)))
-                                     (flatten content-part)) " ")]
-                  [(string? content-part) content-part]
-                  [else (format "~a" content-part)]))
-              (hash 'role role 'content processed-content))))
-
-        (log-info "Finished evaluating llm-md. Returning conversation and populated environment.")
-        (values (make-conversation message-hashes system-msg) populated-env)))))
+  (with-handlers 
+      ([exn:fail? 
+        (lambda (e)
+          (log-error "Error during LLM-MD evaluation: ~a\nStacktrace:\n~a"
+                     (exn-message e)
+                     (exn->string e))
+          (values (make-conversation '() "Error in evaluation")
+                  (or initial-env (make-environment))))]
+       [exn? 
+        (lambda (e)
+          (log-error "Unexpected error during LLM-MD evaluation: ~a\nStacktrace:\n~a"
+                     (exn-message e)
+                     (exn->string e))
+          (values (make-conversation '() "Unexpected error in evaluation")
+                  (or initial-env (make-environment))))])
+    
+    (with-new-context "global"
+      (lambda ()
+        (let* ([current-ctx (current-execution-context)]
+               [env (execution-context-variables current-ctx)]
+               [cli-provider (lookup-variable/default "llm-provider" initial-env #f)]
+               [cli-model (lookup-variable/default "llm-model" initial-env #f)])
+          
+          ;; Apply CLI overrides
+          (when cli-provider
+            (define-variable! "llm-provider" cli-provider env))
+          (when cli-model
+            (define-variable! "llm-model" cli-model env))
+          
+          ;; Extract context message
+          (let* ([contexts (filter context-message? (llm-md-file-messages ast))]
+                 [context-msg (and (pair? contexts) (first contexts))]
+                 [toml-data (if context-msg 
+                               (context-message-toml-data context-msg) 
+                               (make-hash))])
+            
+            ;; Setup system message
+            (let* ([base-msg (if context-msg
+                                (extract-system-message toml-data)
+                                default-system-message)]
+                   [system-msg (apply-patch-mode base-msg toml-data)])
+              
+              ;; Register agents if present
+              (when context-msg
+                (register-agent-from-context toml-data env))
+              
+              ;; Set input content if provided
+              (when input-content
+                (define-variable! "input" input-content env))
+              
+              ;; Load configurations in order
+              (load-hash-into-env (read-global-config) env)
+              (process-nested-contexts (get-hash-value toml-data "context" #f) env)
+              (load-hash-into-env toml-data env #:skip-keys '("context"))
+              
+              ;; Setup root directory
+              (setup-root-directory env)
+              
+              ;; Register custom providers
+              (when context-msg
+                (with-handlers ([exn:fail? 
+                                 (lambda (e) 
+                                   (log-error "Error registering custom providers: ~a" 
+                                             (exn-message e)))])
+                  (extract-providers-from-context toml-data)))
+              
+              ;; Process model parameters
+              (let ([model-urn (lookup-variable/default "model" env #f)]
+                    [parameters (lookup-variable/default "parameters" env #f)])
+                (process-model-parameters model-urn parameters))
+              
+              ;; Process models array
+              (process-models-array (lookup-variable/default "models" env '()) env)
+              
+              ;; Ensure llm-model is set
+              (let ([model-urn (lookup-variable/default "model" env #f)])
+                (when model-urn
+                  (define-variable! "llm-model" model-urn env)))
+              
+              ;; Process messages and create conversation
+              (let ([message-hashes (process-messages ast env)])
+                (values (make-conversation message-hashes system-msg) 
+                        env)))))))))
 
 
 
 ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
 ;; Function: conversation->json
 ;;
 ;; @description
 ;;   Converts a conversation struct into a JSON string with keys "messages" and
 ;;   "system_message". Ensures all image elements are properly serialized.
 ;;
 ;; @param conv A conversation struct (conversation?)
 ;; @return A string? containing the JSON representation of conv.
 ;;
```
#### -- End Patch --

The refactoring breaks down the `evaluate-llm-md` function into smaller, focused functions:

1. **`extract-system-message`** - Handles system message extraction from TOML data
2. **`apply-patch-mode`** - Applies patch mode directive if enabled
3. **`process-model-parameters`** - Associates parameters with model URNs
4. **`process-models-array`** - Processes the models array for aliases
5. **`load-hash-into-env`** - Generic function to load hash data into environment
6. **`process-nested-contexts`** - Handles nested context file processing
7. **`setup-root-directory`** - Sets up the root directory parameter
8. **`process-messages`** - Processes AST messages into conversation format

The main `evaluate-llm-md` function now uses `let*` bindings instead of `define` in expression contexts and has a clearer flow that's easier to follow and debug. Each helper function has a single responsibility, making the code more maintainable and testable.

### user >>>

