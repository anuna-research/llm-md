**I. Goal**

To establish a flexible system for defining agents within LLM-MD, allowing them to be specified in multiple ways (context, URN, file, URL, default, variable). This system must enable the interpreter to resolve any given agent specification into a concrete, callable configuration (provider, model, system prompt, and other parameters).

**II. Key Design Decisions**

1.  **Agent Configuration Storage:**
    *   **Context-Defined Agents:** Explicitly defined agents (provider, model, system prompt) will be stored in the `environment` after being parsed from the `### context >>>` TOML section.
    *   **Other Agent Types (URN, File, URL, Default):** These will be resolved dynamically at runtime when an agent is invoked in a chain. Their "definition" *is* their specification (e.g., the URN string itself).

2.  **Resolved Agent Configuration:**
    *   When an agent specification is resolved, it should result in a consistent internal representation. Let's define a `resolved-agent-config` structure (or hash) that will contain:
        *   `provider`: Symbol (e.g., `'openai`, `'anthropic`)
        *   `model`: String (e.g., `"gpt-4-turbo-preview"`)
        *   `system_message`: String
        *   `parameters`: Optional hash of additional LLM parameters (e.g., temperature, max_tokens). These can come from the agent's definition or be inherited.

3.  **Central Resolution Function:**
    *   A core function, say `resolve-agent-specification(spec, env) -> resolved-agent-config`, will be responsible for taking an agent specification (from the AST) and the current environment, and returning the `resolved-agent-config`.

**III. Data Structures**

1.  **In `src/interpreter/environment.rkt` (or `types.rkt` for struct def):**
    *   Modify the `environment` struct or the hash it contains (`bindings`) to accommodate a dedicated space for explicitly defined agents.
        ```racket
        (struct environment
          (bindings ; Hash table for general variables
           defined-agents ; NEW: Hash table for (agent-name -> agent-config-hash)
           parent)
          #:mutable
          #:transparent)

        ;; agent-config-hash would look like:
        ;; (hash 'provider 'openai
        ;;       'model "gpt-4"
        ;;       'system_message "You are an X agent."
        ;;       'parameters (hash 'temperature 0.7))
        ```
        Alternatively, just store agent configs directly in `bindings` prefixed like `agent:MyAgentName`. For clarity, a separate hash might be better. Let's go with `defined-agents` for now.

2.  **`resolved-agent-config` (Conceptual, likely a hash passed around):**
    *   Not necessarily a new struct, but the consistent output format of `resolve-agent-specification`.
        ```racket
        ;; Example:
        ;; (hash 'provider 'anthropic
        ;;       'model "claude-3-opus-20240229"
        ;;       'system_message "Default system prompt for URN agent."
        ;;       'parameters (make-hash)) ; or specific params if URN had them (future)
        ```

**IV. Implementation Plan by Agent Type**

**Phase 1: Context-Defined Agents & LLM-MD URNs**

1.  **Module: `src/interpreter/evaluation.rkt` (`evaluate-llm-md`)**
    *   **Task:** Parse and store context-defined agents.
    *   **Details:**
        *   Define a TOML structure for `[[agents]]` within `### context >>>`:
            ```toml
            # In ### context >>>
            [[agents]]
            name = "PlannerAgent"
            provider = "anthropic"       # or provider_urn = "urn:llm:anthropic"
            model = "claude-3-opus-20240229"
            system_message = "You are a planner."
            # Optional:
            parameters = { temperature = 0.5, max_tokens = 1000 }

            [[agents]]
            name = "CoderAgent"
            provider_urn = "urn:llm:openai:gpt-4-turbo-preview" # Overrides provider/model fields
            system_message = "You are a coder."
            ```
        *   When `evaluate-llm-md` processes the context message:
            *   Iterate through the `[[agents]]` array from the parsed TOML data.
            *   For each agent definition:
                *   Create an `agent-config-hash` (see above).
                *   If `provider_urn` is present, parse it to get provider and model, overriding individual `provider` and `model` fields.
                *   Store this `agent-config-hash` in `(environment-defined-agents env)` keyed by the agent's `name`.
                *   Log the registration of each defined agent.

