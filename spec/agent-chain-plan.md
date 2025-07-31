**I. Goal**

To enable `llm-md` to process agent chains specified in user or agent messages. The content of the message initiating the chain will be passed to the first agent(s) in the chain. The chain will then execute according to fan-out, sequential, or fan-in operations, with mechanisms to manage and aggregate responses.

**II. Current State Analysis**

1.  **BNF:** The BNF clearly defines `<agent-chain>`, `<agent-elements>`, `<agent-element>`, and `<operation>`. This is well-specified.
2.  **CLI (`llm-md`):**
    *   `process-llm-md` and `process-llm-md-ast` are the main entry points for evaluation.
    *   Currently, `process-llm-md-ast` evaluates the entire AST into a `conversation` struct and then sends this *entire conversation* to a *single* LLM provider/model.
    *   The provider/model is determined by CLI flags or the `### context >>>` TOML section.
3.  **Source Code (`src`):**
    *   `parser/ast.rkt`: Contains struct definitions for `agent-chain`, `agent-element`, `operation`, etc., matching the BNF. This is good.
    *   `parser/parser.rkt`: Likely parses the agent chain syntax and populates these AST structs. We'll need to verify this.
    *   `interpreter/evaluation.rkt`: `evaluate-llm-md` constructs the `conversation` struct. It interprets messages but doesn't seem to have specific logic for executing agent chains beyond parsing them into the AST.
    *   `interpreter/interpreter.rkt`: `interpret-message` processes individual messages. If an agent chain is present on a message, this is where its execution should be triggered.
    *   `interpreter/agents.rkt`: This file *already contains significant groundwork* for interpreting agent chains (`interpret-agent-chain`, `handle-fan-out`, `handle-fan-in`, `handle-sequential`). It manages `agent-state` and `chain-results`. This is a major advantage. However, it seems this logic might be for interpreting the *structure* of the chain rather than *executing* LLM calls for each agent and handling their I/O.
    *   `llms/api.rkt`: `send-prompt` is used for making calls to LLM providers. This will be crucial for individual agents in the chain.

**III. Proposed High-Level Changes**

