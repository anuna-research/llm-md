### context >>>
model = "urn:llm:anthropic:claude-3-5-haiku-20241022"

[contracts.variables]
draft = { type = "string", scope = "loop", description = "The draft of the joke." }
feedback = { type = "string", scope = "loop", description = "The suggestions to improve the joke."}

[contracts.agents.joker]
description = "Creates an award winning joke"
requires = ["feedback"]
provides = ["draft"]

[contracts.agents.critic]
description = "Critiques a joke, provides suggestions for improvement."
requires = ["draft"]
provides = ["feedback"]

[contracts.protocols]
max-iterations = 2


### @joker !>> critic

Tell me a joke about love


### @joker >>>

Variables available to you:
- @feedback = ""

You should set these variables using the assignment operator:
- Use {{@draft = value}} to set draft

user: 

Tell me a joke about love



### @critic >>>

I notice that the `@draft` variable is set to just "value" rather than containing an actual Racket joke to critique. 

{{@feedback = "No joke content provided to critique. The @draft variable contains only 'value' instead of a Racket programming joke. Please provide an actual joke draft for me to analyze and offer suggestions for improvement regarding humor, technical accuracy, and Racket-specific programming concepts."}}

### @joker >>>

Variables available to you:
- @feedback = ""

You should set these variables using the assignment operator:
- Use {{@draft = value}} to set draft

user: 

Tell me a joke about love



### @critic >>>

I understand that I'm an expert Racket lang programmer and I should critique a joke and provide feedback for improvement. However, I notice that the `@draft` variable is currently set to just `"value"` rather than an actual joke to critique.

Since there's no actual joke content to review, I'll provide general feedback:

{{@feedback = "No joke content provided to critique. The draft variable contains only 'value' rather than actual joke material. To provide meaningful feedback, I would need to see the actual joke text, including setup, punchline, and any programming-related humor elements. Please provide the joke draft for proper analysis and improvement suggestions."}}