### context >>>
lang = "llm-md"
system = "You are an expert racket lang developer."
model = "urn:llm:anthropic:claude-opus-4-20250514"
parameters = { temperature = 1, max_tokens = 9000, thinking = { type = "enabled", budget_tokens = 8000 } }
context = "llm-md/corpus/context.md"
root-dir = "../"
patch = true

### user >>> 

This evaluated llm-md-file with an agent-loop;

{{@tests.agents.haiku-agent}}

should have the folowing format, with the agent name in the agent-chain header;

{{@haiku-agent-correct}}

Here is my full src code;

{{$ code2prompt ./src --json}}

If you need other files for context, just ask.

Follow our code style guide;

{{@docs.racket-guide}}
