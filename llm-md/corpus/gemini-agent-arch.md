Of course. Here is a high-level review of the `gemini-cli` agentic coding tool's implementation, broken down into its core components and the notable techniques it employs. This analysis is structured to serve as a guide for an LLM to implement a similar framework in another language.

### High-Level Overview

The `gemini-cli` is a sophisticated, agentic framework designed for software engineering tasks. It operates by orchestrating a conversation between a user, a Large Language Model (LLM), and a set of powerful tools that can interact with the local file system, run shell commands, and access the web.

The architecture is built around a central **conversation loop** that is stateful, extensible, and emphasizes safety through user confirmation and parameter validation. Its key differentiators are its robust tool execution lifecycle, dynamic tool discovery, and several clever self-correction and context-gathering mechanisms.

---

### Core Architectural Components & How They Work

Here's a breakdown of the main components and their roles, which can be used as a blueprint for a new implementation.

#### 1. Configuration (`src/config/config.ts`)

*   **Purpose:** To centralize all settings and runtime parameters for the agent. This acts as a dependency injection hub for other components.
*   **How it Works:**
    *   A `Config` class is instantiated at startup with parameters like the target directory, session ID, debug flags, and tool configurations.
    *   It holds references to key services like the `ToolRegistry` and `GeminiClient`.
    *   It provides getters for all settings, such as `getModel()`, `getTargetDir()`, `getApprovalMode()`, and tool-specific allow/block lists.
    *   This class is passed to almost every other major component, ensuring consistent access to the application's state and settings.

#### 2. Main Agent Loop (`src/core/client.ts`, `src/core/turn.ts`)

*   **Purpose:** To manage the conversation flow, from sending user prompts to the LLM to processing the streamed response.
*   **How it Works:**
    1.  **`GeminiClient`:** This is the main orchestrator. Its `sendMessageStream` method initiates a "turn".
    2.  **`Turn` Class:** A `Turn` object represents a single multi-step interaction with the model. Its `run` method:
        *   Sends the user's request (and the conversation history) to the Gemini API via a `GeminiChat` instance.
        *   Processes the response as a stream.
        *   Yields a series of typed events (`GeminiEventType`) as they arrive: `Content` (text from the LLM), `ToolCallRequest`, `Error`, etc. This event-driven approach is key to its interactive nature.
        *   It collects any `ToolCallRequest` events into a `pendingToolCalls` queue.
    3.  **"Who Speaks Next?" Trick:** After a turn, if no tools are pending, the `GeminiClient` uses `checkNextSpeaker` to make another LLM call. It asks the model, based on the last response, if the model should continue working or if it's waiting for the user. This enables autonomous, multi-step task execution.

#### 3. System Prompt & Grounding (`src/core/prompts.ts`, `src/utils/memoryDiscovery.ts`)

