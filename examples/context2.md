### context >>>
lang = "llm-md"
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
parameters = { temperature = 1, max_tokens = 64000, thinking = { type = "enabled", budget_tokens = 8000 } }
context = ["examples/context.md", "examples/context3.md"]

### user >>> 

What is this?

{{@llm-md-docs}}
