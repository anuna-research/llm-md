#lang pollen

◊h1{llm-md: Conversations with Large Language Models}

◊margin{Status: Alpha Release. The API may change significantly.}

Large Language Models have transformed how we interact with AI. llm-md provides a structured, readable way to define and manage these interactions using a markdown-inspired syntax.

◊h2{Introduction}

llm-md is a domain-specific language for defining, orchestrating, and analyzing conversations with Large Language Models. With a clean, text-based syntax that builds on familiar markdown conventions, llm-md makes it easy to create sophisticated AI interactions while keeping your prompts and conversations clean and manageable.

◊margin{llm-md maintains a clean separation between conversation content and structural flow.}

◊p{At its core, llm-md allows you to:}
◊ul{
  ◊li{Define agent-based conversations with multiple participants}
  ◊li{Orchestrate message flow between agents}
  ◊li{Manage context, state, and variables throughout conversations}
  ◊li{Process embedded commands and control structures}
  ◊li{Work with any major LLM provider}
}

◊h2{Installation}

◊p{To install llm-md, build the executable from source:}

◊pre{◊code[#:class "bash"]{
raco pkg update -a && raco pkg install --auto --no-docs
raco exe -o llm-md main.rkt
}}

◊margin{Make sure Racket is installed on your system before running these commands.}

◊h2{Basic Usage}

◊p{A simple llm-md file contains messages from different agents in a conversation:}

◊pre{◊code[#:class "markdown"]{
### user >>>
What is the capital of France?

### assistant >>>
Paris is the capital of France.
}}

◊p{To run this conversation, save it to a file (e.g., ◊code{simple.md}) and execute:}

◊pre{◊code[#:class "bash"]{
llm-md -i simple.md
}}

◊margin{By default, responses are appended directly to your input file, preserving the conversation history.}

