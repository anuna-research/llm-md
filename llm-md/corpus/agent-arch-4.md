### **LLM-MD Agent Framework – Architecture Specification**

**Version** 1.2 (Refined)    **Status** DRAFT
**Date**  2024-05-28
**Authors** Anuna Research + Community Contributors

This document refines the v1.1 specification, promoting the agent loop from a hardcoded orchestrator function to a first-class, configurable `pipeline.llm-md` file. This change leverages the existing `agent-chain.rkt` interpreter, enhancing modularity and consistency with the core `llm-md` design philosophy.

### 1. Objectives

(Objectives remain the same, as they are excellent.)

-   **Modularise** the classical agent cognitive cycle (Sense-Propose-Evaluate-Select-Act-Learn).
-   **Represent** every stage and the *workflow itself* as standard `llm-md` files, allowing users to read, edit, and version-control the agent’s reasoning strategies.
-   **Persist** conversation history by *appending* to these files, transforming them into transparent, auditable logs.
-   **Reuse** the existing parsing, evaluation, and especially the **`agent-chain` machinery** with minimal modifications.
-   **Provide** a clean plug-in surface where each step adheres to a simple, consistent contract.

### 2. High-level Architecture

#### Critique (v1.1)
The original architecture featured a custom `Agent-Loop Orchestrator` that hardcoded the SPESAL sequence. This bypasses the powerful, existing `agent-chain.rkt` interpreter, which already supports sequential and parallel (`fan-out`) execution patterns. The special-cased `execute-evaluation-step` is an abstraction leak.

#### Refinement (v1.2)
The orchestrator's role is simplified. It no longer contains the cognitive loop logic. Instead, it manages the overall iteration and invokes the existing `agent-chain` interpreter on a `pipeline.llm-md` file. This file explicitly defines the agent's workflow, making the entire process more transparent and extensible from day one.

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
                         ▼I
        ┌──────────────────────────────────┐        ┌──────────────────────────┐
        │   Shared Racket Environment      │        │  LLM-MD Interpreter Core │
        │        (loop-env)                │        │  (agent-chain.rkt etc.)  │
        └──────────────────────────────────┘        └────────────┬─────────────┘
                                                                 │ (executes)
          (Each step is an agent referenced by ↓ )               ▼
  sense.md  propose.md  evaluate.md …             ┌──────────────────────────┐
  ────────────────────────────────────            │      pipeline.llm-md     │
  ↑        ↑        ↑        ↑        ↑            │ (e.g., sense >>> propose │
  │append  │append  │append  │append  │append       │ >>> evaluate.fan_out …)  │
  │        │        │        │        │             └──────────────────────────┘
  └────────┴────────┴────────┴────────┴────────────────────────────────────────┘
   (Each file is appended to & evaluated during its step in the pipeline)
```

### 3. File & Directory Conventions

The standard directory is expanded to include the `pipeline.llm-md` file, which is now the heart of the agent's logic.

**Standard Agent Directory Structure:**
```
my-agent/
├─ sense.md         # agent that produces @state_summary
├─ propose.md       # agent that produces @candidates
├─ evaluate.md      # agent that scores a SINGLE candidate
├─ select.md        # agent that produces @selected_action
├─ act.md           # (v1.2+) defines how to execute actions
├─ learn.md         # agent that produces @learning_notes
├─ pipeline.llm-md  # Defines the cognitive cycle using agent-chain syntax
└─ README.md        # free-form documentation (ignored)
```

**`pipeline.llm-md` Example:**
This file defines the cognitive cycle using the existing `agent-chain` syntax.

```llm-md
### context >>>
# This file defines the agent's main cognitive loop.
# It chains together the different step agents.

# Define aliases for our step files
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

### pipeline >>>

