#lang pollen
◊h1{llm-md: Conversations with Large Language Models}

◊margin{Status: Alpha Release. The API may change significantly.}

llm-md provides a structured, readable way to define and manage interactions with large language models using a markdown-inspired syntax.

◊h2{Introduction}

llm-md is a domain-specific language for defining, orchestrating, and analyzing conversations with Large Language Models. With a clean, text-based syntax that builds on familiar markdown conventions, llm-md makes it easy to create sophisticated AI interactions providing access to system and network resources, while keeping prompts and conversations clean and manageable.

◊margin{llm-md maintains a clean separation between conversation content and structural flow.}

◊p{At its core, llm-md allows you to:}
◊ul{
  ◊li{Define agent-based conversations with multiple participants}
  ◊li{Splice resources from your system or from the network into your conversations}
  ◊li{Orchestrate message flow between agents}
  ◊li{Manage context, state, and variables throughout conversations}
  ◊li{Process embedded commands and control structures}
  ◊li{Work with any major LLM provider}
}

◊h2{Installation}

◊p{To install llm-md, build the executable from source:}

◊margin{Make sure Racket is installed on your system before running these commands.}

◊pre{◊code[#:class "bash"]{
raco pkg update -a && raco pkg install --auto --no-docs
raco exe -o llm-md main.rkt
}}

◊h2{Basic Usage}

◊p{A simple llm-md file contains three types of  messages within a conversation; context, user, and agent}

◊pre{◊code[#:class "markdown"]{
### context >>>
system = "You are a geography expert"

### user >>>
What is the capital of France?

### assistant >>>
Paris is the capital of France.
}}

◊p{To run this conversation, save it to a file (e.g., ◊code{simple.md}) and execute:}

◊margin{By default, responses append to your input file, preserving the conversation history.}

◊pre{◊code[#:class "bash"]{
llm-md -i simple.md
}}