*   **Purpose:** To provide the LLM with a strong "constitution" or set of rules, and to ground it with relevant context about the user's environment.
*   **Tricks & Techniques:**
    *   **Massive System Prompt:** `getCoreSystemPrompt` generates an extremely detailed system instruction. It defines the agent's persona, core mandates (e.g., "adhere to project conventions"), primary workflows (e.g., "Software Engineering Tasks", "New Applications"), security rules, and examples of good behavior.
    *   **Contextual Prompt Injection:** The system prompt is dynamically generated. It checks the environment (`isGitRepository`, `process.env.SANDBOX`) and injects specific sections for Git-based projects or sandboxed environments.
    *   **Hierarchical Memory:** `memoryDiscovery.ts` implements a powerful grounding mechanism. It searches for `GEMINI.md` files hierarchically (from the user's home directory down to the current working directory and its subdirectories) and concatenates their content. This allows for global, project-level, and local context.
    *   **Long-Term Memory Tool:** The `MemoryTool` (`src/tools/memoryTool.ts`) allows the agent to explicitly save facts to a global `GEMINI.md` file, providing persistent memory across sessions.

#### 4. Tool Framework & Discovery (`src/tools/`)

*   **Purpose:** To define a standard way for the agent to interact with the outside world and to make the agent extensible.
*   **How it Works:**
    1.  **`Tool` Interface:** A base `Tool` interface (`tools.ts`) defines the contract for all tools: a `schema` (for the LLM), a `validateToolParams` method, and an `execute` method.
    2.  **`ToolRegistry` (`tool-registry.ts`):** A central class that holds all available tools. It's responsible for registering built-in tools and discovering external ones.
    3.  **Dynamic Tool Discovery (Key Trick):** The registry's `discoverTools` method can find tools in two ways:
        *   **Shell Command:** It can execute a user-configured shell command (`toolDiscoveryCommand`) that is expected to output a JSON array of tool schemas. This allows any project to define its own custom tools.
        *   **MCP (Model Context Protocol):** It uses `mcp-client.ts` to connect to external tool servers (via Stdio, HTTP SSE, etc.) and lists the tools they provide. This makes the agent a client in a larger ecosystem of tools.
    4.  **Built-in Tools:** A rich set of built-in tools for filesystem operations (`read_file`, `write_file`, `edit`, `ls`, `glob`, `grep`), web access (`web_search`, `web_fetch`), and shell execution (`run_shell_command`).

#### 5. Tool Execution & User Safety (`src/core/coreToolScheduler.ts`)

*   **Purpose:** To robustly manage the lifecycle of tool calls, from request to completion, with a strong emphasis on user confirmation and safety.
*   **How it Works:**
    1.  **`CoreToolScheduler`:** This is the heart of the agent's action phase. It receives the `pendingToolCalls` from a `Turn`.
    2.  **State Machine:** It manages each tool call with a clear status: `validating` -> `awaiting_approval` -> `scheduled` -> `executing` -> (`success` | `error` | `cancelled`).
    3.  **User Confirmation:** Before execution, it calls the tool's `shouldConfirmExecute` method. If this returns a `ToolCallConfirmationDetails` object, it pauses and waits for user input (e.g., accept, reject, modify).
    4.  **Interactive Modification (Key Trick):** For tools that are `ModifiableTool`s (like `edit` and `write_file`), the user can choose to `ModifyWithEditor`. This opens a diff of the proposed change in their configured editor (`vscode`, `vim`, etc.). The framework waits for the editor to close, reads the modified file, and updates the tool's parameters before executing.
    5.  **Execution & Response:** Once approved, it calls the tool's `execute` method and formats the result back into a `functionResponse` that the LLM can understand.

#### 6. Self-Correction (Key Trick) (`src/utils/editCorrector.ts`)

*   **Purpose:** To handle cases where the LLM generates a tool call with slightly incorrect parameters, preventing brittle failures.
*   **How it Works:**
    *   The `edit` and `write_file` tools use the `ensureCorrectEdit` utility.
    *   If the `old_string` in an `edit` call doesn't exist in the file, this utility doesn't just fail. It makes *another* LLM call, providing the file content and the failed `old_string`, and asks: "What did you *really* mean to find?".
    *   It also uses the LLM to fix common string escaping issues that models often produce.
    *   This self-correction loop makes the agent dramatically more robust and successful at complex file modifications.

---

### Instructions for an LLM to Implement a Similar Framework

You are to design an agentic framework in `<Target Language>`. It should be capable of understanding user requests, using tools to interact with the local system, and completing software engineering tasks. Base your design on the following architectural principles from the `gemini-cli` project.

**1. Core Components:**

*   **Configuration Class:** Create a central `Config` class. It should load settings from files or environment variables and be passed to other components for context. It will manage settings like the LLM model name, the project's root directory, and tool-specific permissions.
*   **Main Agent Client:** Create a primary `AgentClient` class. This class will manage the chat history and the main interaction loop.
    *   It should have an `initialize` method that sets up the initial context, including a detailed system prompt and information about the user's environment (CWD, OS, file structure).
    *   It should have a `sendMessage` (or `sendMessageStream`) method that takes user input and starts a "turn".
*   **Turn Manager Class:** Create a `Turn` class to encapsulate one round of interaction with the LLM.
    *   Its `run` method should take the current history and new user input, send it to the LLM API, and process the streaming response.
    *   As it processes the stream, it should identify and queue up any `ToolCallRequest`s made by the LLM.
*   **Tool Scheduler Class:** Create a `ToolScheduler` class to manage the execution of tool calls requested by the LLM.
    *   Implement a state machine for each tool call (e.g., `PENDING`, `AWAITING_CONFIRMATION`, `EXECUTING`, `COMPLETED`).
    *   Before executing, it must call a confirmation method on the tool.
    *   It should execute approved tools and pass their results back to the `AgentClient` to be added to the chat history.

**2. Tooling and Extensibility:**

*   **Tool Interface:** Define a `Tool` interface or abstract class. It must include:
    *   `name`: A unique identifier.
    *   `description`: A clear, concise explanation for the LLM.
    *   `parameters`: A schema (e.g., JSON Schema) defining the inputs.
    *   `execute`: A method to perform the tool's action.
    *   `shouldConfirmExecute` (Optional but Recommended): A method that returns details for a user confirmation prompt if the action is sensitive.
*   **Tool Registry:** Create a `ToolRegistry` class to hold all available tools.
*   **Dynamic Tool Discovery:** Implement a mechanism in the `ToolRegistry` to discover tools at runtime. Consider two strategies:
    1.  **Command-based:** Execute a shell command that prints a JSON definition of available tools.
    2.  **Server-based:** Connect to external tool servers using a standard protocol (like MCP, or a simple HTTP-based one) to fetch their tool definitions.
*   **Implement Core Tools:** Create a library of essential tools for:
    *   **File System:** `readFile`, `writeFile`, `editFile`, `listFiles`, `searchFiles` (glob), `searchText` (grep).
    *   **Shell:** `executeShellCommand`.
    *   **Web:** `webSearch`, `fetchUrl`.

**3. Key Techniques and "Tricks" to Implement:**

*   **Detailed System Prompt:** Create a comprehensive system prompt that defines the agent's goals, rules, workflows, and safety constraints. It should include examples of good tool use. Make parts of the prompt dynamic to inject context about the current environment (e.g., if it's a Git repository).
*   **Hierarchical Context Loading:** Before starting a session, search for special context files (e.g., `AGENT_CONTEXT.md`) in a hierarchy (e.g., user home directory, project root, current directory) and prepend their content to the conversation history.
*   **LLM-Powered Self-Correction:** For tools that modify files (`editFile`), if the tool fails because the text to be replaced isn't found, implement a fallback. This fallback should make a *new* LLM call, providing the file content and the failed search string, asking the LLM to provide the correct string that it likely intended to find.
*   **Interactive Modification:** For file modification tools, implement an "edit in editor" confirmation option. This should:
    1.  Create two temporary files: one with the original content, one with the agent's proposed new content.
    2.  Open these two files in the user's preferred external editor in "diff" mode.
    3.  Wait for the editor process to exit.
    4.  Read the (potentially modified) content from the "new" temp file and use that for the final tool execution.