# The core SPESAL loop
sense >>> propose >>> evaluate_one.fan_out >>> select >>> learn
```

**Data Contract Refinement:**
The contract is clarified. The `evaluate` step is now simpler, and the orchestrator handles the `act` step.

| Step | Reads from `iteration_env` | Writes to `iteration_env` | Description |
|---|---|---|---|
| `sense` | `@problem_description`, `@iteration_current`, `@global_state` | `@state_summary` | Summarizes the current situation. |
| `propose` | `@state_summary` | `@candidates` | Generates a Racket list of action strings. |
| `evaluate` | `@state_summary`, `@item` (from `fan_out` on `@candidates`) | `@scored_item` | Scores a single candidate. Produces a `(list score candidate)`. |
| `select` | The list of all `@scored_item` from the fan-out | `@selected_action` | Chooses the single best action string from the collected scores. |
| `act`* | `@selected_action` | `@action_result` | **Orchestrator-run** shell command. Result includes stdout, stderr, and exit code. |
| `learn` | All vars from the iteration | `@learning_notes`, `@global_state` (optional update) | Reflects on the outcome to update long-term state. |

*`act` is not an `llm-md` file in v1.2. See Section 6.

### 4. Agent-Loop Orchestrator (`agent-loop.rkt`)

#### Critique (v1.1)
The `run-agent-loop` function was a monolithic, hardcoded implementation of SPESAL, making it difficult to modify the workflow without changing the core Racket code. The `loop-env` was a single, flat environment, risking variable collisions between iterations.

#### Refinement (v1.2)
The orchestrator is now a much simpler and more robust loop manager. Its primary responsibilities are managing iteration state and invoking the `agent-chain` interpreter. It introduces **iteration scoping** for cleaner state management.

```racket
(define (run-agent-loop agent-dir
                        #:iterations [n 10]
                        #:problem    [problem ""]
                        ...)
  ;; The long-term state of the agent
  (define loop-env (make-environment))
  (define-variable! "problem_description" problem loop-env)
  (define-variable! "global_state" (make-hash) loop-env) ; For learnings

  (define pipeline-file (build-path agent-dir "pipeline.llm-md"))
  (unless (file-exists? pipeline-file)
    (raise-user-error 'run-agent-loop "Agent is missing required pipeline.llm-md file."))

  (for ([i (in-range n)])
    ;; --- Iteration Scoping ---
    ;; Create a new, temporary environment for this loop iteration.
    ;; It inherits from the main loop-env.
    (define iteration-env (make-environment loop-env))
    (define-variable! "iteration_current" (add1 i) iteration-env)

    ;; --- Execute the Pipeline ---
    ;; The core logic is now deferred to the existing agent chain interpreter
    ;; which reads and executes pipeline.llm-md.
    (execute-pipeline pipeline-file iteration-env)

    ;; --- Perform the Action ---
    ;; The 'act' step is still special-cased in the orchestrator for v1.2
    (perform-act! iteration-env #:dry-run? dry-run?)

    ;; --- Learn and Persist State ---
    ;; The learn step can update the 'global_state' which lives in the parent 'loop-env'.
    ;; Because of lexical scoping, this change will persist across iterations.
    (execute-learn-step agent-dir iteration-env)

    (when (lookup-variable/default "agent_should_stop" iteration-env #f)
      (break))))
```

**`execute-pipeline` Logic (New):**
1.  Loads `pipeline.llm-md`.
2.  Calls the existing `evaluate-llm-md` and `execute-agent-chain` functions. The `agent-chain` interpreter will handle the `>>>` and `fan_out` operators, executing `sense`, `propose`, `evaluate`, and `select` in the correct sequence and parallelism.
3.  Each step in the pipeline is an agent defined in the `[[agents]]` table of `pipeline.llm-md`, which points to the corresponding `.md` file. The `agent-chain` interpreter will resolve these file-based agents.
4.  The results of each step are automatically passed as input to the next, and all variables are written to the `iteration-env`.

**State Promotion:**
The `learn` step has the crucial role of promoting knowledge from the temporary `iteration-env` to the persistent `loop-env` by modifying variables defined in the parent scope (e.g., `@global_state`). This is a clean, standard pattern in lexically-scoped languages like Racket.

### 5. CLI Integration (`cli.rkt`)

(CLI specification remains largely the same, as it's well-defined and compatible with the refined architecture.)

### 6. Extensibility and Tool Use

#### Critique (v1.1)
Extensibility was listed for the future. The `act` step was an implementation detail of the orchestrator.

#### Refinement (v1.2)
The refined architecture makes workflow extensibility a primary feature of v1.2 via `pipeline.llm-md`.

-   **Workflow Strategy:** Users can define completely custom workflows by editing `pipeline.llm-md`. Examples:
    *   **Reflective Loop:** `sense >>> propose >>> critique >>> refine_proposal >>> select >>> ...`
    *   **Simple Tool Use:** `sense >>> select_tool >>> format_input >>> execute_tool >>> ...`
-   **Parallelism:** The `evaluate` step is no longer a special case. Any step can be parallelized by using the `.fan_out` operator in the pipeline, e.g., `propose >>> evaluate.fan_out`. The `agent-chain` interpreter handles the mechanics.
-   **Tool Use (Formalized):** The `act` step remains an orchestrator-run function for security and simplicity in v1.2. However, we can now formally define the action space.
    *   The `@selected_action` variable can be a structured value (e.g., a Racket hash or JSON string) like `(hash 'tool "shell" 'command "ls -l")` or `(hash 'tool "file_write" 'path "./out.txt" 'content "...")`.
    *   The `perform-act!` function in the orchestrator inspects this structure and dispatches to the correct handler (e.g., `system*`, `with-output-to-file`).
    *   A future `act.md` file could be an agent that generates this structured output, making the tool-use logic itself configurable.

### 7. Error Handling & Observability

(This section is already strong. The refinements below add more detail based on the new architecture.)

-   **Auditability:** The "living log" concept is preserved and enhanced. Because the workflow is defined in `pipeline.llm-md`, the log of that file itself shows how the agent's overall strategy was executed.
-   **`act` Transparency:** Remains the same.
-   **Graceful Failure in Chains:** The `agent-chain` interpreter can be modified to handle errors more gracefully. If a step (e.g., `propose.md`) fails:
    -   The orchestrator can catch the exception.
    -   It can log the error to the specific step's file (`propose.md`).
    -   It can then choose to:
        1.  Terminate the loop (`agent_should_stop = #t`).
        2.  Skip to the `learn` step to reflect on the failure.
        3.  Invoke a special `handle_error.md` agent.

### 8. Security Notes

(This section is excellent and requires no changes. The safeguards are appropriate for the described functionality.)

### 9. Roadmap

#### Critique (v1.1)
The roadmap was solid but conservative. Dynamic pipelines were a future goal.

#### Refinement (v1.2)
The new architecture allows us to pull some powerful features forward.

| Version | Key Features | Status |
|---|---|---|
| **v1.2**| **Refined Release:** `pipeline.llm-md` for dynamic workflows, iteration scoping, `fan_out` for parallel evaluation, `act` step as orchestrator function, basic CLI flags. | **This Doc**|
| v1.3 | **Security Hardening:** Implement `--approve-commands` and a basic Docker/chroot sandbox runner for the `act` step. | Planned |
| v1.4 | **Structured Tooling:** Introduce `act.md` to generate structured tool commands. Orchestrator becomes a dispatcher for registered tools (shell, file I/O, etc.). | Planned |
| v1.5 | **State Plugins & Memory:** Introduce an API for the `learn` step to interface with persistent storage (e.g., SQLite, vector DBs), allowing the `@global_state` to be backed by more robust systems. | Planned |
| v2.0 | **Self-Modifying Pipelines:** The `learn` agent can gain the ability to *rewrite* `pipeline.llm-md`, allowing the agent to adapt its own cognitive process over time. | Vision |

---

### Summary of Benefits from this Refinement

1.  **Increased Consistency:** The agent's control flow is now defined using the same `llm-md` and `agent-chain` mechanics as the rest of the system.
2.  **Greater Flexibility:** Users can create complex, custom, and parallel agent workflows from day one simply by editing a text file (`pipeline.llm-md`), without needing to touch the Racket source code.
3.  **Better State Management:** The introduction of "iteration scope" prevents state leakage between loops and makes the agent's memory (short-term vs. long-term) much more explicit and less error-prone.
4.  **Reduced Code Complexity:** The `agent-loop.rkt` orchestrator becomes much simpler, as it offloads the complex task of sequencing and execution to the already-existing and battle-tested `agent-chain.rkt` interpreter.
