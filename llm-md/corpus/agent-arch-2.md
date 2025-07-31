────────────────────────────────────────────────────────────────
LLM-MD  Agent Framework – Architecture Specification
────────────────────────────────────────────────────────────────
Version 1.1       Status DRAFT  
Date  2025-07-01  
Authors Anuna Research + community contributors  

This document merges the earlier white-board design (single-file
SPESAL loop) with the *living-logs directory* concept proposed on
2024-05-28.  It is the canonical source for implementers of the
new `llm-md agent` sub-command.



════════════════════════════════════════════════════════════════
1 Objectives
════════════════════════════════════════════════════════════════
• Modularise the classical agent cycle (Sense-Propose-Evaluate-
  Select-Act-Learn → “SPESAL”).  
• Represent every stage as a normal LLM-MD file so that users
  can read, edit and version-control the agent’s reasoning.  
• Persist conversation history by *appending* to those files,
  turning them into transparent logs.  
• Reuse the existing parsing / evaluation / agent-chain machinery
  unchanged; only a small “orchestrator” layer is added.  
• Provide a clean plug-in surface: each step is a contract
  “read X vars → write Y var”, nothing else.



════════════════════════════════════════════════════════════════
2 High-level Architecture
════════════════════════════════════════════════════════════════

            ┌────────────────────────────────────────┐
            │     User (CLI: llm-md agent …)         │
            └──────────────────┬─────────────────────┘
                               │
                               ▼
                  ┌──────────────────────────┐
                  │ Agent-Loop Orchestrator  │  agent-loop.rkt
                  └───────────┬──────────────┘
                              │ (mutates)
                              ▼
           ┌──────────────────────────────┐        (executes)
           │   Shared Racket Environment  │◀───────────────────┐
           │        loop-env              │                   │
           └──────────────────────────────┘                   │
          sense.md  propose.md  evaluate.md …                 │
          ────────────────────────────────────                │
          ↑        ↑        ↑        ↑        ↑              │
          │append  │append  │append  │append  │append         │
          │        │        │        │        │               │
          └────────┴────────┴────────┴────────┴───────────────┘
           (Each file is parsed & executed by ↓ )
                  ┌──────────────────────────┐
                  │  LLM-MD Interpreter Core │
                  │  (existing modules)      │
                  └──────────────────────────┘


════════════════════════════════════════════════════════════════
3 File & Directory Conventions
════════════════════════════════════════════════════════════════
An agent is a directory whose *basename* is the agent id.

```
my-agent/
├─ sense.md     ; produces @state
├─ propose.md   ; produces @candidates
├─ evaluate.md  ; produces @scored
├─ select.md    ; produces @choice
├─ learn.md     ; updates internal notes (optional)
└─ README.md    ; free-form docs (ignored by engine)
```

Each file **must** begin with exactly one `### context >>>` block
defining at least a `system` string.  All other content is optional and
can be appended by the orchestrator during runtime.

Variables produced / consumed are fixed:

| step    | reads (implicit)                       | writes |
|---------|----------------------------------------|--------|
| sense   | @problem_description, previous state   | @state |
| propose | @state                                 | @candidates |
| evaluate| @state, @candidates                    | @scored |
| select  | @scored                                | @choice |
| act*    | (orchestrator shell)                   | @act_result |
| learn   | @state, @choice, @act_result           | @learn_notes, maybe @state |

`act` is *not* an LLM-MD file; it is executed by the orchestrator by
running the string returned in `@choice` as a shell command.  (Future
versions may allow an `act.md`).