*   **Tool Safety Mechanisms:**
    *   For the `executeShellCommand` tool, implement an allowlist/blocklist for commands and command prefixes. This should be configurable.
    *   For all filesystem tools, ensure that they strictly operate within the configured project root directory and cannot access parent or arbitrary system directories.
*   **Autonomous Continuation Loop:** After a model response, if no tools were called, implement a `checkNextSpeaker` function. This function makes a quick, separate LLM call to determine if the agent should continue working autonomously or wait for user input. This enables multi-step tasks.

By following these architectural patterns and implementing these key techniques, you will create a powerful, robust, and safe agentic framework similar to `gemini-cli`.


Excellent feedback. This is exactly the kind of critical review that turns a good design into a robust and maintainable one. The suggestions for using the AST parser, running in-process, and enhancing safety are particularly high-leverage.

I will incorporate this feedback directly into a revised, more detailed implementation plan.

### Overall Approach (Unchanged)

The core concept remains the same: an `agent` subcommand that uses an `llm-md` file as a stateful "scratchpad." The agent loop of **Observe -> Think -> Act -> Update** is sound and aligns with the project's philosophy.

### Summary of Key Changes based on Feedback

*   **Action Parsing (HLT 2.1):** The agent will now use the existing `llm-md` parser on the LLM's output instead of brittle regexes.
*   **Action Execution (HLT 2.2):** The `evaluate` command will be run in-process by calling interpreter modules directly, eliminating the overhead and unreliability of `system*`.
*   **Cost Tracking (SR 3.2):** Cost calculation will be moved into the `llms` provider layer. The agent loop will simply sum the cost returned by each `send-prompt` call.
*   **Safety and Robustness (SR 3.1, 3.3, HLT 2.4):** Path sanitization, command timeouts (`with-limits`), and infinite loop detection will be integrated from the start.
*   **Prompting (HLT 2.5):** The agent's core rules ("constitution") will be separated from its goal-specific persona prompt for better maintainability.
*   **Extensibility (HLT 2.6):** The agent loop will expose hooks for future integrations like GUIs or advanced telemetry.

