────────────────────────────────────────────────────────
Full Implementation Plan  
“agent” sub-command  +  MCTS planner  +  Racket-sandbox jail
────────────────────────────────────────────────────────

This is the **single consolidated roadmap**.  Follow the phases in order; every phase compiles & keeps all current unit-tests green.

════════════════════════════════
PHASE 0 Ground-work (1 PR)
════════════════════════════════
0-1 [MOD] src/logging.rkt  
     • export `colored-text`

0-2 [MOD] src/interpreter/utils.rkt  
     • new parameter `current-dry-run?` (default #f)  
     • virtual-FS helpers `vfs-read / vfs-write` that fall back to real disk when fs is #f.

0-3 [UNI] tests: send-prompt with `current-dry-run? #t` returns cheap mock.

════════════════════════════════
PHASE 1 CLI wiring (1 PR)
════════════════════════════════
1-1 [MOD] src/cli.rkt  
     • argument-parser: add flags  
        --mcts-iterations, --mcts-rollout-depth, --cost-penalty, --max-cost  
     • new sub-command `agent` → calls `(run-agent-with-mcts …)`

1-2 [UNI] parser tests for all new flags.

════════════════════════════════
PHASE 2 Execution helpers & sandbox
════════════════════════════════
2-A Virtual-state
-----------------
2A-1 [NEW] src/interpreter/mcts-state.rkt  
     ```
     (struct world (commit fs env) #:transparent)
     (define (world-root-path w) …) ; helper
     ```

2-B agent-tools
----------------
2B-1 [NEW] src/interpreter/agent-tools.rkt  
     Public API  
       • `execute-agent-command ast #:dry-run? bool world → values new-world reward cost`  
       • `execute-real-action ast world → values new-world obs`  

     Implementation  
       a) DRY-RUN  
          – parameterize `[current-dry-run? #t]`  
          – call evaluate-llm-md  (no disk I/O)  
          – update `fs` (virtual) & `env`, cost≈0  
       b) REAL  
          – create git work-tree `.llm-md-work/<branch>`  
          – parameterize `[current-root-directory work-tree]`  
          – wrap evaluate-llm-md in **sandbox**  
              ```racket
              (require racket/sandbox)
              (define evaluator
                (make-evaluator
                  '(begin (require llm-md/interpreter/evaluation))
                  #:allow-read  (list work-tree)
                  #:allow-for-load (list work-tree)
                  #:allow-for-require '(llm-md)
                  #:sandbox-memory-limit 200     ; MB
                  #:sandbox-eval-limits '(10 50) ; sec / MB per expr
                  #:sandbox-security-guard (make-provider-guard work-tree)))
              (define-values (result new-env)
                (parameterize ([sandbox-output 'string]
                               [sandbox-error-output 'string])
                  (evaluator `(evaluate-llm-md ,ast ,env)))
              ```
          – commit, merge, cleanup; compute cost via token pricing.

       c) helper `(make-provider-guard root-dir)`  
          – security-guard that allows file-access only inside root-dir and network only to whitelisted LLM endpoints.

2B-2 [UNI]  
       • dry-run: write_file action updates virtual fs only.  
       • real-run: malicious `{{$ system "rm -rf /" }}` raises sandbox exception not executed.

════════════════════════════════
PHASE 3 Core MCTS planner (3 PRs)
════════════════════════════════
3-1 [NEW] src/interpreter/mcts-planner.rkt  
     – `run-agent-with-mcts` and UCB1 search (λ cost penalty).  
     – uses agent-tools functions.

3-2 Simulation uses dry-run; critic uses dry-run call to `process-llm-md-ast`.

3-3 [UNI] stub expand/critic to ensure planner chooses optimal path.

════════════════════════════════
PHASE 4 Interpreter dry-run plumbing (1 PR)
════════════════════════════════
4-1 [MOD] evaluate-llm-md, patch.rkt, commands.rkt  
     – thread keyword `#:dry-run?` (default #f)  
     – if true: `send-prompt` returns mock; `vfs-read/write`.

4-2 [UNI] normal evaluate still touches disk; dry-run doesn’t.

════════════════════════════════
PHASE 5 Git work-tree sandbox (1 PR)
════════════════════════════════
5-1 [MOD] agent-tools execute-real-action  
     – refuse dirty repo, ensure `.llm-md-work/` added to `.gitignore`.

5-2 [UNI] integration: temp repo, new README commit after agent run.

════════════════════════════════
PHASE 6 Docs & samples (1 PR)
════════════════════════════════
6-1 [MOD] README.md – add “Autonomous Agent” section, sandbox notes.  
6-2 [NEW] examples/agent/{example-agent.md, critic.md, expand.md}

════════════════════════════════
PHASE 7 CI & polish (1 PR)
════════════════════════════════
7-1 Add “agent-dry” job to CI running with test-provider.  
7-2 If `CI=true` limit iterations to 10.

════════════════════════════════
SANDBOX SETTINGS CHEAT-SHEET
════════════════════════════════
• `#:allow-read` / `#:allow-for-load` → work-tree path only  
• `sandbox-memory-limit` → 200 MB  
• `sandbox-eval-limits` → (10 sec, 50 MB) per evaluation  
• custom `sandbox-security-guard`  
    - filesystem: delegate to default guard but allow only root-dir  
    - network: allow host in --provider endpoint list; deny others.

════════════════════════════════
BENEFITS / TRADE-OFFS
════════════════════════════════
+ Defence-in-depth: generated code can’t escape work-tree nor touch OS.  
+ Deterministic resource ceilings protect your CI.  
– Slight overhead: each real action spins a sandbox evaluator.  
– Need to maintain host allow-list when you add new LLM providers.

Total new LOC ≈ 1 000, edited LOC < 500.  
All existing commands & API remain unchanged; “agent” is a pure additive feature with opt-in sandbox.
