## llm-md: A Declarative Framework for Managing and Orchestrating Large Language Model Interactions

**Abstract:** The proliferation of Large Language Models (LLMs) has introduced powerful new capabilities, but managing complex interactions, prompts, and multi-agent workflows remains a significant challenge. Current approaches often rely on ad-hoc scripts or GUI-based tools, lacking robust versioning, readability, and systematic orchestration. This paper introduces `llm-md`, a novel framework centered around a Markdown-based Domain-Specific Language (DSL) and a Racket-implemented toolchain. `llm-md` enables developers and researchers to define, manage, and version LLM conversations as plain text files, promoting a "conversations-as-code" paradigm. Key features include a declarative syntax for LLM context, agent message chains, in-conversation command execution (including shell commands and file inclusion), and an innovative patch mechanism for applying LLM-generated code modifications. By codifying LLM interactions, `llm-md` enhances reproducibility, collaboration, and the systematic development of sophisticated LLM-driven applications.

**Keywords:** Large Language Models, Domain-Specific Language, Prompt Engineering, Agent-Based Systems, Markdown, Racket, Version Control, AI Workflow Orchestration.

### 1. Introduction

Large Language Models (LLMs) have become transformative tools across various domains, from code generation and data analysis to creative writing and customer support. However, as the complexity of LLM-driven applications grows, managing the underlying interactions—prompts, configurations, model responses, and multi-turn dialogues—becomes increasingly cumbersome. Traditional methods often involve manual GUI interactions or fragmented scripts, which are difficult to version, share, and reproduce systematically. This lack of a structured, "codified" approach hinders the development of robust, maintainable, and scalable LLM applications, particularly those involving multiple LLM agents or complex operational sequences.

To address these challenges, we present `llm-md`, a framework designed to bring software engineering rigor to the management of LLM interactions. At its core, `llm-md` leverages a Domain-Specific Language (DSL) embedded within Markdown, allowing users to define LLM conversations, configurations, and orchestration logic in human-readable, version-controllable text files. The project provides a command-line interface (CLI) tool, implemented in Racket, to parse, interpret, and execute these `llm-md` files.

The `llm-md` framework makes the following contributions:
1.  A **declarative DSL** that uses Markdown extensions for defining LLM context (model parameters, system prompts), user messages, agent responses, and multi-agent interaction chains.
2.  An **interpreter** that processes `llm-md` files, manages conversation state, interacts with various LLM providers, and executes embedded commands, such as file inclusions and shell operations.
3.  A **novel patch mechanism** enabling LLMs to suggest code changes in a simplified diff format, which can then be automatically applied to source files, streamlining AI-assisted development workflows.
4.  A **text-based, version-controllable approach** to LLM workflow management, promoting reproducibility, auditability, and collaboration.

This paper details the design philosophy, architecture, implementation, and capabilities of `llm-md`, demonstrating its utility through examples, including its meta-circular application in its own development and documentation.

### 2. Related Work