2.  **Module: `src/interpreter/agents.rkt` (or new `agent-resolver.rkt`)**
    *   **Task:** Implement `resolve-agent-specification(spec, env)`.
    *   **Initial Implementation for Phase 1:**
        ```racket
        (define (resolve-agent-specification spec env)
          (log-debug "Resolving agent specification: ~s" spec)
          (cond
            ;; Case 1: spec is an agent name (string) defined in context
            [(string? spec)
             (let ((defined-agent-config (hash-ref (environment-defined-agents env) spec #f)))
               (cond
                 [defined-agent-config
                  (log-debug "Resolved agent '~a' from context definition." spec)
                  ;; Ensure provider and model are symbols/strings respectively
                  (hash 'provider (string->symbol (hash-ref defined-agent-config 'provider))
                        'model (hash-ref defined-agent-config 'model)
                        'system_message (hash-ref defined-agent-config 'system_message "Default system prompt.")
                        'parameters (hash-ref defined-agent-config 'parameters (make-hash)))]

                 ;; Case 2: spec is an LLM-MD URN (string)
                 [(and (string-prefix? spec "urn:llm:"))
                  (with-handlers ([exn:fail? (lambda (e)
                                               (log-error "Failed to parse URN '~a': ~a" spec (exn-message e))
                                               #f)])
                    (let* ((parsed-urn (parse-llm-urn spec)) ; from llms/utils.rkt
                           (provider (llm-urn-provider parsed-urn))
                           (model (llm-urn-model parsed-urn)))
                      (if (and provider model (not (string=? model "")))
                          (begin
                            (log-debug "Resolved agent from URN: ~a" spec)
                            (hash 'provider provider
                                  'model model
                                  'system_message (get-default-system-message-for-model provider model env)
                                  'parameters (make-hash))) ; Parameters from URNs: future
                          (begin
                            (log-error "Invalid URN for agent (missing model): ~a" spec)
                            #f))))]

                 [else
                  (log-warning "Agent specification '~a' not found as defined agent or URN." spec)
                  #f]))]
            [else
             (log-warning "Unsupported agent specification type: ~s" spec)
             #f]))

        (define (get-default-system-message-for-model provider model env)
          ;; Could lookup generic system messages based on provider/model
          ;; Or, inherit from the main context's system message if appropriate
          (conversation-system-message (evaluate-llm-md (llm-md-file '()) env)) ; hacky way to get default system message from env
          ;; For now, a simple default:
          "You are a helpful AI assistant specified by a URN.")
        ```
    *   The `(agent-element-agent element-ast)` from the AST will be the `spec`. If it's an `agent` struct, then `(agent-id-name (agent-identifier agent-ast))` is the string `spec`.

3.  **Module: `src/interpreter/interpreter.rkt` (or `agents.rkt` where LLM calls are made)**
    *   **Task:** Use the `resolved-agent-config`.
    *   **Details:**
        *   When `execute-agent-element` (or similar function) needs to call an agent:
            *   Get the `spec` from the AST (e.g., agent name string, URN string).
            *   `resolved-config = resolve-agent-specification(spec, env)`.
            *   If `resolved-config` is valid:
                *   Use `(hash-ref resolved-config 'provider)`, `(hash-ref resolved-config 'model)`, `(hash-ref resolved-config 'system_message)` to make the `send-prompt` call.
                *   Pass `(hash-ref resolved-config 'parameters)` to `send-prompt`.
            *   Else, handle error (e.g., agent not found).

**Phase 2: Variable References to Agents**

