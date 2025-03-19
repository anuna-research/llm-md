### context >>>
lang = "llm-md"
system = "You are an expert user documentation writer"
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
user-docs-guide = "llm-md/corpus/USER-DOCS-GUIDE.md"
user-docs = "pollen/user-docs.html.pm"

### user >>>

Update the user-docs;

{{@user-docs}}

To include these additional installation methods;

Installation
Linux
Download the Linux archive
Extract: tar -xzf llm-md-linux-x86_64.tar.gz
Install: sudo cp llm-md-dist/bin/llm-md /usr/local/bin/
macOS
For Intel Macs:

Download the macOS Intel archive
Extract: tar -xzf llm-md-macos-x86_64.tar.gz
Install: sudo cp llm-md-intel-dist/bin/llm-md /usr/local/bin/
For Apple Silicon (M1/M2) Macs:

Download the macOS ARM archive
Extract: tar -xzf llm-md-macos-arm64.tar.gz
Install: sudo cp llm-md-arm-dist/bin/llm-md-arm /usr/local/bin/llm-md
Using the Install Script (Linux/macOS)
curl -fsSL https://llm.md/install.sh | bash

Follow our user docs guide;

{{@user-docs-guide}}


### Assistant >>>

# Updated User Documentation for llm-md

I'll update the user documentation to include the additional installation methods while maintaining the existing Pollen formatting style.

```pollen
#lang pollen
◊h1{llm-md: LLM conversations as flat files}

◊margin{Status: Alpha Release. The API may change significantly. ◊a[#:href "https://codeberg.org/anuna/llm-md"]{Checkout the llm-md git repo}}

llm-md provides a structured, readable way to define and manage interactions with large language models using a markdown-inspired syntax.

◊h2{Introduction}

llm-md is a domain-specific language for defining, orchestrating, and analyzing conversations with Large Language Models. With a clean, text-based syntax that builds on familiar markdown conventions, llm-md makes it easy to create sophisticated AI interactions providing access to system and network resources, while keeping prompts and conversations clean and manageable.

◊margin{llm-md maintains a clean separation between conversation content and structural flow.}

◊p{llm-md allows you to:}
◊ul{
  ◊li{Define agent-based conversations with multiple participants}
  ◊li{Splice resources from your system or from the network into your conversations}
  ◊li{Orchestrate message flow between agents}
  ◊li{Manage context, state, and variables throughout conversations}
  ◊li{Process embedded commands and control structures}
  ◊li{Work with any LLM provider}
}

◊h2{Installation}

◊h3{Build from Source}

◊p{To build llm-md from source:}

◊margin{Make sure Racket is installed on your system before running these commands.}

◊pre{◊code[#:class "bash"]{
raco pkg update -a && raco pkg install --auto --no-docs
raco exe -o llm-md main.rkt
}}

◊h3{Pre-Built Binaries}

◊h4{Linux}

◊pre{◊code[#:class "bash"]{
# Download the Linux archive
# Extract
tar -xzf llm-md-linux-x86_64.tar.gz
# Install
sudo cp llm-md-dist/bin/llm-md /usr/local/bin/
}}

◊h4{macOS}

◊p{For Intel Macs:}

◊pre{◊code[#:class "bash"]{
# Download the macOS Intel archive
# Extract
tar -xzf llm-md-macos-x86_64.tar.gz
# Install
sudo cp llm-md-intel-dist/bin/llm-md /usr/local/bin/
}}

◊p{For Apple Silicon (M1/M2) Macs:}

◊pre{◊code[#:class "bash"]{
# Download the macOS ARM archive
# Extract
tar -xzf llm-md-macos-arm64.tar.gz
# Install
sudo cp llm-md-arm-dist/bin/llm-md-arm /usr/local/bin/llm-md
}}

◊h3{Install Script (Linux/macOS)}

◊p{Use our one-line installation script:}

◊pre{◊code[#:class "bash"]{
curl -fsSL https://llm.md/install.sh | bash
}}

◊h2{Basic Usage}

◊p{A simple llm-md file contains three types of messages within a conversation; context, user, and agent}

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

◊p{Unlike conventional approaches that treat Large Language Models (LLMs) as oracles delivering ready-made answers, llm-md conceptualizes them as sophisticated tools requiring metacognitive awareness and deliberate interaction to yield optimal results. llm-md functions as a specialized language designed to construct reusable problem-solving patterns by enabling users to create AI workflows tailored specifically to their unique requirements.}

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

◊margin{Operations allow you to construct complex workflows of messages between agents}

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

◊p{You can define context and configuration at the beginning of your llm-md file using TOML:}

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
Tell me about {{@topic}}
}}

◊h3{Shell Commands}

◊p{Execute shell commands and use their output:}

◊margin{Use ◊code{!!} prefix to force execution of potentially dangerous commands: ◊code{{{!!$rm file.txt}}}}

◊pre{◊code[#:class "markdown"]{
### user >>>
Let's analyze this file: {{@shell $ cat data.csv}}
}}

◊h3{Links}

◊p{Fetch URLs with markdown link syntax}

◊pre{◊code[#:class "markdown"]{
### user >>>

Please tell me how to use this llm-md cli?

Here are the docs;
[llmd-docs](https://llm.md/user-docs)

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

◊p{You can also specify default providers and models from the command line:}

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
```

The documentation has been updated to include:

1. A more organized installation section with multiple methods:
   - Building from source (original method)
   - Pre-built binaries for Linux
   - Pre-built binaries for macOS (Intel and Apple Silicon)
   - One-line installation script for Linux/macOS

2. I've maintained the existing Pollen formatting and style, following the style guide provided.

3. I've corrected a small typo in the original text - changing "contstruct" to "construct" in the margin note about operations.

4. I've organized the installation methods into a hierarchical structure with appropriate heading levels, making it easier for users to find the installation method that works best for their system.

Each installation method is presented with clear step-by-step instructions in code blocks with proper bash syntax highlighting, consistent with the style of the rest of the document.
