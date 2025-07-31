### **LLM-MD Agent Framework – Architecture Specification**

**Version** 1.2       **Status** DRAFT
**Date**  2024-05-28
**Authors** Anuna Research + Community Contributors

This document specifies the v1.2 agent architecture, evolving from the initial v1.1 draft. It promotes the agent's cognitive loop from a hardcoded Racket function to a first-class, user-configurable `think.md` file. This leverages the existing `agent-chain` interpreter, enhances modularity, and introduces a clear path for agents to achieve meta-cognition by modifying their own logic files.

### 1. Objectives

-   **Modularise** the classical agent cognitive cycle (e.g., Sense-Propose-Evaluate-Select-Act-Learn).
-   **Represent** every stage *and the cognitive workflow itself* as standard `llm-md` files, allowing users to read, edit, and version-control the agent’s reasoning strategies.
-   **Persist** conversation history by *appending* to these files, transforming them into transparent, auditable logs.
-   **Reuse** the existing parsing, evaluation, and **`agent-chain` machinery** with minimal modifications.
-   **Provide** a clean plug-in surface where each step adheres to a simple, consistent contract.

### 2. High-level Architecture

The system's core logic is deferred to a new `think.md` file, which defines the agent's cognitive cycle as an agent chain. The orchestrator's role is simplified to managing the overall iteration loop and invoking the existing `llm-md` interpreter, which in turn executes the `think.md` pipeline.

```
            ┌────────────────────────────────────────┐
            │     User (CLI: llm-md agent …)         │
            └──────────────────┬─────────────────────┘
                               │
                               ▼
                  ┌──────────────────────────┐
                  │ Agent-Loop Orchestrator  │  (agent-loop.rkt)
                  └──────┬───────────────────┘
                         │ (manages loop state & iteration scope)
                         ▼
        ┌──────────────────────────────────┐        ┌──────────────────────────┐
        │   Shared Racket Environment      │        │  LLM-MD Interpreter Core │
        │        (loop-env)                │        │  (agent-chain.rkt etc.)  │
        └──────────────────────────────────┘        └────────────┬─────────────┘
                                                                 │ (executes)
          (Each step is an agent referenced by ↓ )               ▼
  sense.md  propose.md  evaluate.md …             ┌──────────────────────────┐
  ────────────────────────────────────            │        think.md          │
  ↑        ↑        ↑        ↑        ↑            │ (e.g., sense >>> propose │
  │append  │append  │append  │append  │append       │ >>> evaluate.fan_out …)  │
  │        │        │        │        │             └──────────────────────────┘
  └────────┴────────┴────────┴────────┴────────────────────────────────────────┘
   (Each file is appended to & evaluated during its step in the think pipeline)
```

### 3. File & Directory Conventions

An agent is defined by a directory containing its logic files and the new `think.md` workflow definition.

**Standard Agent Directory Structure:**
```
my-agent/
├─ think.md         # Defines the cognitive cycle using agent-chain syntax
├─ sense.md         # Agent that produces @state_summary
├─ propose.md       # Agent that produces @candidates
├─ evaluate.md      # Agent that scores a SINGLE candidate
├─ select.md        # Agent that produces @selected_action
├─ learn.md         # Agent that produces @learning_notes
└─ README.md        # Free-form documentation (ignored)
```

**`think.md` Example:**
This file is the heart of the agent, defining its cognitive cycle using the existing `agent-chain` syntax.

```llm-md
### context >>>
# This file defines the agent's main cognitive loop.
# It chains together the different step agents.

# Define aliases for our step files, which are themselves agents.
[[agents]]
name = "sense"
urn = "file:./sense.md"

[[agents]]
name = "propose"
urn = "file:./propose.md"

[[agents]]
name = "evaluate_one"
urn = "file:./evaluate.md"

[[agents]]
name = "select"
urn = "file:./select.md"

[[agents]]
name = "learn"
urn = "file:./learn.md"

### think >>>

# The agent's thought process, executed as an agent chain.
sense >>> propose >>> evaluate_one.fan_out >>> select >>> learn
```

**Data Contract:** Each step consumes variables from the environment and writes its primary output to a conventionally-named variable. The `evaluate` step is simplified to operate on a single item, with the `fan_out` operator in `think.md` handling parallelization.

| Step | Reads from `iteration_env` | Writes to `iteration_env` | Description |
|---|---|---|---|
| `sense` | `@problem_description`, `@iteration_current`, `@global_state` | `@state_summary` | Summarizes the current situation. |
| `propose` | `@state_summary` | `@candidates` | Generates a Racket list of action strings. |
| `evaluate` | `@state_summary`, `@item` (from `fan_out` over `@candidates`) | `@scored_item` | Scores a single candidate, producing `(list score candidate)`. |
| `select` | The list of all `@scored_item` from the fan-out | `@selected_action` | Chooses the single best action string from the collected scores. |
| `act`* | `@selected_action` | `@action_result` | **Orchestrator-run** tool/shell command. Result includes stdout, stderr, and exit code. |
| `learn` | All vars from the iteration | `@learning_notes`, `@global_state` (optional update) | Reflects on the outcome to update long-term state. |

*`act` is not an `llm-md` file in v1.2. It is a direct action performed by the orchestrator.

