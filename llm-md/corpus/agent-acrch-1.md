Of course. Here is a comprehensive architecture document based on our discussion. This document formalizes the design for creating customizable, log-based agents within the `llm-md` framework.

---

### **LLM-MD Agent Framework Architecture**

**Version:** 1.0  
**Date:** 2024-05-28  
**Author:** Anuna Research (derived from conversation)

### 1. Overview

This document outlines the architecture for a modular and transparent agent framework within the `llm-md` ecosystem. The primary goal is to decompose the classic agent reasoning cycle (sense, propose, evaluate, select, learn) into a series of distinct, customizable `llm-md` files.

This approach moves beyond monolithic agent definitions, allowing developers to inspect, modify, and compose agent strategies by editing simple markdown files. The agent's entire "thought process" is persisted as a turn-by-turn conversational log for each reasoning step, providing unprecedented auditability and debuggability.

### 2. Core Concepts

#### 2.1. The Agent Loop (SPESAL Cycle)

The agent operates in a continuous loop, modeled after standard cognitive cycles in AI research. Each iteration involves the following steps:

1.  **Sense:** Gather information about the environment and the current problem state.
2.  **Propose:** Generate one or more candidate actions based on the current state.
3.  **Evaluate:** Score each candidate action against a set of criteria (e.g., utility, cost, safety).
4.  **Select:** Choose the best action to execute from the evaluated candidates.
5.  **Act:** Execute the selected action in the external environment (e.g., run a shell command).
6.  **Learn:** Reflect on the outcome of the action and update internal knowledge or state.

#### 2.2. The Agent Directory

An agent is defined not by a single file, but by a directory containing a set of `.md` files. Each file corresponds to a step in the agent loop.

```
/path/to/my-agent/
├── sense.md
├── propose.md
├── evaluate.md
├── select.md
└── learn.md
```

#### 2.3. Step Definition Files

Each `.md` file (e.g., `propose.md`) defines the behavior for that step. It contains a standard `llm-md` context block (`### context >>>`) where the user can specify the system prompt, LLM model, parameters, and other configurations for that specific task.

#### 2.4. Living Logs

The step definition files are not static. During execution, the agent orchestrator appends new `### user >>>` and `### assistant >>>` messages to these files for each iteration. This transforms each file into a complete, chronological log of every time that reasoning step was performed, with the full history available as context for the next turn.

#### 2.5. The Shared Agent Environment

A single, mutable Racket environment (`loop-env`) persists across all steps within a single iteration of the agent loop. This environment acts as the agent's short-term memory, allowing data to be passed from one step to the next.

-   **Writing to Environment:** The output of each step is programmatically placed into a variable in the environment (e.g., the output of `sense.md` is stored in the `sense_output` variable).
-   **Reading from Environment:** Steps can access data from the environment using `{{@variable_name}}` syntax within their prompts. This is resolved and inlined by the orchestrator before the LLM call.

### 3. System Architecture & Components

The framework consists of a new orchestrator that leverages the existing `llm-md` interpreter core.

```
+------------------+       +----------------------------+
|   User via CLI   |------>|  Agent Loop Orchestrator   |
| (llm-md agent)   |       |   (agent-loop.rkt)         |
+------------------+       +-------------+--------------+
                                         |
                                (reads/writes/appends)
                                         |
                       +-----------------v------------------+
                       |          Agent Directory          |
                       | (+ sense.md, propose.md, etc.)   |
                       +------------------------------------+
                                         |
                      (manages)          | (executes)
                         |               |
         +---------------v---------------+------------------+
         |                                                  |
+--------v---------+      +--------------------------------v------+
| Shared Agent Env |<---->|     LLM-MD Interpreter Core           |
|   (loop-env)     |      | (evaluation.rkt, agent-chain.rkt)   |
+------------------+      +---------------------------------------+
```

#### 3.1. CLI Entry Point (`cli.rkt`)

-   **Responsibility:** To expose the new functionality to the user.
-   **Implementation:** A new `agent` subcommand is added.
    -   `llm-md agent /path/to/agent-dir`
    -   It accepts flags for passing an initial problem description (`--splice`), setting the provider/model, and controlling the number of iterations.
    -   It invokes the `run-agent-loop` function from the orchestrator.

#### 3.2. Agent Loop Orchestrator (`agent-loop.rkt`)

-   **Responsibility:** To manage the agent's main execution cycle.
-   **Implementation:**
    -   `run-agent-loop`: The main function that initializes the shared environment and runs the loop for a specified number of iterations.
    -   `execute-and-log-step`: A helper function that encapsulates the logic for a single step:
        1.  Constructs the `user` prompt for the current step by inlining variables from the shared environment.
        2.  Appends this prompt as a new `### user >>>` message to the corresponding `.md` file.
        3.  Executes the *entire* modified `.md` file using the existing `process-llm-md-ast` interpreter function.
        4.  Extracts the latest assistant response from the resulting conversation.
        5.  Appends this response as a new `### assistant >>>` message to the `.md` file.
        6.  Places the extracted output into the shared environment in a conventional variable (e.g., `sense_output`).

#### 3.3. LLM-MD Interpreter Core (Existing Modules)

-   **Responsibility:** To parse and execute a given `llm-md` file.
-   **Implementation:** The agent orchestrator relies on the existing, robust interpreter.
    -   `parser.rkt`: Parses the `llm-md` files.
    -   `evaluation.rkt`: Evaluates the AST, processes the context block, and prepares the conversation.
    -   `agent-chain.rkt`: Executes the agent chain within the `.md` file to generate an LLM response.