The challenge of managing LLM interactions has spurred the development of various tools and frameworks. Libraries like LangChain [[1]](#references) and LlamaIndex [[2]](#references) provide programmatic abstractions for building LLM applications, focusing on component chaining and data integration. While powerful, these often require significant coding effort and may not offer the same level of declarative, text-based workflow definition as `llm-md`.

Prompt engineering tools such as promptfoo [[3]](#references) focus on prompt evaluation and management, but `llm-md` aims for a broader scope of conversation orchestration. Platforms like FlowiseAI [[4]](#references) offer visual interfaces for building LLM flows, which, while user-friendly, can lack the direct versionability and text-based clarity of `llm-md`.

The concept of treating configurations and workflows as code is well-established in DevOps (Infrastructure-as-Code) [[5]](#references). `llm-md` applies a similar philosophy—"Conversations-as-Code"—to the LLM domain. The use of Markdown as a base for the DSL draws inspiration from literate programming [[6]](#references) and tools that extend Markdown for specific purposes, like Pollen [[7]](#references) (used by `llm-md` for its user documentation, as evidenced by `corpus/USER-DOCS-GUIDE.md`).

The patch mechanism in `llm-md` is inspired by tools like Aider [[8]](#references), which facilitate AI-driven code editing by processing diffs. `llm-md` adapts this by defining its own patch directive and processing simplified diff formats within its conversational flow (detailed in `conversations/patch.md`).

The choice of Racket [[9]](#references) as the implementation language is significant. Racket's strong support for language creation (DSLs, `#lang`) and its Lisp heritage make it well-suited for parsing and interpreting the structured text format of `llm-md`.

### 3. The `llm-md` Language and System Architecture

#### 3.1. DSL Design

The `llm-md` DSL is designed following principles outlined in Karsai et al.'s "Design Guidelines for Domain Specific Languages" [[10]](#references), as referenced in the project's `corpus/DSL-GUIDE.md`. It aims for simplicity, consistency, and a clear mapping from domain concepts (LLM conversations, agents, context) to language constructs.

The core syntax elements are:

*   **Context Blocks (`### context >>>`)**: These initial blocks, parsed as TOML, define global settings for the conversation, such as the LLM provider, model, temperature, system prompts, and file path aliases (e.g., `corpus/context.md` defines aliases for source files).
    ```markdown
    ### context >>>
    model = "urn:llm:anthropic:claude-3-opus-20240229"
    test-file = "llm-md/corpus/test.txt" 
    system = "You are a helpful assistant."
    ```

*   **User Messages (`### user >>> [agent-chain]`)**: Represent input from a human user. An optional agent chain specifies the sequence or pattern of AI agents to process the message.
    ```markdown
    ### user >>> code_generator >>> code_reviewer
    Write a Python function to sort a list.
    ```

*   **Agent Messages (`### agent-name >>> [agent-chain]`)**: Represent responses from an LLM or intermediate processing steps. The `agent-name` identifies the current agent, and the optional chain routes its output.
    ```markdown
    ### code_generator >>> @code_reviewer
    ```python
    def sort_list(data):
        return sorted(data)
    ```
    ```

*   **Embedded Commands (`{{@...}}`)**: Allow dynamic behavior within messages:
    *   Variable assignment and substitution: `{{@name = "World"}} Hello {{@name}}!`
    *   File inclusion: `{{@include "path/to/file.txt"}}` or using aliases `{{@src.parser.lexer}}`
    *   Shell command execution: `{{@shell $ echo "Hello from shell"}}`
    *   Patch directives: As seen in `conversations/patch.md` for applying code changes.

The DSL's Markdown base ensures readability and easy editing, while the special block syntax provides structure for LLM-specific elements.

#### 3.2. System Architecture

`llm-md` consists of several key components:

1.  **Parser**: Implemented using Racket's `parser-tools/lex` and `parser-tools/yacc` (as suggested by `corpus/parser-tools.md` and file structure `llm-md/src/parser/`). It tokenizes and parses `llm-md` files into an Abstract Syntax Tree (AST).
2.  **Interpreter**: The core engine that traverses the AST. It manages an environment for variables, processes context blocks, resolves agent chains, executes embedded commands, and interacts with LLM provider APIs.
3.  **LLM Provider Interface**: An abstraction layer for communicating with different LLM APIs (e.g., OpenAI, Anthropic). This is configurable via the context block and URNs (`urn:llm:provider:model`). The `conversations/providers.md` file shows debugging related to custom provider URNs.
4.  **Patch Application Module**: Handles the extraction and application of simplified diffs generated by LLMs for code modification tasks.
5.  **Command-Line Interface (CLI)**: The primary user interface for `llm-md`, allowing users to evaluate files, parse them, manage patches, etc. Its design principles are documented in `corpus/CLI-GUIDE.md`.

The processing flow typically involves:
*   CLI invocation with an `llm-md` file.
*   Parsing the file into an AST.
*   Interpreter initializing the environment from context blocks.
*   Sequential processing of user and agent messages.
*   For user messages, the interpreter forms a prompt (including context and previous turns) and sends it to the specified LLM agent(s).
*   The LLM's response is captured and appended to the `llm-md` file as a new agent message, or used to apply patches if specified.

### 4. Implementation Details

`llm-md` is implemented in Racket, leveraging its strengths for DSL creation and symbolic computation. The Racket Style Guide (`corpus/RACKET-GUIDE.md`) ensures code consistency.

*   **Parsing**: The parser, located in `llm-md/src/parser/`, likely uses Racket's `parser-tools` to define a lexer (`lexer.rkt`) and parser (`parser.rkt`) for the `llm-md` syntax, generating an AST (`ast.rkt`).
*   **Interpretation**: The interpreter (`llm-md/src/interpreter/`) modules handle the evaluation of the AST. `environment.rkt` manages variable scope and state. `evaluation.rkt` orchestrates the processing of messages. `commands.rkt` implements the logic for embedded commands like `{{@shell ...}}` and `{{@include ...}}`. `agents.rkt` is responsible for handling agent chain logic.
*   **LLM Interaction**: Modules under `llm-md/src/llms/` manage interactions with LLM providers. `providers.rkt` likely defines configurations for different LLMs, and `api.rkt` handles the actual API calls. The URN scheme provides a standardized way to refer to models.
*   **Patching**: The `patch.rkt` and `fix-diff.rkt` modules implement the logic for extracting simplified diffs from LLM responses and applying them using `git apply`. This feature was developed through an iterative process, as documented in `conversations/patch.md` and `conversations/customer-support.md`.

The project demonstrates a strong emphasis on documentation, with user docs generated using Pollen (`corpus/USER-DOCS-GUIDE.md`, `pollen/user-docs.html.pm`) and technical documentation using Scribble (`scribblings/`).

### 5. Use Cases and Capabilities

`llm-md` supports a variety of use cases:

*   **Structured Prompt Engineering**: Define and iterate on prompts with explicit context and parameters, all under version control.
*   **Multi-Agent Workflows**: Orchestrate conversations involving multiple LLM agents with distinct roles or models (e.g., a generator agent followed by a reviewer agent).
*   **AI-Assisted Development**: Generate code with an LLM and use the patch mechanism to apply suggested changes directly to source files. The `conversations/` directory itself, filled with `llm-md` files used for developing the tool, is a prime example of this capability (e.g., `conversations/customer-support.md` which details the implementation of the patch feature).
*   **Content Generation**: Draft and refine documents, articles, or creative pieces by interacting with LLMs in a structured manner.
*   **Knowledge Corpus Integration**: Include content from local files or shell command outputs directly into prompts, providing LLMs with relevant context dynamically. The `test.txt` file, for example, is used in `conversations/patch-test.md` as content for an LLM to rewrite.
*   **Reproducible AI Experiments**: Ensure that LLM interactions and their results can be precisely reproduced by codifying the entire process.
*   **Meta-Circular Development**: A significant aspect of `llm-md` is its use in its own development. Files in the `conversations/` directory (e.g., `cli.md`, `providers.md`, `changelog.md`) are `llm-md` files used to discuss, design, and generate code or documentation for the `llm-md` project itself. This demonstrates the power and flexibility of the framework.

For instance, `conversations/customer-support.md` outlines a user request to implement the patch feature, including references to external code (`aider`) and local source files (`{{@cli}}`, `{{@src}}`). The assistant's response then provides a Racket implementation for `src/interpreter/patch.rkt`, which would then be applied using `llm-md`'s own patch mechanism. This self-hosting or meta-circular development is a strong testament to the tool's utility.

### 6. Evaluation and Discussion

`llm-md` offers a compelling alternative to GUI-based or purely programmatic approaches for LLM interaction.
*   **Readability & Maintainability**: By using a Markdown-based syntax, `llm-md` files are inherently human-readable and easy to edit. The structure separates configuration, prompts, and responses clearly.
*   **Version Control**: Treating conversations as text files allows for robust versioning using tools like Git. This is crucial for tracking changes in prompts, configurations, and LLM-generated content over time.
*   **Expressiveness**: The DSL supports complex workflows through agent chains, variable manipulation, and integration of external system resources.
*   **Reproducibility**: Codified interactions ensure that workflows can be rerun consistently (modulo LLM stochasticity, which can be managed via temperature settings).
*   **Modularity**: The ability to define agents as external `llm-md` files promotes reuse and modular design of LLM applications.

The self-application of `llm-md` for its own development, as seen in the `conversations` directory, serves as a strong qualitative evaluation of its capabilities. For example, generating changelogs (`conversations/changelog.md`) or designing CLI features (`conversations/cli-design.md`) using the tool itself showcases its practical utility.

However, challenges remain. The reliance on a CLI might present a barrier for non-technical users. The complexity of the DSL, while powerful, requires a learning curve. Error handling and debugging in distributed agent chains can also be complex.

### 7. Future Work

The `llm-md` project has several avenues for future development, some of which are discussed in its own conversation logs:
*   **Enhanced Agent Capabilities**: Implementation of remote agents using frameworks like OCAPN and Spritely Goblins (mentioned in `conversations/cli.md`) to enable distributed, autonomous agent interactions.
*   **Graphical User Interface**: Development of a GUI or richer editor integration (e.g., for VS Code as in `conversations/vscode.md`, or a MarkText fork as in `conversations/editor.md`) to improve accessibility for non-technical users, as discussed in `conversations/training.md`.
*   **Advanced Agent Orchestration**: More sophisticated fan-out/fan-in patterns, conditional branching in agent chains, and error handling strategies for multi-agent systems.
*   **Streaming and Asynchronous Operations**: Better support for streaming LLM responses and handling long-running asynchronous tasks.
*   **Expanded Provider Support and Features**: Integration with more LLM providers and advanced features like function calling and retrieval-augmented generation (RAG).
*   **Testing and Evaluation Framework**: Tools for testing `llm-md` workflows and evaluating the quality of LLM-generated content or patches.

### 8. Conclusion

`llm-md` presents a robust and innovative framework for managing and orchestrating LLM interactions by treating them as version-controllable code. Its Markdown-based DSL, coupled with a Racket-implemented toolchain, offers a powerful alternative to existing methods, enhancing readability, reproducibility, and systematic development of complex LLM-driven applications. The unique patch mechanism and the demonstrated ability for meta-circular development highlight its practical utility. By bridging the gap between the flexibility of natural language interaction and the rigor of software engineering, `llm-md` provides a solid foundation for building the next generation of sophisticated AI agent systems.

### 9. References

1.  LangChain. [https://www.langchain.com/](https://www.langchain.com/)
2.  LlamaIndex. [https://www.llamaindex.ai/](https://www.llamaindex.ai/)
3.  Promptfoo. [https://www.promptfoo.com/](https://www.promptfoo.com/)
4.  FlowiseAI. [https://flowiseai.com/](https://flowiseai.com/)
5.  Morris, K. *Infrastructure as Code: Managing Servers in the Cloud*. O'Reilly Media, 2016.
6.  Knuth, D. E. "Literate Programming." *The Computer Journal*, 27(2), 97-111, 1984.
7.  Butterick, M. Pollen: the book is a program. [https://pollenpub.com](https://pollenpub.com)
8.  Aider - AI pair programming in your terminal. [https://aider.chat/](https://aider.chat/)
9.  Felleisen, M., et al. *Racket*. Communications of the ACM, 62(11), 74-83, 2019.
10. Karsai, G., Krahn, H., Pinkernell, C., Rumpe, B., Schindler, M., & Völkel, S. "Design Guidelines for Domain Specific Languages." arXiv preprint arXiv:1409.2378, 2014. (Referenced in `corpus/DSL-GUIDE.md`)
11. Command Line Interface Guidelines. [https://clig.dev/](https://clig.dev/) (Referenced in `corpus/CLI-GUIDE.md`)
12. `llm-md` Project Repository (assumed). *[Link to actual repository if known, e.g., Codeberg specified in `user-docs.html.pm` example]* [https://codeberg.org/anuna/llm-md](https://codeberg.org/anuna/llm-md) (from `USER-DOCS-GUIDE.md` example)