---

### Revised Implementation Plan

---

### Phase 1: Agent Scaffolding and Core Loop

**Goal:** Establish the `agent` subcommand, the main loop structure, and the agent configuration file format.

1.  **Modify `src/cli.rkt`:**
    *   Add the `agent` subcommand.
    *   Add CLI flags `--max-iterations` and `--max-cost`. Handle `0` or `"infinity"` as "no limit".
    *   The `agent` command handler will call a new function `run-agent-loop` from `src/interpreter/agent-runner.rkt`.
    *   It will catch the `exn:agent:finish` exception to handle graceful exits, print the final message, and set the exit code to `0`.

2.  **Create New File: `src/interpreter/agent-runner.rkt`:**
    *   This file will contain the main agent logic.
    *   Define a new exception `(struct exn:agent:finish exn:break () #:transparent)`.
    *   Define `run-agent-loop` which:
        *   Accepts the agent definition file path and resource constraints.
        *   Accepts optional keyword arguments for hooks: `#:before-think (λ (...) ...)` and `#:after-act (λ (...) ...)` (HLT 2.6).
        *   Parses the definition file to get the `goal`, `scratchpad_file`, `agent_llm_model`, etc.
        *   Initializes the scratchpad file if it doesn't exist, containing the initial goal.
        *   Starts the main loop, passing the hook procedures down.

3.  **Create New File: `src/interpreter/constants.rkt` (or modify existing):**
    *   Add `AGENT_CONSTITUTION_PROMPT`: A multi-line string defining the agent's core rules (e.g., "You must only use the available tools," "Always use safe file paths"). (HLT 2.5)

---

### Phase 2: Thinking and Acting In-Process

**Goal:** Implement a robust `think` and `act` cycle using the AST parser and in-process evaluation.

1.  **Enhance `src/interpreter/agent-runner.rkt`:**
    *   Implement `agent-think(scratchpad_file, agent_llm_model, goal)`:
        *   It will call a new helper `trim-scratchpad(content)` to prevent the context from growing indefinitely (HLT 2.3). This helper can implement a "first context + last N turns" strategy.
        *   It will call `build-agent-system-prompt(goal)` which now combines the `AGENT_CONSTITUTION_PROMPT` with the specific goal (HLT 2.5).
        *   It calls `send-prompt` and returns the `llm-response` struct.
    *   Implement `agent-act(thought)`:
        *   **No Regex:** It takes the raw `thought` string from the LLM. It calls `(parse-user-message-content thought)` to get a list of AST nodes (HLT 2.1).
        *   It filters this list for `llm-md-command?` nodes.
        *   For each command, it calls a new dispatch function: `execute-agent-command(command-ast, agent-env)`.
        *   The result of the last executed command is returned as the observation.
    *   Implement `agent-update-scratchpad(scratchpad_file, thought, observation)`:
        *   Appends the full `thought` from the LLM (for perfect replayability) and the `observation` to the scratchpad file.
    *   Update `run-agent-loop`:
        *   Integrate the above functions.
        *   Remove the `sleep 2` placeholder.
        *   Add **stuck detection**: Track the last 2-3 `thought`s. If they are identical, and the `observation` is also identical, exit with a "stuck" error (HLT 2.4).

