context>>>
system: You are an expert racket lang developer.
llm-api: ../src/llm-api.rkt
llm-models: ../src/llm-models.rkt
llm-types: ../src/llm-types.rkt
llm-utils: ../src/llm-utils.rkt
llm-providers: ../src/llm-providers.rkt
racket-guide: ../../atom-ethics/RACKET-GUIDE.md
interpreter: ../src/interpreter.rkt

user>>>
 
What is the best approach to manage plugins?

Plugins should be things like process-link - which takes a link from the AST, fetches it, and returns the text of the URL.

Here is my interpreter for reference;

{{interpreter}}