### 4. Data Flow and Execution Cycle (Single Iteration)

1.  **Initialization:** `run-agent-loop` creates a `loop-env` and populates it with `problem_description` and `iteration_current`.

2.  **`sense` Step:**
    -   **Input:** The orchestrator creates a prompt string containing `{{@problem_description}}` and the output of `{{$ ls }}`.
    -   **Action:** Appends the prompt to `sense.md` and executes the file.
    -   **Output:** The LLM's response (e.g., a summary of the state) is extracted.
    -   **Environment Update:** `(define-variable! "sense_output" ... loop-env)`

3.  **`propose` Step:**
    -   **Input:** The orchestrator creates a prompt containing `{{@sense_output}}`.
    -   **Action:** Appends the prompt to `propose.md` and executes the file.
    -   **Output:** The LLM's response (e.g., a Racket list of command strings) is extracted.
    -   **Environment Update:** `(define-variable! "propose_output" ... loop-env)`

4.  **`evaluate` Step (Inner Loop):**
    -   **Input:** The orchestrator parses the `propose_output` list. For each `candidate_action` in the list:
        -   It creates a temporary environment inheriting from `loop-env`.
        -   It defines `candidate_action` in this temporary environment.
        -   It creates a prompt containing `{{@problem_description}}` and `{{@candidate_action}}`.
    -   **Action:** It appends the prompt to `evaluate.md` and executes it.
    -   **Output:** The LLM's response (e.g., `'(action score "reason")`) is extracted. This is repeated for all proposals.
    -   **Environment Update:** The collected evaluation lists are formatted into a single string and stored: `(define-variable! "action_evaluations" ... loop-env)`

5.  **`select` Step:**
    -   **Input:** The orchestrator creates a prompt containing `{{@action_evaluations}}`.
    -   **Action:** Appends the prompt to `select.md` and executes the file.
    -   **Output:** The LLM's response (a single command string) is extracted.
    -   **Environment Update:** `(define-variable! "select_output" ... loop-env)`

6.  **`act` Step (Orchestrator Logic):**
    -   **Action:** The orchestrator takes the `select_output` string and executes it directly using `exec-shell`.
    -   **Output:** The stdout/stderr from the command.
    -   **Environment Update:** `(define-variable! "action_result" ... loop-env)`

7.  **`learn` Step:**
    -   **Input:** The orchestrator creates a prompt containing `{{@select_output}}` and `{{@action_result}}`.
    -   **Action:** Appends the prompt to `learn.md` and executes it.
    -   **Output:** The LLM's response (a summary of the learning).
    -   **Environment Update:** `(define-variable! "learn_output" ... loop-env)`

8.  The loop checks for a termination condition (e.g., `(lookup-variable "agent_should_stop" loop-env)`) and either ends or starts the next iteration.

### 5. Customization and Extensibility

This architecture is designed for maximum user control:

-   **Strategy Modification:** Users can change an agent's strategy by simply editing the system prompts in the `.md` files. For example, changing the `propose.md` prompt from "propose three shell commands" to "propose a single Python script" completely alters its behavior.
-   **Model Swapping:** Each step can use a different model best suited for the task (e.g., a cheap, fast model for `sense` and a powerful, slower model for `select`). This is configured in the `### context >>>` block of each file.
-   **Data Schemas:** The format of data passed between steps (e.g., `propose_output`) is defined by the user's prompts. While the examples use Racket lists, a user could specify JSON, XML, or any other format, as long as the consuming step is prompted to expect it.
-   **Non-LLM Steps:** Steps can be implemented without LLMs by using Racket code blocks (`{{# ... #}}`), as shown in the initial `select.md` example, making the process more efficient and deterministic where possible.

### 6. Example Initial Agent Files

A user would create the following files to start a new agent. The system will build upon them.

**`sense.md`:**
```markdown
### context >>>
system = "You are a sensor agent. Your task is to combine the provided information into a single, structured summary representing the current state of the world."
model = "urn:llm:anthropic:claude-3-haiku-20240307"
```

**`propose.md`:**
```markdown
### context >>>
system = "You are a planning agent. Based on the current state, propose a list of three distinct shell commands. Your output MUST be a valid Racket list of strings."
model = "urn:llm:openai:gpt-4"
parameters = { temperature = 0.8 }
```

**`evaluate.md`:**
```markdown
### context >>>
system = "You are an evaluation agent. Given an action, score its utility from 1-10. Your output MUST be a Racket list: '(action score \"reasoning\")."
model = "urn:llm:google:gemini-1.5-flash"
```

**`select.md`:**
```markdown
### context >>>
system = "You are the selection agent. Given a list of evaluated actions, choose the best one. Output ONLY the action string."
model = "urn:llm:anthropic:claude-3-opus-20240229"
```

**`learn.md`:**
```markdown
### context >>>
system = "You are a learning agent. Reflect on the action taken and its result. Provide a one-sentence summary of what was learned."
model = "urn:llm:anthropic:claude-3-sonnet-20240229"
```

### 7. Future Considerations

-   **Parallel Evaluation:** The `evaluate` step is an ideal candidate for parallelization. The orchestrator could spawn multiple threads to evaluate all proposals concurrently.
-   **Advanced State Management:** The `loop-env` could be enhanced to interface with more persistent or structured memory systems, such as a vector database or a traditional database, managed via the `learn` step.
-   **Error Recovery:** The loop could be made more resilient. If a step fails, a "recovery" step could be triggered to analyze the error and propose a fix.
-   **Dynamic Loop Structure:** The agent loop itself could be defined in a master `llm-md` file, allowing users to add, remove, or reorder steps dynamically.