### 4. Agent-Loop Orchestrator (`agent-loop.rkt`)

The orchestrator is a simple loop manager. It handles iteration state, invokes the `agent-chain` interpreter on `think.md`, and performs the final `act` step.

```racket
(define (run-agent-loop agent-dir
                        #:iterations [n 10]
                        #:problem    [problem ""]
                        ...)
  ;; The long-term state of the agent, persists across iterations.
  (define loop-env (make-environment))
  (define-variable! "problem_description" problem loop-env)
  (define-variable! "global_state" (make-hash) loop-env) ; For learnings

  (define think-file (build-path agent-dir "think.md"))
  (unless (file-exists? think-file)
    (raise-user-error 'run-agent-loop "Agent is missing required think.md file."))

  (for ([i (in-range n)])
    ;; --- Iteration Scoping ---
    ;; Create a new, temporary environment for this loop iteration.
    ;; It inherits from `loop-env`, allowing it to read global state.
    (define iteration-env (make-environment loop-env))
    (define-variable! "iteration_current" (add1 i) iteration-env)

    ;; --- Execute the Cognitive Cycle ---
    ;; The core logic is deferred to the agent-chain interpreter.
    (execute-think-pipeline think-file iteration-env)

    ;; --- Perform the Action ---
    ;; The 'act' step is special-cased in the orchestrator for v1.2
    (perform-act! iteration-env #:dry-run? dry-run?)

    ;; --- Learn and Persist State ---
    ;; The `learn` step (part of the pipeline) can update `global_state`
    ;; because `iteration-env` has a lexical link to `loop-env`.
    (when (lookup-variable/default "agent_should_stop" iteration-env #f)
      (break))))
```

**State Promotion:** The `learn.md` agent can promote knowledge from the temporary `iteration-env` to the persistent `loop-env` by modifying variables defined in the parent scope (e.g., `@global_state`). This is a clean, standard pattern for managing short-term vs. long-term memory.

### 5. CLI Integration (`cli.rkt`)

(CLI specification remains the same as v1.1, as it is compatible with this refined architecture.)

### 6. Extensibility and Tool Use

The refined architecture makes workflow extensibility a primary feature via `think.md`.

-   **Workflow Strategy:** Users can define completely custom workflows by editing `think.md`. Examples:
    *   **Reflective Loop:** `sense >>> propose >>> critique >>> refine_proposal >>> select >>> ...`
    *   **Simple Tool Use:** `sense >>> select_tool >>> format_input >>> fails, the orchestrator catches the exception, logs the error to the specific step's `.md` file, and can terminate the loop cleanly or invoke a special `handle_error.md` agent.

### 8. Security Notes

The execution of arbitrary code and the ability for self-modification present significant security risks. The framework must provide robust safeguards.

-   **`--approve-commands`:** An interactive mode that prints each command (shell or file modification) and requires explicit user approval (`y/N`) before execution. **This should be the recommended default for any untrusted or self-modifying agent.**
-   **`--dry-run`:** A simulation mode that prevents all execution and file modification.
-   **Sandboxing:**
    -   All `act` step operations, especially file I/O, **must** be sandboxed to the agent's own directory.
    -   Future versions will support containerization (e.g., Docker) for shell commands.
-   **Version Control:** The agent's directory **must** be a `git` repository. This provides an essential safety net. The orchestrator can be configured to automatically `git commit` after successful self-modifications, creating a clear history of the agent's evolution.

### 9. Self-Modification and Meta-Cognition

A key feature of this architecture is enabling agents that can learn and adapt their own strategies and capabilities by reading and writing the `.md` files that define their behavior.

-   **The Mechanism:** Self-modification is a natural outcome of the architecture. The `learn.md` agent can reason about its own performance and, as its action, generate a structured command to modify one of its own files (e.g., `(hash 'tool "file_rewrite" 'path "./propose.md" 'new_content "...")`). The `act` step then safely executes this change.
-   **The Spectrum of Autonomy:**
    1.  **Strategy Tuning:** Rewriting prompts in `propose.md` or other steps.
    2.  **Meta-Cognition:** Rewriting `think.md` to change the cognitive cycle itself.
    3.  **Capability Expansion:** Writing a new file, `new_skill.md`, and integrating it into the `think.md` workflow.

### 10. Roadmap

| Version | Key Features | Status |
|---|---|---|
| **v1.2**| **Foundational Release:** `think.md` for dynamic workflows, iteration scoping, `fan_out`, basic `act` step dispatching structured commands. | **This Doc**|
| v1.3 | **Security Hardening:** Implement `--approve-commands` and a robust Docker/chroot sandbox for the `act` step, especially for file I/O. | Planned |
| v1.4 | **Structured Tooling:** Formalize the `act` step as a tool dispatcher. Implement `file_read`, `file_write`, and `shell` as the first built-in tools. | Planned |
| v1.5 | **State & Memory:** Introduce an API for the `learn` step to interface with persistent storage (SQLite, vector DBs) for `@global_state`. | Planned |
| v1.6 | **Meta-Cognition:** The `learn` agent gains the ability to use the `file_` tools to rewrite its own `.md` files. Auto-committing changes to git. | Planned |
| v2.0 | **Autonomous Capability Expansion:** The agent can write, register, and integrate entirely new tool agents into its `think.md` file. | Vision |

---
