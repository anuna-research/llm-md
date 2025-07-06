# LLM-MD Agent Contracts

[contracts.variables]           registry of variable-contracts
[contracts.agents.<id>]         one agent-contract per agent
[contracts.protocols]           execution-wide policies
[contracts.resources]           misc. housekeeping

Everything else remains ordinary TOML.
The three new contract kinds are defined like this:

protocol-contract
logging : (or/c #f symbol) ; 'info 'debug 'error
scheduler : (or/c #f symbol ; 'round-robin 'priority
prompt-prefix : (or/c #f symbol) ; string inserted in every agent's system prompt
max-iterations : (or/c #f number?)
error-handling: symbol ; 'propagate 'break 'retry 'ignore
retry-limit: (or/c #f number?)
cost-budget: (or/c #f (listof number? symbol) ; (100 USD)
token-budget: (or/c #f number?)
return-variable: symbol
success-condition : any/c
stop-condition : any/c

variable-contract
name           : symbol                       ; table key
type           : 'string | 'number | 'object | 'array | 'boolean
description    : string
scope          : 'shared | 'loop | 'local
auto?          : boolean                      ; auto_managed flag
init           : (or/c any/c #f)
schema         : (or/c #f json-schema?)       ; for 'object / 'array
validation-ex  : (or/c #f string)             ; “length > 10” etc.
example        : any/c

agent-contract
name           : symbol
prompt-prefix  : (or/c #f string)
description    : string
requires       : (listof symbol)              ; read access
provides       : (listof symbol)              ; write access
runs-after     : (listof symbol)              ; execution order hints
actions        : (listof symbol)              ; ('propose 'continue 'break 'return) this should inject system prompt describing actions
constraints    : hash                         ; max_tokens, temp, …
preconditions  : (listof string)              ; NL assertions
postconditions : (listof string)
tools          : (listof string)
max-runtime    : number


──────────────
2.   PARSING & NORMALISATION (HEAD agent, first iteration)
──────────────────────────────────────────────────────────────
Step A – read [contracts.variables]

(for*/hash ([id (in-hash-keys vars-table)])
  (define v (hash-ref vars-table id))
  (variable-contract
     (string->symbol id)
     (string->symbol (hash-ref v "type"))
     (hash-ref v "description")
     (string->symbol (hash-ref v "scope" "shared"))
     (hash-ref/default v "required" #f)
     (hash-ref/default v "auto_managed" #f)
     (hash-ref/default v "schema" #f)
     (hash-ref/default v "validation" #f)
     (hash-ref/default v "example" #f)))
Step B – read [contracts.agents.*] in the same spirit and build
agent-contract structs.

Step C – build three registries and stuff them into the loop
environment L:

(hash-set! L 'var-contracts   <hash(symbol → variable-contract)>)
(hash-set! L 'agent-contracts <hash(symbol → agent-contract)>)
(hash-set! L 'protocols       (hash-ref toml "contracts.protocols" #f))
Step D – spawn actual storage slots for variables:

• scope = shared   → bind in loop-env L
• scope = loop     → bind in iteration-env Ik (fresh each round)
• scope = local    → created on demand by the owning agent

For auto? variables (iteration_count, total_tokens) the HEAD agent
installs updater lambdas that run after each iteration.


3.   SYSTEM-PROMPT GENERATION
──────────────────────────────────────────────────────────────
For every agent A we now print a richer snippet to inject into the system prompt:

(CONTRACT for ~a)
Role: Problem Analyzer
You *MUST* read variables:  problem_statement
You *MAY* set   variables:  analysis
Constraints:    max_tokens 1000 | temperature 0.7
Pre-conditions: • problem_statement must be a clear, specific question
Post-conditions:• analysis.confidence ≥ 0.60
Data format: JSON only
On violation:   loop will break
Implementation:
(head) builds a text block from the agent-contract fields and stores
it in L.prompt-fragments.
The scheduler prepends the fragment to the normal system prompt exactly
as described in the previous answer.

4.   RUNTIME ENFORCEMENT
──────────────────────────────────────────────────────────────
4.1 Variable visibility
• When an agent calls lookup-variable the engine first checks
its requires list; access outside the list raises a blame error.

• After the agent finishes execution its emitted data are parsed
(JSON → sexp) and matched against
(a) the declared type,
(b) the schema (if any),
(c) the custom validation-ex (compiled to a predicate).

4.2 Pre/Post-condition DSL
For now compile each natural-language sentence into a trivial predicate
that always succeeds, but leave a hook to plug in an LLM evaluator that
produces either #t / #f plus an explanation.

4.3 Loop variables
iteration_count ++ after each full pass.
total_tokens is fed from the provider’s token-counter and checked
against budget_limit.

4.4 Failure policy
Taken from [contracts.protocols].error_handling
• "propagate" → bubble up to user
• "break" → @break loop
• "retry" → continue same iteration after warning

5. WHAT THE HEAD AGENT NOW DOES (CHEATSHEET)
──────────────────────────────────────────────────────────────

parse contracts → L.var-contracts / L.agent-contracts
allocate variables → according to scope & required?
seed auto variables → iteration_count ← 0, total_tokens ← 0
create prompt fragments → L.prompt-fragments
after each iteration → ++iteration_count, update total_tokens
All other agents stay blissfully unaware of this machinery; they just
read/write variables with @var or {{ set-variable! … }} as usual.

7.   BENEFITS
──────────────────────────────────────────────────────────────
• Full static overview of data flow: “think” always gives “analysis”,
“observe” always produces “validation”, etc.
• Cheap runtime sanity-checks (.schema & .validation).
• LLMs get self-documenting prompts (“Return object with fields …
confidence 0–1 …”).
• Everything is optional: a missing schema simply means “accept any”.


# ==============================================================
# LLM-MD Agent Contracts  –  Example configuration
# ==============================================================


#──────────────────────────────────────────────────
# 1.  PROTOCOL–CONTRACT
#──────────────────────────────────────────────────
[contracts.protocols]
logging         = "info"                                       # 'info | 'debug | 'error
scheduler       = "round-robin"                                # scheduling strategy
prompt-prefix   = "You are a cooperative ACME agent."         # prepended to every system prompt

max-iterations  = 8                                            # hard loop cap
error-handling  = "retry"                                      # on any contract violation
retry-limit     = 2                                            # max automatic retries per error

cost-budget     = [100, "USD"]                                 # monetary ceiling
token-budget    = 12000                                        # global token ceiling

return-variable = "deliverable"                                # final value bubbled to user

# Natural-language predicates (can be strings, JSON, anything the
# pre/post-condition evaluator understands).
success-condition = "deliverable.status == \"done\""
stop-condition    = "iteration_count > max-iterations"



#──────────────────────────────────────────────────
# 2.  VARIABLE–CONTRACTS
#──────────────────────────────────────────────────
# Each subtabel key = variable name
#--------------------------------------------------

[contracts.variables.problem_statement]
type        = "string"
description = "The original task or question supplied by the user."
scope       = "shared"
auto?       = false
init        = ""
example     = "Design an HTTP API for a todo list."

[contracts.variables.analysis]
type        = "object"
description = "Detailed analysis of the problem."
scope       = "loop"
auto?       = false
schema      = { type = "object"
              , properties = { goals = {type = "array"}
                             , risks  = {type = "array"} }
              , required = ["goals"] }
example     = { goals = ["functionality"], risks = ["time"] }

[contracts.variables.deliverable]
type        = "object"
description = "The artefact finally returned to the user."
scope       = "shared"
auto?       = false
schema      = { type = "object"
              , properties = { status  = {type = "string"}
                             , content = {type = "string"} }
              , required = ["status", "content"] }

# Auto-managed book-keeping variables
[contracts.variables.iteration_count]
type        = "number"
description = "Auto-incremented number of completed iterations."
scope       = "shared"
auto?       = true
init        = 0

[contracts.variables.total_tokens]
type        = "number"
description = "Cumulative tokens used by all agents."
scope       = "shared"
auto?       = true
init        = 0



#──────────────────────────────────────────────────
# 3.  AGENT–CONTRACTS
#──────────────────────────────────────────────────

#--------------------------------------------------
[contracts.agents.analyzer]
name          = "analyzer"
description   = "Breaks down the problem into sub-goals and constraints."
prompt-prefix = "ROLE: Problem Analyzer"
requires      = ["problem_statement"]
provides      = ["analysis"]
runs-after    = []                             # first in chain
actions       = ["propose", "continue"]
constraints   = { max_tokens = 800, temperature = 0.3 }
preconditions = ["len(problem_statement) > 0"]
postconditions= ["analysis.goals | length > 0"]
tools         = []
max-runtime   = 15                              # seconds


#--------------------------------------------------
[contracts.agents.planner]
name          = "planner"
description   = "Drafts a concrete plan to satisfy all goals."
requires      = ["analysis"]
provides      = ["deliverable"]
runs-after    = ["analyzer"]
actions       = ["continue"]
constraints   = { max_tokens = 900, temperature = 0.4 }
preconditions = ["analysis.goals | length > 0"]
postconditions= ["deliverable.status == \"draft\""]
tools         = ["code_generator"]
max-runtime   = 20


#--------------------------------------------------
[contracts.agents.reviewer]
name          = "reviewer"
description   = "Checks the draft deliverable for quality and marks it done."
requires      = ["deliverable"]
provides      = ["deliverable"]
runs-after    = ["planner"]
actions       = ["return", "break"]
constraints   = { max_tokens = 600, temperature = 0.2 }
preconditions = ["deliverable.status == \"draft\""]
postconditions= ["deliverable.status == \"done\""]
tools         = ["spell_checker"]
max-runtime   = 10



#──────────────────────────────────────────────────
# 4.  RESOURCES (house-keeping, optional)
#──────────────────────────────────────────────────
[contracts.resources]
storage-dir = "./scratch"
model       = "gpt-4o"
