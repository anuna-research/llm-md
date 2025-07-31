### **Project: `agent` Subcommand with MCTS Planner**

**High-Level Vision:**
Implement an `agent` subcommand in `llm-md`. The agent will use **Monte Carlo Tree Search (MCTS)** to find the optimal sequence of actions to achieve a user-defined goal. The agent's state, actions, and the MCTS search tree itself will be managed through `llm-md`'s native syntax and execution model, providing unparalleled transparency and debuggability. Safety will be ensured through `git worktree` sandboxing for action simulation and execution.

---

### **Phase 1: Foundational Scaffolding**

**Goal:** Establish the `agent` subcommand, MCTS data structures, and the main agent loop.

1.  **File: `src/cli.rkt`**
    *   Add the `agent` subcommand.
    *   Define CLI flags:
        *   `--input-file` (or positional): The agent definition file.
        *   `--mcts-iterations <N>`: Number of MCTS simulations per step (default: `100`).
        *   `--mcts-rollout-depth <D>`: Maximum steps in a simulation (default: `5`).
        *   `--cost-penalty <λ>`: Lambda for cost in the UCT formula (default: `0.1`).
        *   `--max-cost <USD>`: Overall budget for the agent run.
    *   The command handler will call `(run-agent-with-mcts ...)`.

2.  **New File: `src/interpreter/mcts-planner.rkt`**
    *   **Define Core MCTS Structs:**
        ```rkt
        (struct mcts-node (state parent children action visits total-reward total-cost) #:mutable #:transparent)
        ;; state: A hash representing the world state (e.g., git commit hash, file manifest).
        ;; action: The llm-md AST node for the command that leads to this state.
        ```
    *   **Define the Main Planner Entry Point:**
        ```rkt
        (define (run-agent-with-mcts agent-definition-file #:mcts-iterations N ...)
          ; 1. Initialize the root node from the current project state (initial git commit).
          ; 2. Start the main agent loop.
          (let loop ([root-node ...])
            ; a. Run MCTS search from the current root node.
            (define best-action (mcts-search root-node N))
            ; b. Execute the best action for real.
            (define observation (execute-real-action best-action))
            ; c. Update the world state (new git commit) and set the new root node.
            (define new-root-node ...)
            (loop new-root-node)))
        ```
    *   **Implement `(mcts-search root-node iterations)`:**
        ```rkt
        (define (mcts-search root-node iterations)
          (for ([i (in-range iterations)])
            (define leaf (selection root-node))
            (define expanded-node (expansion leaf))
            (define reward (simulation expanded-node))
            (back-propagation expanded-node reward))
          (find-best-action root-node))
        ```
    *   **Implement Stubs:** Create empty function definitions for `selection`, `expansion`, `simulation`, `back-propagation`, and `find-best-action`.

3.  **Define Agent Configuration (`example-agent.md`)**
    *   The user's entry point file.
    ```llm-md
    ### context >>>
    goal = "Write and commit a README.md file for this project, explaining its purpose."
    
    # The llm-md file used by the simulation phase to score a state.
    critic_file = "critic.md" 
    
    # The llm-md file used by the expansion phase to generate next actions.
    expansion_policy_file = "expand.md"

    # The llm used for planning (critic and expansion).
    planner_llm_model = "urn:llm:anthropic:claude-3-haiku-20240307" 
    ```

---

### **Phase 2: Selection & Expansion**

**Goal:** Implement the tree traversal and discovery of new actions.

1.  **File: `src/interpreter/mcts-planner.rkt`**
    *   **Implement `(selection root-node)`:**
        1.  Start at `root-node`.
        2.  In a loop, move to the child `C` that maximizes the **UCT formula**:
            `Q/visits + c * sqrt(log(parent.visits) / visits)`
            where `Q = total-reward - (λ * total-cost)`.
        3.  Stop when a node has untried actions or is a terminal node. Return this "leaf" node.
    *   **Implement `(expansion leaf-node)`:**
        1.  If `leaf-node` has untried actions (discovered previously but not yet explored), pick one, create a new child node for it, and return that child.
        2.  If all known actions are tried, it's time to generate new ones:
            *   **In-Process Evaluation:** Call `(process-llm-md-ast ...)` on the `expansion_policy_file`. Pass the current `state` as an input variable.
            *   **Expansion Prompt (`expand.md`):** This file's prompt will be: *"Given the current project state, list 3-5 diverse and plausible `llm-md` commands to take next."*
            *   **AST Parsing:** Parse the LLM's response using `(parse-user-message-content ...)` to get a list of command ASTs.
            *   Add these new, untried actions to the `leaf-node`.
            *   Pick the first new action, create a child node for it, and return the new child.

