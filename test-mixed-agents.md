### context >>>
model = "urn:llm:anthropic:claude-3-5-haiku-20241022"
file_agent = "spec/joker.md"

[contracts.variables]
draft = { type = "string", scope = "loop", description = "The draft." }
feedback = { type = "string", scope = "loop", description = "The feedback."}

[contracts.agents.inline_agent]
description = "Inline agent definition"
requires = ["feedback"]
provides = ["draft"]
type = "inline"
model = "urn:llm:anthropic:claude-sonnet-4-20250214"
system = "You are an inline-defined agent"
parameters = {}

[contracts.agents.file_agent]
description = "File-based agent with contract"
requires = ["draft"] 
provides = ["feedback"]
type = "file"
source = "spec/joker.md"

[contracts.agents.urn_agent]
description = "URN-based agent"
type = "urn"
source = "urn:llm:openai:gpt-4"

[contracts.protocols]
max-iterations = 1

### @inline_agent !>> @file_agent

Test mixed agent definitions