◊p{This processes the file and sends the user message to the LLM, which generates the assistant's response and appends it to your file.}

◊h2{Core Concepts}

◊h3{Agents and Messages}

◊p{In llm-md, conversations happen between agents. An agent represents a participant in the conversation:}

◊ul{
  ◊li{Each message starts with ◊code{###} followed by the agent name}
  ◊li{The ◊code{user} agent typically represents your input}
  ◊li{Other agents (like ◊code{assistant}) represent LLM responses}
}

◊margin{Think of agents as different personalities or roles in a conversation.}

◊h3{Message Flow}

◊p{llm-md allows you to control the flow of messages between agents using operations:}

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

◊margin{Operations give you precise control over complex conversation patterns.}

◊p{This directs the user's message to the assistant, who will generate a response.}

◊h3{Context and Configuration}

◊p{You can define context and configuration at the beginning of your llm-md file:}

◊pre{◊code[#:class "markdown"]{
### context >>>
system_message = "You are a helpful assistant specialized in geography."
temperature = 0.7
provider = "anthropic"
model = "claude-3-opus-20240229"
}}

◊margin{Context is crucial for coherent LLM conversations, as it provides background for each message.}

◊h2{Commands and Variables}

◊p{llm-md allows you to embed commands and variables within your conversations:}

◊h3{Variables}

◊p{Define and use variables to make your prompts more dynamic:}

◊pre{◊code[#:class "markdown"]{
### user >>>
{{@topic = "climate change"}}
Tell me about @topic.
}}

◊margin{Variables make prompts more reusable and parametrizable.}

◊h3{Shell Commands}

◊p{Execute shell commands and use their output:}

◊pre{◊code[#:class "markdown"]{
### user >>>
The current date is $date.
Let's analyze this file: {{$cat data.csv}}
}}

◊margin{Use ◊code{!!} prefix to force execution of potentially dangerous commands: ◊code{{{!!$rm file.txt}}}}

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

◊pre{◊code[#:class "markdown"]{
### user >>> researcher >>> explainer

Explain quantum computing.

### researcher >>>

Quantum computing leverages quantum mechanical phenomena such as superposition and entanglement to perform calculations. Unlike classical bits that are either 0 or 1, quantum bits (qubits) can exist in multiple states simultaneously...

### explainer >>>

In simple terms, quantum computing is like having a massive parallel calculator. While normal computers work with bits (0s and 1s), quantum computers use qubits that can be 0, 1, or both at the same time - giving them the ability to explore multiple solutions simultaneously.
}}

◊margin{Multi-agent conversations can model complex reasoning processes, with each agent representing a different thinking stage.}

◊h2{Advanced Features}

◊h3{Fan-out and Fan-in Operations}

◊p{Create sophisticated conversation patterns with fan-out and fan-in operations:}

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

◊margin{These operations can be combined to create powerful reasoning chains.}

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

◊margin{Use ◊code{-p} to validate your llm-md file without sending requests to an LLM.}

◊h2{Working with Multiple Formats}

◊p{llm-md was designed to address limitations of traditional template systems. You can use the same llm-md source to generate outputs in various formats (HTML, LaTeX, PDF) by defining appropriate templates and renderers.}

◊margin{This multi-output capability is particularly useful for publishing content across different platforms.}

◊h2{Practical Examples}

◊h3{Chain-of-Thought Reasoning}

◊pre{◊code[#:class "markdown"]{
### context >>>
system = "You are a helpful problem-solving assistant."

### user >>>
Solve this step by step: If it takes 3 workers 4 hours to build a wall, how long would it take 6 workers to build the same wall?

### assistant >>>
I'll solve this step by step:

1) First, I need to find the total amount of work required.
   - 3 workers × 4 hours = 12 worker-hours

2) If the total work is 12 worker-hours, then with 6 workers:
   - 12 worker-hours ÷ 6 workers = 2 hours

Therefore, it would take 6 workers 2 hours to build the same wall.
}}

◊h3{Multi-Agent Debate}

◊pre{◊code[#:class "markdown"]{
### context >>>
system  = "You are participating in a debate on an important topic."

### user >>>
Should artificial intelligence research be regulated by governments?

### proponent >>> opponent
Yes, AI research should be regulated by governments for several key reasons:

1. Existential risk mitigation: Advanced AI systems could pose serious risks to humanity if developed without proper safeguards.

2. Ethical concerns: AI development raises numerous ethical questions about privacy, surveillance, autonomy, and bias that require oversight.

3. Economic disruption: Unregulated AI could lead to rapid job displacement without adequate social support systems.

4. Preventing dangerous applications: Without regulation, AI could be weaponized or used for harmful purposes.

5. Global coordination: Government regulation helps ensure international cooperation on safe development standards.

Regulation doesn't mean stifling innovation - it means ensuring AI development proceeds responsibly with appropriate guardrails.

### opponent >>> moderator
While I appreciate these concerns, government regulation of AI research would be counterproductive for several reasons:

1. Innovation chilling: Heavy-handed regulation would slow progress and push research to less regulated jurisdictions.

2. Regulatory incompetence: Most government bodies lack the technical expertise to effectively regulate rapidly evolving AI technologies.

3. One-size-fits-all problems: Different AI applications require different approaches, making blanket regulations ineffective.

4. Self-regulation effectiveness: The AI research community has demonstrated willingness to self-regulate through organizations like the Partnership on AI.

5. Competitive disadvantage: Countries with strict regulations would fall behind in the global AI race.

Instead of government regulation, we should focus on industry standards, ethics education, and targeted oversight of specific high-risk applications.

### moderator >>>
Both perspectives raise valid points in this complex debate.

Key areas of agreement:
- AI development presents both opportunities and risks
- Some form of oversight is necessary
- Balancing innovation and safety is crucial

Key areas of disagreement:
- Whether government regulation is the appropriate mechanism
- Effectiveness of self-regulation by the industry
- Impact of regulation on innovation and competitiveness

A nuanced approach might include:
1. Tiered regulatory frameworks based on risk assessment
2. Public-private partnerships for standard development
3. International coordination on basic principles
4. Sector-specific guidelines rather than blanket rules
5. Regular reassessment as technology evolves

The ideal solution likely involves elements from both perspectives: appropriate government oversight for high-risk applications combined with industry-led standards and ethics frameworks for lower-risk areas.
}}

◊margin{This pattern enables AI-powered debates that explore multiple perspectives on complex issues.}

◊h2{Best Practices}

◊ol{
  ◊li{◊strong{Start Simple}: Begin with basic conversations before moving to complex multi-agent interactions}
  
  ◊li{◊strong{Use Clear Agent Names}: Choose descriptive names that reflect each agent's role or perspective}
  
  ◊li{◊strong{Structure Complex Reasoning}: Break down complex tasks into smaller steps with specialized agents}
  
  ◊li{◊strong{Keep Context Concise}: Include only relevant information in your system messages}
  
  ◊li{◊strong{Version Your Conversations}: Since responses are appended to your files, use version control to track changes}
  
  ◊li{◊strong{Test Flow Operations}: Use the ◊code{--parse} flag to validate your conversation structure before execution}
}

◊margin{These practices will help you create more effective and maintainable llm-md conversations.}

◊h2{Conclusion}

◊p{llm-md provides a powerful way to define and manage conversations with Large Language Models. Whether you're building simple question-answering systems or complex reasoning chains, llm-md gives you the structure and control you need while keeping your conversation files clean and readable.}
