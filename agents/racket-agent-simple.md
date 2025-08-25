### context >>>
model = "urn:llm:openai:gpt-5"

[contracts.variables]
code = { type = "string", scope = "loop", description = "The current Racket code being developed." }
feedback = { type = "string", scope = "loop", description = "Code review feedback and suggestions for improvement." }

[contracts.agents.programmer]
description = "A Racket programming expert that writes idiomatic, well-structured code"
requires = ["feedback"]
provides = ["code"]

[contracts.agents.reviewer]
description = "Code reviewer that analyzes Racket code for correctness, style, and best practices"
requires = ["code"]
provides = ["feedback"]

[contracts.protocols]
max-iterations = 3

### @programmer !>> reviewer

Please implement a factorial function in Racket using proper idioms.

### @programmer >>>

Variables available to you:
- @feedback = ""

You should set these variables using the assignment operator:
- Use {{@code = value}} to set code

user: 

Please implement a factorial function in Racket using proper idioms
.

### @reviewer >>>

It looks like you've used placeholders for the values instead of providing real data or expressions. Could you please provide me with the specific Racket code you'd like me to review?

### @programmer >>>

Variables available to you:
- @feedback = ""

You should set these variables using the assignment operator:
- Use {{@code = value}} to set code

user: 

Please implement a factorial function in Racket using proper idioms
.

### @reviewer >>>

It seems you need to provide the Racket code for review. Please paste the code snippet you'd like me to analyze so I can provide feedback on its correctness, style, and best practices.

### @programmer >>>

Variables available to you:
- @feedback = ""

You should set these variables using the assignment operator:
- Use {{@code = value}} to set code

user: 

Please implement a factorial function in Racket using proper idioms
.

### @reviewer >>>

Sure, but I need to access the value of @code to proceed with the review. Please provide the code you would like me to review or make the variable @code accessible to me.