════════════════════════════════════════════════════════════════
4 Agent-Loop Orchestrator (agent-loop.rkt)
════════════════════════════════════════════════════════════════
```
(define (run-agent-loop dir
                        #:iterations [n 10]
                        #:gamma      [γ 1.0]
                        #:problem    [problem ""])
  (define ast-cache (make-hash))     ; file → pre-parsed AST
  (define loop-env  (make-environment))
  (define-variable! "problem_description" problem loop-env)

  (for ([i (in-range n)])
    (define-variable! "iteration_current" i loop-env)
    (execute-step 'sense   "sense.md")
    (execute-step 'propose "propose.md")
    (execute-step 'evaluate "evaluate.md")
    (execute-step 'select  "select.md")
    (perform-act!)
    (execute-step 'learn   "learn.md")
    (when (lookup-variable/default "agent_should_stop" loop-env #f)
      (break))))
```

`execute-step`:

1.  Loads or parses the `.md` file (cached AST).  
2.  Injects a *new* `### user >>>` message whose body is empty; the step
    file itself is expected to reference `@…` vars.  
3.  Calls `process-llm-md-ast` which returns a conversation struct.  
4.  Extracts *only* the **last** assistant message’s `content`.  
5.  Appends that as a `### assistant >>>` block to the file.  
6.  Stores the content in `loop-env` under the conventional name
    `<step>_output`.

`perform-act!` simply:

```racket
(define cmd (lookup-variable "select_output" loop-env))
(define-values (out err code) (system* "/bin/sh" "-c" cmd))
(define-variable! "act_result" (string-append out err) loop-env)
```

Any uncaught exception inside a step appends an
`### assistant >>> ERROR:` block and sets
`agent_should_stop = #t`.



════════════════════════════════════════════════════════════════
5 CLI Integration
════════════════════════════════════════════════════════════════
```
llm-md agent my-agent-dir
        --iterations 20
        --splice "problem.md"
        --provider anthropic
        --model claude-3-haiku
```

Flags:

--iterations N  Max loop iterations (default 10)  
--splice FILE    Inject file contents into @problem_description  
--override step=file.md (repeatable)  
--dry-run        Do not *act*, only simulate  
--verbose / -d   Pass through to logging system.



════════════════════════════════════════════════════════════════
6 Extensibility Surface
════════════════════════════════════════════════════════════════
• Users replace any `*.md` file with their own prompt & chain.  
• They can import helper logic via `### include path >>>`.  
• The orchestrator honours `parameters = { … }`, therefore each step
  can choose a different model or temperature.  
• Non-LLM logic is allowed by embedding shell or Racket commands in
  `{{ !! … }}` blocks (already supported by interpreter).

Parallel evaluation: If `propose.md` promises a list of N candidates,
`execute-step` for *evaluate* can fan-out into N transient
environments and run them concurrently (future enhancement).

Dynamic pipelines: an advanced user can create `pipeline.md` whose
`### context >>>` lists the sequence `["sense" "propose" …]` – the
orchestrator will follow that list instead of the default order.



════════════════════════════════════════════════════════════════
7 Error Handling & Observability
════════════════════════════════════════════════════════════════
• Every change to a step file is a git-diffable log.  
• All stdout/stderr from `act` is written to `act_result` and therefore
  appears in the next `learn.md` turn.  
• Provider errors are caught, pretty-formatted (`format-provider-error`)
  and logged in the file itself.  
• If a step fails three times consecutively the loop aborts.



════════════════════════════════════════════════════════════════
8 Security Notes
════════════════════════════════════════════════════════════════
Shell execution is powerful; the CLI therefore supports:

--sandbox Run `act` in a chroot / docker wrapper (future).  
--approve-commands Print command and ask `y/N` interactively.  
The default sample agent uses harmless `echo` commands only.



════════════════════════════════════════════════════════════════
9 Road-map
════════════════════════════════════════════════════════════════
v1.1  (this doc) Single-thread orchestrator, manual parallel eval flag  
v1.2 Built-in sandbox runner for `act`  
v1.3 Dynamic pipeline definition (pipeline.md)  
v1.4 State plugins (SQLite, vector-DB)  
v2.0 Graphical log viewer + live editing

────────────────────────────────────────────────────────────────
END OF SPEC
────────────────────────────────────────────────────────────────
