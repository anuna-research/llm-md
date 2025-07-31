────────────────────────────────────────────────────────
Implementation Plan – “agent” sub-command with MCTS planner
────────────────────────────────────────────────────────

The plan merges your original sketch with the tightened review.  It is laid out as incremental, merge-friendly PR steps.  Every numbered task compiles on its own and all existing unit-tests must keep passing.

Legend  
 ── [NEW]  brand-new file/module  
 ── [MOD]  edit existing file  
 ── [UNI]  add/extend unit-tests  

════════════════════════════════
PHASE 0 Ground-work (1 PR)
════════════════════════════════
0-1 [MOD] src/logging.rkt  
     • expose (colored-text …) via provide so new modules can reuse it.

0-2 [MOD] src/interpreter/utils.rkt  
     • add parameter current-dry-run? default #f  
     • wrap send-prompt / file IO helpers to respect dry-run flag (cheap mock LLM + virtual FS hash, but **no functional change yet**).

0-3 [UNI] quick tests: sending prompt with current-dry-run? #t returns mock.

════════════════════════════════
PHASE 1 CLI wiring (1 PR)
════════════════════════════════
1-1 [MOD] src/cli.rkt  
     • extend manual argument parser:  
       --mcts-iterations N (default 100)  
       --mcts-rollout-depth D (default 5)  
       --cost-penalty λ      (default 0.1)  
       --max-cost USD        (optional)  
       new sub-command  agent

1-2 [MOD] inside big `case` dispatch add branch  
       [(agent) (run-agent-with-mcts …) …]  
     mimic ‘evaluate’ branch: allow -o, piping, --no-append.

1-3 [UNI] command-line parsing tests: ensure flags parsed; provider/model flags still work.

════════════════════════════════
PHASE 2 Execution helpers (2 PRs)
════════════════════════════════
2-A  Virtual state + dry-run
----------------------------
2A-1 [NEW] src/interpreter/mcts-state.rkt  
       (struct world (commit fs env) #:transparent)

2A-2 [MOD] src/interpreter/utils.rkt  
       • add virtual-filesystem helpers:  
         (vfs-read path fs)  (vfs-write path content fs)  
         they fall back to real disk if fs #f.  
       • file-reading/writing utilities call these when current-dry-run? #t.

2-B  agent-tools
----------------
2B-1 [NEW] src/interpreter/agent-tools.rkt  
       public API  
         execute-agent-command   ast #:dry-run? bool world → values new-world reward cost  
         execute-real-action     ast world → values new-world observation  
       Implementation steps  
       a) when dry-run:  
          – use evaluate-llm-md with #:dry-run? #t (via parameter)  
          – update virtual fs and env in world  
          – cost = 0.00001  
       b) when real:  
          – create git worktree at ./.llm-md-work/<branch>  
          – parameterize current-root-directory to that folder  
          – call evaluate-llm-md (dry-run? #f)  
          – commit, merge, cleanup  
          – compute token cost using pricing helpers.  
       c) return ‘observation’ stub (later fed to critic).

2B-2 [UNI] mock ast that writes a file; verify vfs updated in dry mode and real file unchanged.

════════════════════════════════
PHASE 3 Core planner (3 PRs)
════════════════════════════════
3-1 [NEW] src/interpreter/mcts-planner.rkt  

   struct mcts-node (state parent children action visits total-reward total-cost) #:mutable

   Export (run-agent-with-mcts agent-path …) which:

     • loads example-agent.md (context)  
     • builds initial world from current git HEAD  
     • REPL loop  
         search → best-action → execute → update root → stop when critic ≥0.95  OR cost budget reached

   Implement sub-functions:

     selection, expansion, simulation, back-propagation, find-best-action

   Use λ   from CLI in UCB formula  
       U = (Q/visits) + sqrt(2*ln(parent.visits)/visits) − λ·(total-cost/visits)

3-2 Simulation details  
     • rollout depth from flag  
     • greedy: always first expand suggestion  
     • (simulation node) uses execute-agent-command #:dry-run? #t  
     • critic: process-llm-md-ast on critic_file with world, dry-run  
       expects JSON { "reward": 0-1 }

3-3 [UNI] deterministic unit-tests with stub expand/critic md returning predefined actions / rewards; assert best-action chosen.

════════════════════════════════
PHASE 4 Interpreter dry-run plumbing (1-2 PRs)
════════════════════════════════
4-1 [MOD] evaluate-llm-md, commands.rkt, patch.rkt, etc.  
     propagate keyword #:dry-run? downwards; where not practical just guard call-sites inside agent-tools.

4-2 [UNI] ensure normal CLI ‘evaluate’ path still touches real FS even if current-dry-run? parameter manipulated externally.

════════════════════════════════
PHASE 5 Git work-tree sandbox (1 PR)
════════════════════════════════
5-1 [MOD] agent-tools.rkt execute-real-action  
     • refuse to run if `git status --porcelain` not clean.  
     • ensure .llm-md-work is added to .gitignore (append if needed).  
     • on execution failure restore branch untouched.

5-2 [UNI] integration test creates temp repo, adds file, run action that edits README, assert commit exists on main after merge.

════════════════════════════════
PHASE 6 Documentation & samples
════════════════════════════════
6-1 [MOD] README.md  
     • new section “Autonomous Agent mode” with usage examples, safety notes.

6-2 [NEW] examples/agent/example-agent.md  
     minimal goal, critic.md, expand.md

════════════════════════════════
PHASE 7 Polish & CI
════════════════════════════════
7-1 Add `agent` job to CI matrix: run in dry-run mode with test-provider so it costs ~0.

7-2 Performance guard: planner defaults restrict iterations when CI env var CI=true.

════════════════════════════════
EXPECTED TOUCH COUNT
════════════════════════════════
• new files: 4-5 (≈ 800 LOC)  
• modified lines: < 400 spread over utils, cli, interpreter, tests.  
Existing public API unchanged except new CLI flags.

Done!
