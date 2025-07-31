Below is a practical, step-by-step walkthrough of how an llm-md-based agent can run Monte-Carlo Tree Search (MCTS).  The outline sticks to the classic four phases—Selection, Expansion, Simulation, Back-propagation—but maps every phase to concrete llm-md constructs and runtime calls.

───────────────────────────────────────────────
0.  Setup  (create the “game”)
───────────────────────────────────────────────
Goal            – e.g. *“Write & commit a README for this repo.”*  
State           – JSON object that fully describes the world from the
                  agent’s perspective (files, memory, budget left, etc.).  
Legal actions   – For each state, enumerate **Action nodes**:
                  A1 = “search web”, A2 = “generate draft”, A3 = “ask user”, …  
Reward          – Numeric score returned by a **critic** llm-md file that
                  grades success (higher is better, cost is negative).  

Implementation notes
• Represent a **TreeNode** as a Racket struct:
  (node state parent children visits total-reward prior-cost)  
• Keep the root node in an in-memory table keyed by run-id so you can
  resume after process restarts.

───────────────────────────────────────────────
1.  Selection  (walk the tree using UCT)
───────────────────────────────────────────────
for depth = 0 …  
    pick child C that maximises

             UCT =  Q/visits  +  c * √( ln(parent.visits) / child.visits )

    where Q = (total-reward – λ · total-cost)   ; λ is cost penalty

    stop when (a) node is not fully expanded OR
               (b) depth = MAX_DEPTH OR
               (c) budget exhausted

llm-md hook
• Each edge corresponds to an {{ evaluate … --dry-eval }} call whose
  prompt is stored but **not executed for real** during Selection—cheap!

───────────────────────────────────────────────
2.  Expansion  (add one unexplored child)
───────────────────────────────────────────────
if node has untried actions:
    create new child with that action
    initialise visits = 0, total-reward = 0

Edge payload
• Save a tiny llm-md file representing the candidate action, e.g.

  ```llm-md
  ### agent action_draft >>>
  Produce a README.md draft for {{ @project_name }} …
  ```

───────────────────────────────────────────────
3.  Simulation / Roll-out  (play to the end cheaply)
───────────────────────────────────────────────
simulate_state = deepcopy(state_at_child)

for step = 1 … ROLLOUT_LIMIT
    choose random legal action  (or an LLM-suggested policy)
    run it with {{ evaluate action.md --dry-eval }} to get *predicted*
    next_state and incremental cost

    if goal satisfied OR predicted cost > remaining budget:
        break

After the limited horizon, score the terminal simulate_state with

    {{ evaluate critic.md --vars {state = simulate_state} --dry-eval }}

The critic returns a scalar reward ∈ [0,1].  
Total reward = reward – cost_penalty.

───────────────────────────────────────────────
4.  Back-propagation
───────────────────────────────────────────────
while node ≠ NULL:
    node.visits       += 1
    node.total_reward += Total reward from rollout
    node.total_cost   += cost_in_rollout
    node              = node.parent

───────────────────────────────────────────────
5.  Loop control & stopping criteria
───────────────────────────────────────────────
stop when one of:
• iterations ≥ N            (e.g. 1 000)  
• wall-clock ≥ T seconds    (any-time property)  
• spent_cost ≥ planning_budget

───────────────────────────────────────────────
6.  Action execution
───────────────────────────────────────────────
best_child = argmax(root.children, Q/visits)
real_cost  = {{ evaluate best_child.action --budget remaining_budget }}

Update root = best_child.next_state, repeat MCTS if more goals remain.

───────────────────────────────────────────────
Optional refinements in llm-md context
───────────────────────────────────────────────
• **Parallel rollouts** – run Simulation phase with `async-channel`
  to exploit CPU cores (`--mc-parallel`).  
• **Progressive widening** – cap number of children by visits^(α).  
• **Prior policy** – seed Q with a value estimated by quick
  temperature-1 LLM call so the tree is less “flat” at start.  
• **Transposition table** – hash state → node so different branches
  share value estimates (good for workflows with converging states).  
• **Trace-ability** – each real or dry {{ evaluate }} already logs to
  run-id; `llm-md trace` visualises the evolved search tree.

───────────────────────────────────────────────
Mini-pseudocode tying it together
───────────────────────────────────────────────
(define (mcts root)
  (for ([i (in-range N)])
    (define leaf (selection root))
    (define child (expand leaf))
    (define reward (simulate child))
    (backpropagate child reward))
  (argmax (node-children root)
          (λ (c) (/ (node-total_reward c)
                    (node-visits c)))))

───────────────────────────────────────────────
Why this fits llm-md neatly
───────────────────────────────────────────────
1. **simulate** phase uses `--dry-eval`, so tokens are *estimated* not spent.  
2. Each action is just another llm-md snippet that can call external
   tools, remember variables, or spawn deeper {{ evaluate }} calls.  
3. The budget penalty is handled by the same cost governor already used
   for nested evaluation.  
4. Traces, variable scoping, and memory persist across iterations
   automatically via the framework’s Environment structs.

That’s the full lifecycle of an llm-md agent running Monte-Carlo Tree Search: select promising actions with UCT, cheaply simulate consequences via dry-run evaluate calls, propagate value, then commit real provider tokens only on the statistically best path.