1.  **Module: `src/interpreter/agents.rkt` (`resolve-agent-specification`)**
    *   **Task:** Add support for `@variable` agent specifications.
    *   **Details:**
        *   Extend the `cond` in `resolve-agent-specification`:
            ```racket
            ;; ... previous cond clauses ...
            [(node-reference? spec) ; Assuming @variable is parsed into node-reference or similar AST
             (let* ((var-name (agent-id-name (node-reference-identifier spec))) ; or appropriate accessor
                    (var-value (lookup-variable var-name env)))
               (if var-value
                   (begin
                     (log-debug "Resolving agent from variable '@~a' which has value: ~s" var-name var-value)
                     (resolve-agent-specification var-value env)) ; Recursive call
                   (begin
                     (log-error "Variable '@~a' not found for agent specification." var-name)
                     #f)))]
            ;; ...
            ```
        *   The `spec` from the AST here would be the `node-reference` struct.
        *   The `lookup-variable` should return the *value* of the variable, which could be an agent name (string), a URN (string), a file path (string), etc.

**Phase 3: Default Model ("assistant" or blank)**

1.  **Module: `src/interpreter/agents.rkt` (`resolve-agent-specification`)**
    *   **Task:** Handle "assistant" or empty agent specification.
    *   **Details:**
        *   The parser needs to be able to produce a distinct representation for an empty agent or a specific keyword like "assistant". If it's parsed as an empty string `""` for `agent-id-name` or a specific AST node:
            ```racket
            ;; Inside resolve-agent-specification, before or after string checks:
            [(or (equal? spec "assistant")
                 (and (string? spec) (string=? spec ""))) ; If blank maps to empty string spec
             (log-debug "Resolving to default 'assistant' agent.")
             ;; Retrieve the main context's provider/model/system_message
             (let* ((main-provider (string->symbol (lookup-variable/default "llm-provider" env "anthropic")))
                    (main-model (lookup-variable/default "llm-model" env #f)) ; #f will use provider default
                    (main-system-message (lookup-variable/default "system_message" env (lookup-variable/default "system" env "You are a helpful assistant.")))
                    (main-parameters (lookup-variable/default "parameters" env (make-hash))))
                (hash 'provider main-provider
                      'model (or main-model (get-default-model-for-provider main-provider)) ; Ensure a model is selected
                      'system_message main-system-message
                      'parameters main-parameters))]
            ;; ...
            ```
        *   `get-default-model-for-provider` would be a helper to fetch the default model string (e.g., "claude-3-opus-20240229" for 'anthropic). This is similar to how `process-llm-md-ast` in `cli/llm-md.rkt` determines the `effective-model`.

**Phase 4: File-Based Agents (Local Path and URL)**

This is the most complex part for agent definition.

1.  **Module: `src/interpreter/agents.rkt` (`resolve-agent-specification`)**
    *   **Task:** Handle file paths and URLs.
    *   **Details:**
        *   Add clauses to `resolve-agent-specification` for strings that look like paths or URLs:
            ```racket
            ;; Inside the (string? spec) block, after checking for defined agents and URNs:
            [(is-url-string? spec)
             (log-debug "Attempting to resolve agent from URL: ~a" spec)
             (resolve-llm-md-source spec env #t)]
            [(is-file-path-string? spec) ; Check this after URNs and URLs
             (log-debug "Attempting to resolve agent from file path: ~a" spec)
             (resolve-llm-md-source spec env #f)]
            ;; ...
            ```
    *   Helper functions `is-url-string?` and `is-file-path-string?` would use regex or simple heuristics (e.g., `string-prefix? "http"`, `string-contains? "/"`, `file-exists?`).

2.  **Module: `src/interpreter/agents.rkt` (New Function)**
    *   **Task:** Implement `resolve-llm-md-source(source-string, env, is-url?)`.
    *   **Details:**
        ```racket
        (define (resolve-llm-md-source source-string env is-url?)
          (define content
            (if is-url?
                (fetch-url-content source-string) ; You'll need a robust URL fetcher
                (if (file-exists? source-string)
                    (with-input-from-file source-string port->string)
                    #f)))

          (unless content
            (log-error "Could not ~a content for agent source: ~a" (if is-url? "fetch" "read") source-string)
            (return #f))

          (with-handlers ([exn:fail? (lambda (e)
                                       (log-error "Failed to parse LLM-MD source '~a': ~a" source-string (exn-message e))
                                       #f)])
            (let-values ([(ast _ __) (with-input-from-string content (lambda () (parse-llm-md (current-input-port))))])
              ;; Create a *temporary, isolated* environment for this sub-agent's context
              ;; It should not inherit the full caller's env, only perhaps some globals or passed-in params.
              ;; For now, let's keep it simple and use a fresh environment.
              (let ((sub-agent-env (make-environment)))
                ;; Populate sub-agent-env with its own context.
                ;; The evaluate-llm-md function sets context variables.
                ;; We are interested in the system_message, provider, and model from *this* file.
                (evaluate-llm-md ast sub-agent-env) ; This populates sub-agent-env

                (let ((provider (string->symbol (lookup-variable/default "llm-provider" sub-agent-env "anthropic")))
                      (model (lookup-variable/default "llm-model" sub-agent-env #f))
                      (system-message (lookup-variable/default "system_message" sub-agent-env (lookup-variable/default "system" sub-agent-env "You are an agent defined in a file.")))
                      (parameters (lookup-variable/default "parameters" sub-agent-env (make-hash))))
                  (if model
                      (hash 'provider provider
                            'model model
                            'system_message system-message
                            'parameters parameters)
                      (begin
                        (log-error "LLM-MD source '~a' does not define a model in its context." source-string)
                        #f)))))))
        ```
    *   `fetch-url-content`: Needs to be implemented using `net/http-client`. Should handle errors gracefully.
    *   **Recursion/Depth Limit:** For file/URL agents, consider adding a depth counter in the `env` or as a parameter to `resolve-agent-specification` to prevent infinite recursion if files call each other.

**V. Parser/Lexer Considerations (`src/parser/*`)**

*   The current BNF for `<agent-element>` uses `TEXT` for `<agent-with-label>`.
    *   `agent-with-label ::= TEXT | TEXT ":" TEXT`
    *   `agent-element ::= <agent-with-label> | "@" VARIABLE-NAME | ε`
*   The `TEXT` token produced by the lexer for an agent specification (e.g., `"PlannerAgent"`, `"urn:llm:..."`, `"./my_agent.md"`) will be a single string.
*   The `resolve-agent-specification` function will be responsible for interpreting this string. No major parser changes seem immediately necessary for *recognizing* these as agent specs, but the *type* of the spec is determined by the resolver.

**VI. Testing Strategy**

*   **Unit tests for `resolve-agent-specification`:**
    *   Mock the `environment` with various defined agents.
    *   Test resolution of names, URNs.
    *   Test resolution of `@variables` pointing to names/URNs.
    *   Test resolution of "assistant"/blank.
*   **Unit tests for `resolve-llm-md-source` (Phase 4):**
    *   Mock `fetch-url-content` and file reading.
    *   Provide mock LLM-MD content strings.
    *   Verify correct extraction of provider/model/system_message.
*   **Integration tests:**
    *   Create `.llm-md` files that use agent chains with each type of agent definition.
    *   Verify that the correct (mocked) agent is called with the correct configuration.

**VII. Refinements and Future Considerations**

1.  **System Prompt Inheritance/Specificity:** How do system prompts interact? If `agentA` (with its own system prompt) calls `agentB` (specified as a URN, which has no explicit system prompt), what system prompt does `agentB` use?
    *   *Proposal:* URNs get a generic default. File/URL agents use their own internal system prompt. Context-defined agents use their defined system prompt.
2.  **Parameter Merging:** If the main context defines `temperature=0.8` and a specific `[[agents]]` definition has `parameters = {temperature = 0.5}`, the agent-specific one should win for that agent. The `resolved-agent-config` should reflect this.
3.  **Caching for URL-based Agents:** Fetched LLM-MD files from URLs should be cached.
4.  **Security for URL/File Agents:** Be cautious about arbitrary file reads/URL fetches.
5.  **Agent Capabilities (OCAPN):** This is a larger topic. For now, an OCAPN URI would likely resolve to some metadata that then points to an LLM URN or another resolvable agent type.

This plan breaks down the definition and resolution of agents into manageable phases, starting with the most common and straightforward cases.