2.  **Create New File: `src/interpreter/agent-tools.rkt`:**
    *   This module will contain the Racket implementations of the agent's tools.
    *   Define `execute-agent-command(command-ast, agent-env)`: This will be a `match` dispatcher on the type of command content.
    *   Implement `interpret-evaluate-command(file-to-evaluate, agent-env)`:
        *   **In-Process Execution:** It will NOT call `system*`. Instead, it will:
            1.  Parse the `file-to-evaluate` using `parse-llm-md`.
            2.  Call `process-llm-md-ast` (from `src/cli.rkt`) to execute it. This function already handles the full evaluation pipeline.
            3.  Capture the last message from the returned `conversation` struct and return it as a string observation (HLT 2.2).
    *   Add placeholder functions for `read_file`, `write_file`, etc., which will be implemented in Phase 4.

---

### Phase 3: Robust Resource Constraints

**Goal:** Move cost tracking into the provider layer and integrate it cleanly into the agent loop.

1.  **Modify `src/llms/types.rkt`:**
    *   Define `(struct llm-response (content usage-info cost-usd) #:transparent)`. `usage-info` is a hash of tokens, and `cost-usd` is the calculated cost for that single call.

2.  **Modify `src/llms/api.rkt`:**
    *   Update `send-prompt` to return the new `llm-response` struct.
    *   The `parse-response-fn` for each provider in `providers.rkt` and `custom-providers.rkt` must be updated to extract token usage (e.g., from `response.usage`).
    *   After parsing, `send-prompt` will use `estimate-cost` to calculate the cost for that call and populate the `cost-usd` field in the `llm-response` struct.

3.  **Update `src/interpreter/agent-runner.rkt`:**
    *   The `run-agent-loop` no longer needs to call `estimate-cost`.
    *   It receives the `llm-response` struct from `agent-think`.
    *   It adds `(llm-response-cost-usd llm-resp)` to its `current-cost` accumulator. This makes the loop cleaner and centralizes cost logic in the provider layer (SR 3.2).

---

### Phase 4: Tooling, Safety, and Final Polish

**Goal:** Implement the basic toolset with critical safety features.

1.  **Enhance `src/interpreter/agent-tools.rkt`:**
    *   Implement the `read_file`, `write_file`, and `list_files` tool handlers.
    *   **Path Sanitization (SR 3.1):**
        *   Create a `sanitize-agent-path(path-str, base-dir)` helper in `src/interpreter/utils.rkt`. This function must:
            *   Resolve the path against `base-dir`.
            *   Ensure the resulting absolute path is still within `base-dir`.
            *   Reject any paths containing `..` or starting with `/`.
        *   All tool functions (`interpret-evaluate-command`, `read_file`, `write_file`) **must** use this sanitizer before accessing the filesystem.
    *   **Timeout Handling (SR 3.3):**
        *   Wrap the core logic of each tool execution (especially `evaluate`) in `(with-limits cpu-ms wall-ms (thunk))`. This prevents the agent from hanging on a long-running sub-task.

2.  **Update `src/interpreter/constants.rkt`:**
    *   Refine the `AGENT_CONSTITUTION_PROMPT` to include clear instructions and examples for all the new tools (`read_file`, `write_file`, `list_files`, `finish`).

3.  **Unit Testing:**
    *   Write tests for `sanitize-agent-path`.
    *   Write tests for each tool in `agent-tools.rkt`, including failure cases (file not found, sanitized path rejected).
    *   Write an integration test for the `run-agent-loop` that runs a simple goal and verifies the scratchpad content.

By following this revised plan, we address the potential pitfalls early, resulting in a more performant, robust, and secure agent foundation that is ready for future expansion.
