#lang pollen
◊h1{Like markdown for LLMs}

◊margin{Status: Alpha Release. The API may change significantly. ◊a[#:href "https://codeberg.org/anuna/llm-md"]{Checkout the llm-md git repo}}

llm-md is an open-source tool that lets you design and run AI workflows using natural language and minimal syntax. It works like markdown, but instead of just formatting text, you build structured conversations with large language models.

◊image[#:src "https://files.llm.md/llmd-baker-demo-sam-min.gif" #:alt "Demo GIF" #:class "demo-animation" #:loading "lazy"]

◊h2{Write AI workflows the same way you build everything else}

◊p{Many AI tools feel like black boxes. You enter a prompt and hope the output makes sense. When it doesn't, there's no clear way to see what happened or how to fix it.}

◊p{llm-md changes that.}

◊p{It applies the idea of metacognition (thinking about thinking) to AI conversations to make the logic behind each step visible. Instead of reacting to results, you can reason through the process.}

◊p{AI interactions become plain-text files you can version, share, and trace, complete with context, agent flow, and conversation history. Define roles, pass messages between agents, run shell commands, splice in code, or chain multiple models together.}

◊p{llm-md works with any LLM provider. It's free and fits into development workflows with minimal setup and no vendor lock-in.}

◊h2{Features}

◊h3{Write workflows in plain text}
◊p{llm-md uses  .md  files to define conversations.  Context, user input, model responses, and agent flow all stay in one version-controllable file.}

◊h3{Low-friction syntax}
◊p{The format is minimal and familiar.  Markdown headers define agent turns.  Arrows control message flow.  Variables and commands are embedded with double braces.  Use  @tool:operation  syntax to access tools, and pipe results between operations with  |>  and  ||>.}

◊h3{Multi-agent support}
◊p{Define multiple agents and control how messages move between them.  Chain agents sequentially with  >>>  or use advanced operators: fan-out messages to multiple agents with  >>=, collect results from multiple agents with  =>>, or create agent loops with  !>>.}

◊h3{Shell command integration}
◊p{Run shell commands and include their output in your prompts.  Reference real-time system data without manually copying it in.  Use persistent shell sessions to maintain state across commands.}

◊h3{Reusable context blocks}
◊p{Define context inline or load it from files.  Set system messages, model parameters, and shared variables once and reuse them across workflows.  Use scoped variables (global, session, agent, local) for precise state management.}

◊h3{Input splicing}
◊p{llm-md supports  input to inject external content at runtime.  Pass input from a file or pipe it in through stdin, which helps with automation.}

◊h3{Streaming output}
◊p{For supported providers, responses can stream back as they generate.  This is useful for longer outputs or workflows where early feedback matters.}

◊h3{Provider-agnostic configuration}
◊p{Set the provider and model in a config block or on the command line.  llm-md supports OpenAI, Anthropic, Mistral, Google, and others through the same interface.  Define custom providers or use URN-based model addressing for flexible configurations.}

◊h3{CLI-based workflow}
◊p{Manage everything through the command line: running files, validating them, creating new ones, or parsing output.  llm-md works in scripts or editor integrations.}

◊h3{Patch-based editing}
◊p{Generate file patches from model suggestions.  Apply them manually or integrate them into your workflow.}

◊h3{Advanced tools ecosystem}
◊p{Access built-in tools for knowledge management, planning, web fetching, file operations, and more.  Create custom tools or integrate with external services through the Model Context Protocol (MCP).}

◊h3{Knowledge and reasoning systems}
◊p{Store and manage agent beliefs with confidence levels.  Use the AI planner for goal-based problem solving or apply non-monotonic reasoning for handling exceptions and defaults.}

◊h3{Batch processing}
◊p{Run workflows in batch mode across supported providers.  Monitor progress and retrieve results for large-scale AI processing tasks.}

◊h3{Editor-agnostic}
◊p{Use llm-md in any text editor.  It fits cleanly into existing developer environments.  No extensions or plugins required.}
  
◊h2{Getting started}

◊p{llm-md works with simple markdown files and familiar syntax. The expanded toolset and agent operators give you flexibility to build workflows that match your specific needs.}

◊h2{Additional Resources}
◊p{For developers and advanced users who want to explore the API or extend llm-md, please refer to our ◊a[#:href "http://llm.md/tech-docs"]{technical documentation}.}

◊h2{Try it out}
 
◊p{Install with one command. Get started now:}

◊pre{◊code[#:class "bash"]{
curl -fsSL https://llm.md/install.sh | bash
}}