---

### **Phase 3: Simulation with "Dry-Run" Evaluation**

**Goal:** Implement the cheap, sandboxed rollouts to estimate the value of new actions.

1.  **Modify `src/cli.rkt` and `process-llm-md-ast`:**
    *   Add a `--dry-run` flag to the `evaluate` command.
    *   Modify `process-llm-md-ast` and `send-prompt` to accept a `#:dry-run?` boolean keyword argument.
    *   If `#:dry-run?` is `#t`, `send-prompt` must **not** make a real API call. Instead, it should:
        1.  Estimate token counts for the prompt.
        2.  Use a cheap, local calculation or a fast LLM call to guess the output token count.
        3.  Return a "mock" response: `(llm-response "mocked-llm-output" (hash 'input_tokens ... 'output_tokens ...) calculated-cost)`.

2.  **File: `src/interpreter/agent-tools.rkt` (New)**
    *   This module will contain the implementation of agent tools.
    *   Define `(execute-agent-command command-ast #:dry-run? ...)`
    *   **`--dry-eval` Logic:** The `interpret-evaluate-command` function, when called with `#:dry-run? #t`, will propagate this flag down to its own call to `process-llm-md-ast`. This ensures the entire simulation chain avoids real LLM calls.
    *   File system tools (`write_file`, etc.) in dry-run mode should update a *hypothetical* file manifest in memory instead of touching the disk.

3.  **File: `src/interpreter/mcts-planner.rkt`**
    *   **Implement `(simulation expanded-node)`:**
        1.  Get the state from `expanded-node`.
        2.  **Greedy Rollout:** In a loop up to `rollout-depth`:
            *   Choose the next action (can be random, or a quick LLM policy call).
            *   Execute the action using `(execute-agent-command action #:dry-run? #t)`.
            *   Update the in-memory, hypothetical state for the next step of the rollout.
        3.  **Critic Evaluation:** After the rollout, call `process-llm-md-ast` on the `critic_file`, passing the final hypothetical state. This call is also a **`--dry-run`**, using the cheap planner model.
        4.  **Critic Prompt (`critic.md`):** *"Given the overall goal and this final state, return a single JSON object `{"reward": <float>}` where the reward is between 0.0 (no progress) and 1.0 (goal complete)."*
        5.  Parse the JSON to get the numeric reward and return it.

---

### **Phase 4: Back-Propagation and Real Action Execution**

**Goal:** Update the tree with simulation results and execute the final, chosen action.

1.  **File: `src/interpreter/mcts-planner.rkt`**
    *   **Implement `(back-propagation node reward)`:**
        1.  In a loop from `node` up to the `root-node` (via `node-parent`):
            *   Increment `node.visits`.
            *   Add `reward` to `node.total-reward`.
            *   Add the cost of the rollout to `node.total-cost`.
    *   **Implement `(find-best-action root-node)`:**
        1.  Iterate through the direct children of the `root-node`.
        2.  Select the child with the highest visit count (or highest average reward, this is a design choice).
        3.  Return the `action` associated with this best child.

2.  **File: `src/interpreter/agent-tools.rkt`**
    *   **Implement `(execute-real-action action)` with `git worktrees`:**
        1.  Create a new worktree: `git worktree add -b <action-branch> ./agent-work/<action-branch>`.
        2.  Execute the `action` using `(execute-agent-command action #:dry-run? #f)`. Crucially, all file system operations must be sandboxed to the worktree's directory.
        3.  **On Success:**
            *   Commit the changes within the worktree.
            *   Merge the worktree branch into the main branch.
            *   Return the new commit hash as the next state.
        4.  **On Failure:**
            *   Log the error.
            *   The main branch remains untouched. The state does not advance.
        5.  **Cleanup:** In both cases, run `git worktree remove --force ...` to clean up.

This detailed plan provides a clear path to building a sophisticated, MCTS-driven agent. By separating concerns (planner, tools, CLI) and leveraging `llm-md`'s own syntax for dry-runs and real execution, the resulting system will be powerful, transparent, and robust.