◊p{This processes the file and sends the user message to the LLM, which generates the assistant's response and appends it to your file.}

◊h2{Design Philosophy}

◊p{Rather than treating LLMs as oracles that simply provide answers, llm-md treats them as tools that require metacognitive awareness and active engagement to access the best results. llm-md is a little language to contruct resusable patterns of problem solving by creating AI workflows specific to your requirements.}

◊margin{Metacognition—thinking about thinking—is central to llm-md's approach to AI interaction.}

◊p{At its core, llm-md embraces principles of metacognition by making explicit what is often implicit in LLM interactions and hidden as 'magic'. Structuring agent conversations externally represents different thinking approaches, encouraging reflection on problems from multiple perspectives with llm-md files as an artefact. Problem solving patterns can be shared amongst peers as flat files.}

◊p{The design of llm-md prioritizes three key principles:}

◊ul{
  
  ◊li{◊strong{Process Transparency}: Unlike standard LLM interfaces that hide the machinery of thought, or disregard the intermediate steps to a solution, llm-md exposes thinking processes through its syntax, commands, and flow control}
  
  ◊li{◊strong{Separation of Concerns}: llm-md cleanly separates content from structure, logic from presentation, and configuration from execution—mirroring metacognitive discipline}
  
  ◊li{◊strong{Active Construction}: Users are transformed from passive consumers to active constructors, articulating information flow, reasoning processes, and contextual frameworks}
}

◊p{By treating LLMs as tools rather than black boxes, llm-md helps users become more aware of their own thinking processes, maintain control over their AI interactions, and meaningfully reflect on the outcomes.}

◊p{llm-md is free, open-source software with no vendor affiliations. We've designed it to be interoperable, with minimal dependencies on existing software. We believe in a future where AI technology is widely accessible and empowers individuals rather than limiting them.}

◊h2{Core Concepts}

◊h3{Agents and Messages}

◊p{In llm-md, conversations happen between agents. An agent represents a participant in the conversation:}

◊margin{Think of agents as different personalities or roles in a conversation.}

◊ul{
  ◊li{Each message starts with ◊code{###} followed by the agent name and a flow-control operation (eg. >>>)}
  ◊li{The ◊code{user} agent typically represents your input}
  ◊li{Other agents (like ◊code{assistant}) represent LLM responses}
}

◊h3{Message Flow}

◊p{llm-md allows you to control the flow of messages between agents using operations:}

◊margin{Operations allow you to contstruct complex workflows of messages between agents}

◊ul{
  ◊li{◊code{>>>} (Sequential flow): Messages flow from one agent to the next}
  ◊li{◊code{>>=} (Fan-out): A message from one agent is sent to multiple agents}
  ◊li{◊code{=>>} (Fan-in): Messages from multiple agents are combined for a single agent}
}

◊p{For example:}

◊pre{◊code[#:class "markdown"]{
### user >>> assistant
What's the capital of France?
}}

◊p{This directs the user's message to the assistant, who will generate a response.}

◊h3{Context and Configuration}

◊p{You can define context and configuration at the beginning of your llm-md file:}

◊margin{Context is crucial for coherent LLM conversations, as it provides background for each message.}

◊pre{◊code[#:class "markdown"]{
### context >>>
system_message = "You are a helpful assistant specialized in geography."
temperature = 0.7
provider = "anthropic"
model = "claude-3-opus-20240229"
}}

◊h2{Commands and Variables}

◊p{llm-md allows you to embed commands and variables within your conversations:}

◊h3{Variables}

◊p{Define and use variables to make your prompts more dynamic:}

◊margin{Variables make prompts more reusable and parametrizable.}

◊pre{◊code[#:class "markdown"]{
### user >>>
{{@topic = "climate change"}}
Tell me about @topic.
}}

◊h3{Shell Commands}

◊p{Execute shell commands and use their output:}

◊margin{Use ◊code{!!} prefix to force execution of potentially dangerous commands: ◊code{{{!!$rm file.txt}}}}

◊pre{◊code[#:class "markdown"]{
### user >>>
The current date is $date.
Let's analyze this file: {{$cat data.csv}}
}}

◊h3{Control Statements}

◊p{Use control flow structures in your conversations:}

◊pre{◊code[#:class "markdown"]{
### user >>>
{{@if query_type == "factual"}}
Please provide a factual answer.
@else
Please provide a creative response.
@endif
}}

◊h2{Multi-Agent Conversations}

◊p{Complex reasoning often benefits from multiple perspectives. llm-md allows you to create multi-agent conversations:}

◊margin{Multi-agent conversations can model complex reasoning processes, with each agent representing a different thinking stage.}

◊pre{◊code[#:class "markdown"]{
### user >>> researcher >>> explainer

Explain quantum computing.

### researcher >>>

Quantum computing leverages quantum mechanical phenomena such as superposition and entanglement to perform calculations. Unlike classical bits that are either 0 or 1, quantum bits (qubits) can exist in multiple states simultaneously...

### explainer >>>

In simple terms, quantum computing is like having a massive parallel calculator. While normal computers work with bits (0s and 1s), quantum computers use qubits that can be 0, 1, or both at the same time - giving them the ability to explore multiple solutions simultaneously.
}}

◊h2{Advanced Features}

◊h3{Fan-out and Fan-in Operations}

◊p{Create sophisticated conversation patterns with fan-out and fan-in operations:}

◊margin{These operations can be combined to create powerful reasoning chains.}

◊pre{◊code[#:class "markdown"]{
### user >>> researcher
What are the latest advancements in quantum computing?

### researcher >>= expert1 expert2 expert3
Here are the key findings...

### expert1 expert2 expert3 =>> summarizer
[Expert responses...]

### summarizer >>> user
Based on the expert analysis, the main advancements are...
}}

◊h3{Custom Provider Configurations}

◊p{Configure different LLM providers for your conversation:}

◊pre{◊code[#:class "markdown"]{
### context >>>
provider = "anthropic"
model = "claude-3-opus-20240229"
temperature = 0.7
max_tokens = 1000
}}

◊p{You can also specify providers and models from the command line:}

◊pre{◊code[#:class "bash"]{
llm-md -i conversation.md --provider anthropic --model claude-3-opus-20240229
}}

◊h2{Command-line Reference}

◊p{llm-md offers various command-line options:}

◊margin{Use ◊code{-p} to parse your llm-md file without sending requests to an LLM.}

◊pre{◊code[#:class "text"]{
llm-md [ <option> ... ] [<file-arg>]

Options:
  -i <file-path>, --input <file-path>     Input llm-md file to process
  -p, --parse                             Only parse and print AST (don't evaluate)
  -o <file-path>, --output <file-path>    Save output to specified file
  --no-append                             Don't append response to input file
  -d, --debug                             Show detailed error information
  --provider <provider-name>              LLM provider to use (anthropic, openai)
  --model <model-name>                    Model to use (defaults to provider's default)
  --help, -h                              Show this help
}}

◊h2{Best Practices}

◊margin{These practices will help you create more effective and maintainable llm-md conversations.}
                
◊ol{
  ◊li{◊strong{Start Simple}: Begin with basic conversations before moving to complex multi-agent interactions}
  
  ◊li{◊strong{Use Clear Agent Names}: Choose descriptive names that reflect each agent's role or perspective}
  
  ◊li{◊strong{Structure Complex Reasoning}: Break down complex tasks into smaller steps with specialized agents}
  
  ◊li{◊strong{Keep Context Concise}: Include only relevant information in your system messages}
  
  ◊li{◊strong{Version Your Conversations}: Since responses are appended to your files, use version control to track changes}
  
  ◊li{◊strong{Test Flow Operations}: Use the ◊code{--parse} flag to validate your conversation structure before execution}
}

◊h2{Conclusion}

◊p{llm-md provides a powerful way to define and manage conversations with Large Language Models. Whether you're building simple question-answering systems or complex reasoning chains, llm-md gives you the structure and control you need while keeping your conversation files clean and readable.}