1.  **Agent Definition:** Introduce a way to define agents (their provider, model, system prompt, etc.). This could be via the `### context >>>` TOML section.
2.  **Chain Execution Trigger:** When `interpret-message` encounters a message with an associated `<agent-chain>`, instead of (or in addition to) just adding the message content to the main conversation, it will trigger the execution of this agent chain.
3.  **Input to Chain:** The content of the message that defines the chain will serve as the initial input to the first agent(s) in that chain.
4.  **Agent Invocation:** Each agent step in the chain will involve:
    *   Looking up the agent's definition.
    *   Constructing a specific prompt for that agent (agent's system message + current input from chain).
    *   Calling `llms/api.rkt:send-prompt` (or a wrapper).
5.  **Chain Logic Enhancement:** The existing logic in `interpreter/agents.rkt` will be enhanced to manage the flow of data (inputs/outputs) between agents, perform actual LLM calls, and handle responses based on fan-out, sequential, and fan-in operations.
6.  **Response Aggregation:** The final output of the agent chain execution will need to be determined (e.g., the response from the last agent, a combined response) and then potentially formatted as a new "assistant" message in the main conversation.

**IV. Detailed Design and Implementation Steps**

**Phase 1: Agent Definition and Basic Chain Execution**

1.  **Agent Configuration (`interpreter/evaluation.rkt`, `interpreter/environment.rkt`):**
    *   Define a TOML structure for agent configurations within `### context >>>`.
        ```toml
        # In ### context >>>
        [[agents]]
        name = "PlannerAgent"
        # provider_urn = "urn:llm:anthropic:claude-3-opus-20240229" # Alternative
        provider = "anthropic"
        model = "claude-3-opus-20240229"
        system_message = "You are a meticulous planner. Break down the user's request into a sequence of steps."
        # Other parameters like temperature, max_tokens can be added here

        [[agents]]
        name = "CodeGeneratorAgent"
        provider = "openai"
        model = "gpt-4-turbo-preview"
        system_message = "You are an expert programmer. Write code for the given task."
        ```
    *   In `evaluate-llm-md` (in `evaluation.rkt`), parse this `[[agents]]` table and store the configurations in the `environment` (e.g., in a dedicated hash-table within the environment, keyed by agent name).

2.  **Modify `interpreter/interpreter.rkt:interpret-message`:**
    *   When processing an `agent-message` (or `user-message` if it can also have chains):
        *   Check if `(agent-message-agent-chain msg)` (or equivalent AST accessor) is present and not empty.
        *   If a chain exists:
            *   Extract the content of the current message (`(agent-message-content msg)`). This becomes the `initial-input` for the chain.
            *   Call a new function, e.g., `execute-agent-chain` (to be implemented in `interpreter/agents.rkt`), passing the parsed `agent-chain` AST node, `initial-input`, and the current `env`.
            *   The result from `execute-agent-chain` will be the "response" of this chained execution. This response should then be structured as a standard message hash (e.g., `(hash 'role "assistant" 'content chain-response)` or similar) and become the result of `interpret-message`.
        *   If no chain is present, the existing logic (treating the message content as direct input for the *main* LLM call) applies.

3.  **Enhance `interpreter/agents.rkt` - Core Execution Logic:**
    *   Create `execute-agent-chain (chain-ast initial-input env)`:
        *   This will be the main orchestrator. It will use and enhance the existing `interpret-agent-chain`'s structural understanding.
        *   It needs to manage the `current-input` as it flows through the chain.
        *   For each step/operation defined in `chain-ast`:
            *   **Sequential (`>>>`):**
                *   For each `agent-element` in sequence:
                    *   `agent-response = execute-agent-element(element, current-input, env)`
                    *   `current-input = agent-response` (output of one is input to next)
                *   The final `agent-response` is the output of this sequential block.
            *   **Fan-Out (`>>=`, Broadcast):**
                *   For each `agent-element` in the fan-out group:
                    *   Concurrently (or sequentially for simplicity first) call `execute-agent-element(element, current-input, env)`.
                *   Collect all responses: `list-of-responses = [resp1, resp2, ...]`.
                *   `current-input = list-of-responses` (this becomes the input for the next operation, which is often Fan-In).
            *   **Fan-In (`=>>`, Merge):**
                *   The `current-input` is expected to be a `list-of-responses` from a previous Fan-Out.
                *   The `agent-elements` associated with the Fan-In operation define the merging agent. Typically, it's the *last* agent in the elements following the `=>>` operator. (The BNF implies `agent-chain = agent-chain op agent-elements`. The elements of this Fan-In are in the latter `agent-elements`).
                *   `merged-input = combine-responses(current-input)` (e.g., string-join with separators, or pass as a list of structured inputs).
                *   `agent-response = execute-agent-element(merging-agent-element, merged-input, env)`.
                *   `current-input = agent-response`.
        *   The final `current-input` after processing all operations in `chain-ast` is the result of `execute-agent-chain`.

    *   Create `execute-agent-element (element-ast current-input-for-agent env)`:
        *   `agent-ast = (agent-element-agent element-ast)`
        *   `agent-name = interpret-agent(agent-ast, env)` (uses existing logic to get name/ref).
        *   `agent-label = interpret-label((agent-element-label element-ast), env)` (for naming results).
        *   Look up `agent-name` in `env` to get its configuration (provider, model, system_message). If not found, error or use a default.
        *   Construct a `conversation` for this specific agent:
            *   `agent-system-prompt = (hash-ref agent-config 'system_message)`
            *   `agent-provider = (hash-ref agent-config 'provider)`
            *   `agent-model = (hash-ref agent-config 'model)`
            *   `agent-specific-conversation = (make-conversation (list (hash 'role "user" 'content current-input-for-agent)) agent-system-prompt)`
        *   Invoke the LLM: `response-content = send-prompt (string->symbol agent-provider) agent-specific-conversation #:model agent-model`.
        *   Store the `response-content` in `chain-results` (from `agents.rkt`) using `agent-label` or `agent-name` as the key.
        *   Return `response-content`.

    *   Implement `combine-responses(list-of-responses)`:
        *   For now, a simple string concatenation: `(string-join list-of-responses "\n\n---\n\n")`.
        *   Later, this could involve another LLM call for summarization/synthesis if a "merger agent" is implicitly defined or specified.

**Phase 2: CLI Integration and Response Management**

1.  **Modify `cli/llm-md.rkt:process-llm-md-ast`:**
    *   After `(evaluate-llm-md ast env ...)` produces the initial `conv`:
        *   Check the *original last message AST node* from `ast` (before evaluation added more messages). If it had an agent chain:
            *   The "response" is already handled by the new `interpret-message` calling `execute-agent-chain`. The `updated-conv` returned by `process-llm-md-ast` will already contain the chain's final output as the last assistant message.
        *   If the last message AST node *did not* have a chain:
            *   The existing logic of calling `send-prompt` with the full `conv` (or `updated-conv`) to a single default/specified LLM should execute.

2.  **Handling of `@VARIABLE-NAME` as Agent:**
    *   Ensure `interpret-agent` in `agents.rkt` correctly resolves `@VAR` to an agent configuration previously stored in the environment. The value of `@VAR` should be an agent name defined in `[[agents]]` or perhaps another URN.

3.  **Response Formatting:**
    *   The `execute-agent-chain` should return a single string as its final output.
    *   If a chain ends in a Fan-Out and there's no subsequent Fan-In to a single agent, `execute-agent-chain` should decide how to present the multiple responses (e.g., a Markdown list of responses, or a JSON array). This string becomes the content of the final "assistant" message.
    *   Example structure for the output message in `llm-md` file if a chain was executed:
        ```
        ### user query-with-chain >>> agentA >>> agentB
        User's actual query content.

        ### ChainOutput assistant >>>
        This is the final response from agentB after processing through agentA.
        If the chain ended in fan-out, this might be:
        Response from AgentX: ...
        Response from AgentY: ...
        ```
        The `ChainOutput` part could be a conventional name, or derived from the last agent in the chain, or a special role.

**Phase 3: Testing and Refinements**

1.  **Unit Tests (`interpreter/agents.rkt`):**
    *   Test `execute-agent-element` with mock `send-prompt`.
    *   Test `execute-agent-chain` for sequential, fan-out, and fan-in logic, mocking `execute-agent-element`.
    *   Test `combine-responses`.
2.  **Integration Tests (`cli/llm-md.rkt`):**
    *   Create simple `.md` files with different agent chain structures.
    *   Define mock agents in the `### context >>>` that perhaps just return predefined strings or slightly transform input (to avoid actual LLM costs during most tests).
    *   Verify that the output in the `.md` file (or JSON output) is as expected.
    *   Test chains ending in different operations.
3.  **Error Handling & Logging:**
    *   Ensure robust error handling if an agent in the chain fails or if an agent definition is missing.
    *   Add detailed logging (using existing `logging.rkt`) for chain execution steps, inputs, and outputs of each agent.
4.  **Parenthesized Chains `(A >>> B) >>= C`:**
    *   The existing recursive structure of `interpret-agent-chain` and `interpret-agent-elements` in `agents.rkt` should handle this. `execute-agent-chain` will need to mirror this recursion. The result of a sub-chain becomes the input or part of the input for the next operation.

**V. File-Specific Change Summary**

*   **`cli/llm-md.rkt`:**
    *   Modify `process-llm-md-ast` to conditionally execute chains or fall back to single LLM call.
*   **`src/interpreter/evaluation.rkt`:**
    *   Parse `[[agents]]` configurations from TOML in `evaluate-llm-md` and store them in the environment.
*   **`src/interpreter/interpreter.rkt`:**
    *   Modify `interpret-message` to detect agent chains and trigger `execute-agent-chain`.
*   **`src/interpreter/agents.rkt`:**
    *   Implement `execute-agent-chain`, `execute-agent-element`, `combine-responses`.
    *   Enhance existing chain interpretation functions (`interpret-agent-chain`, `handle-fan-out`, etc.) to use these new execution functions and manage I/O flow.
*   **`src/parser/ast.rkt`:**
    *   Verify AST structures are complete for agent chains (seems they are).
*   **`src/parser/parser.rkt` & `src/parser/lexer.rkt`:**
    *   Verify correct parsing of agent chains in message headers. The provided BNF and existing parser setup might already cover this.
*   **`src/llms/api.rkt`:**
    *   No direct changes initially, but `send-prompt` will be called more frequently (once per agent step).

**VI. Future Enhancements (Post-MVP)**

*   **Streaming Responses through Chains:** Complex, especially with fan-out/fan-in.
*   **Advanced Response Merging:** Allow specifying a "merger agent" (another LLM call) for Fan-In.
*   **Tool-Using Agents:** Allow agents to be local functions or tools, not just LLMs.
*   **Global Agent Registry:** Beyond per-file context, allow defining agents globally.
*   **Explicit State Passing:** More sophisticated state management between agents than just prior output.

This plan focuses on leveraging the existing structure in `agents.rkt` and integrating the actual LLM call execution into it. The key is to clearly define how agent configurations are provided and how data flows between agents in the chain.
