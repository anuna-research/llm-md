### context >>>
model = "urn:llm:anthropic:claude-3-5-haiku-20241022"
joker = "spec/joker.md"
critic = "spec/critic.md"

[contracts.variables]
draft = { type = "string", scope = "loop", description = "The draft of the short story." }
feedback = { type = "string", scope = "loop", description = "The suggestions to improve the draft."}

[contracts.agents.joker]
description = "Creates an award winning short story"
requires = ["feedback"]
provides = ["draft"]

[contracts.agents.critic]
description = "Critiques a short story, provides suggestions for improvement."
requires = ["draft"]
provides = ["feedback"]

[contracts.protocols]
max-iterations = 2

### @joker !>> @critic

Write a short story about love. The story should be no more than a few paragraphs.


### error >>>

Error: hash-ref: no value found for key
  key: 'provider
  context...:
   /Users/anuna-01/Code/llm-md/src/interpreter/agent-loop.rkt:87:0: execute-agent-with-config
   /Users/anuna-01/Code/llm-md/src/interpreter/agent-loop.rkt:263:5
   /Users/anuna-01/Code/llm-md/src/interpreter/agent-loop.rkt:244:0: execute-agent-loop
   /Applications/Racket v8.11.1/collects/racket/contract/private/arrow-val-first.rkt:486:18
   /Users/anuna-01/Code/llm-md/src/interpreter/agent-chain.rkt:500:2
   /Applications/Racket v8.11.1/collects/racket/contract/private/arrow-val-first.rkt:486:18
   /Users/anuna-01/Code/llm-md/src/cli.rkt:305:2
   /Users/anuna-01/Code/llm-md/src/cli.rkt:450:5
   body of (submod "/Users/anuna-01/Code/llm-md/src/cli.rkt" main)
