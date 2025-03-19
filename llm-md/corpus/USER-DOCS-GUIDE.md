# User Documentation Style Guide for Pollen

## Table of Contents
1. [Purpose and Audience](#1-purpose-and-audience)
2. [Structure and Organization](#2-structure-and-organization)
3. [Content Guidelines](#3-content-guidelines)
4. [Pollen Formatting and Syntax](#4-pollen-formatting-and-syntax)
5. [Examples and Best Practices](#5-examples-and-best-practices)

## 1. Purpose and Audience

### 1.1 Purpose
This style guide establishes consistent standards for creating effective user documentation using Pollen. It provides guidelines for crafting clear, concise, and user-friendly documentation that helps users understand and utilize software products or tools efficiently.

### 1.2 Target Audience
This style guide is intended for:
- **Technical writers** creating Pollen-based documentation
- **Developers** documenting their code and features
- **Product managers** overseeing documentation strategy
- **Contributors** to open-source projects
- **Anyone** responsible for creating user documentation in Pollen

## 2. Structure and Organization

### 2.1 Documentation Structure
Effective user documentation should follow a consistent hierarchical structure:

#### 2.1.1 Document Setup and Introduction
Begin with the Pollen language declaration, followed by a descriptive title and brief overview:

```
#lang pollen
◊h1{Product Name: Short Description}

◊margin{Status information, version notes, or important contextual information}

◊p{Introductory paragraph explaining the product purpose and key benefits.}
```

#### 2.1.2 Prerequisites
List any required knowledge, software, or configuration:

```
◊h2{Prerequisites}

◊ul{
  ◊li{Required software or tools}
  ◊li{Required knowledge or skills}
  ◊li{Required configuration steps}
  ◊li{Required permissions or access}
}
```

#### 2.1.3 Main Content
Organize content in logical sections with progressive complexity:
- Conceptual overview
- Basic usage examples
- Advanced features
- Reference information

#### 2.1.4 Section Hierarchy
Use consistent heading levels to create a clear hierarchy:

```
◊h1{Main Document Title}
◊h2{Major Section}
◊h3{Subsection}
◊h4{Minor Subsection}
```

### 2.2 Content Organization

#### 2.2.1 Conceptual Hierarchy
Structure documentation content from general to specific:
- Start with broad concepts 
- Progress to specific implementations
- End with detailed examples or references

#### 2.2.2 Task-Based Organization
For procedural documentation, organize by common user tasks:

```
◊h2{Managing User Accounts}
◊h3{Creating new accounts}
◊h3{Setting permissions}
◊h3{Password management}
◊h3{Account deactivation}
```

#### 2.2.3 Visual Elements
Use diagrams and visual aids to clarify complex relationships:
- Flow diagrams for processes
- Architecture diagrams for system components
- Hierarchy charts for object relationships

```
◊figure{
  ◊img[#:src "path/to/diagram.png" #:alt "Process flow diagram showing the authentication flow"]
  ◊figcaption{Authentication Process Flow}
}
```

## 3. Content Guidelines

### 3.1 Writing Style

#### 3.1.1 Voice and Tone
- Use active voice for clarity
- Maintain a neutral, instructional tone
- Be consistent in terminology throughout the document

#### 3.1.2 Language Guidelines
- Write in clear, concise English
- Define technical terms when first introduced
- Use second person ("you") for instructions
- Use imperative mood for step-by-step procedures

Example:
```
◊p{Install the software by running the installation command.}
```

Instead of:
```
◊p{The software will be installed when the installation command is run.}
```

#### 3.1.3 Consistency
- Standardize terminology across all documentation
- Maintain consistent capitalization of product names
- Use consistent formatting for code, variables, and commands

### 3.2 Documentation-Specific Content

#### 3.2.1 Conceptual Information
When explaining concepts, include:
- Definition and purpose
- Relationship to other concepts
- Real-world analogies when helpful
- Common use cases

Example:
```
◊h3{Authentication}
◊p{Authentication is the process of verifying a user's identity. This differs from authorization, which determines what actions an authenticated user can perform. Think of authentication as checking your ID at the door, while authorization determines which rooms you can enter.}
```

#### 3.2.2 Procedural Information
When documenting procedures, clearly explain:
- Prerequisites for the task
- Step-by-step instructions
- Expected outcomes
- Potential errors and troubleshooting steps

Example:
```
◊h3{Creating a New Project}

◊p{Before starting, ensure you have:}
◊ul{
  ◊li{Installed version 2.0 or later}
  ◊li{Admin privileges to your workspace}
}

◊p{Steps:}
◊ol{
  ◊li{Navigate to the Projects dashboard}
  ◊li{Click the "New Project" button}
  ◊li{Enter a project name and description}
  ◊li{Select a template (optional)}
  ◊li{Click "Create"}
}

◊p{After completion, you'll see your new project in the dashboard.}

◊p{Troubleshooting:}
◊ul{
  ◊li{If the "New Project" button is grayed out, check your permissions}
  ◊li{If you receive an error message, ensure your project name is unique}
}
```

#### 3.2.3 Reference Information
When creating reference documentation, specify:
- Complete and accurate details
- Parameter descriptions and data types
- Return values and possible exceptions
- Examples of correct usage

Example:
```
◊h3{API Reference: createUser}

◊p{Parameters:}
◊ul{
  ◊li{◊code{username} (string): A unique identifier for the user (required)}
  ◊li{◊code{email} (string): User's email address (required)}
  ◊li{◊code{role} (string): User's role ["admin", "editor", "viewer"] (default: "viewer")}
}

◊p{Returns:}
◊ul{
  ◊li{◊code{user} (object): The created user object}
}

◊p{Exceptions:}
◊ul{
  ◊li{400: Invalid parameters}
  ◊li{409: Username already exists}
}

◊p{Example:}
◊pre{◊code[#:class "javascript"]{
createUser({
  username: "johnsmith",
  email: "john@example.com",
  role: "editor"
});
}}
```

## 4. Pollen Formatting and Syntax

### 4.1 Basic Pollen Elements

#### 4.1.1 Document Structure
Start all documentation files with the Pollen language declaration:

```
#lang pollen
```

#### 4.1.2 Headings
Use Pollen heading tags to establish hierarchy:

```
◊h1{Main Document Title}
◊h2{Major Section}
◊h3{Subsection}
◊h4{Minor Subsection}
```

#### 4.1.3 Paragraphs and Text
Format paragraphs using the paragraph tag:

```
◊p{This is a paragraph of text discussing an important concept.}
```

#### 4.1.4 Lists
Create unordered and ordered lists:

```
◊ul{
  ◊li{First bullet point}
  ◊li{Second bullet point}
  ◊li{Third bullet point with ◊strong{emphasized text}}
}

◊ol{
  ◊li{First step}
  ◊li{Second step}
  ◊li{Third step}
}
```

#### 4.1.5 Text Formatting
Use tags for text formatting:

```
◊strong{Bold text}
◊em{Italic text}
◊code{inline code}
```

#### 4.1.6 Links
Format links using the anchor tag:

```
◊a[#:href "https://example.com"]{Link text}
◊a[#:href "relative/path.html"]{Internal link}
```

### 4.2 Pollen-Specific Features

#### 4.2.1 Margin Notes
Use margin notes for supplementary information, tips, or warnings:

```
◊margin{This is a helpful tip that provides additional context.}
```

Use margin notes effectively:
- For version information or status notes
- For tips related to the main content
- For cross-references to other sections
- For important warnings or considerations

#### 4.2.2 Code Blocks
Format code examples with language-specific syntax highlighting:

```
◊pre{◊code[#:class "python"]{
def hello():
    print("Hello, world!")
}}
```

#### 4.2.3 Figures and Images
Include images with descriptive alt text:

```
◊figure{
  ◊img[#:src "path/to/image.png" #:alt "Description of the image"]
  ◊figcaption{Figure caption explaining the image}
}
```

#### 4.2.4 Block Quotes
Format block quotes for testimonials or important quoted text:

```
◊blockquote{
  This is a block quote that stands out from the main text.
  ◊footer{— Attribution}
}
```

### 4.3 Command and Code Examples

#### 4.3.1 Command Line Examples
Format command line examples with proper syntax highlighting:

```
◊margin{Make sure to run these commands from the project root directory.}

◊pre{◊code[#:class "bash"]{
raco pkg update -a && raco pkg install --auto --no-docs
raco exe -o llm-md main.rkt
}}
```

#### 4.3.2 Configuration Examples
Format configuration examples with appropriate syntax highlighting:

```
◊pre{◊code[#:class "markdown"]{
### context >>>
system_message = "You are a geography expert"
provider = "anthropic"
model = "claude-3-opus-20240229"
}}
```

#### 4.3.3 Code Samples
When showing tool-specific code, use the appropriate language class:

```
◊pre{◊code[#:class "markdown"]{
### user >>>
{{@topic = "climate change"}}
Tell me about @topic
}}
```

## 5. Examples and Best Practices

### 5.1 Pollen Documentation Examples

#### 5.1.1 Effective Introduction Example

```
#lang pollen
◊h1{llm-md: LLM conversations as flat files}

◊margin{Status: Alpha Release. The API may change significantly. ◊a[#:href "https://codeberg.org/anuna/llm-md"]{Checkout the llm-md git repo}}

◊p{llm-md provides a structured, readable way to define and manage interactions with large language models using a markdown-inspired syntax.}

◊h2{Introduction}

◊p{llm-md is a domain-specific language for defining, orchestrating, and analyzing conversations with Large Language Models. With a clean, text-based syntax that builds on familiar markdown conventions, llm-md makes it easy to create sophisticated AI interactions providing access to system and network resources, while keeping prompts and conversations clean and manageable.}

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
```

#### 5.1.2 Effective Procedure Example

```
◊h2{Installation}

◊p{To install llm-md, build the executable from source:}

◊margin{Make sure Racket is installed on your system before running these commands.}

◊pre{◊code[#:class "bash"]{
raco pkg update -a && raco pkg install --auto --no-docs
raco exe -o llm-md main.rkt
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
```

#### 5.1.3 Effective Reference Example

```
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

### 5.2 Best Practices for Pollen Documentation

#### 5.2.1 Documentation Organization
- Begin with simple concepts and progress to more complex ones
- Group related information together
- Use consistent formatting for similar elements
- Provide cross-references between related sections
- Use margin notes strategically to highlight important information

#### 5.2.2 Writing for Clarity
- Use short, clear sentences
- Break complex processes into steps
- Avoid jargon when possible; define it when necessary
- Use consistent terminology throughout
- Structure content with clear headings

Example of unclear writing:
```
◊p{The initialization of the subsystem must be completed prior to utilization of any functionality and requires proper configuration of all dependent modules.}
```

Improved version:
```
◊p{Before using any features, you must:}
◊ol{
  ◊li{Configure all dependent modules}
  ◊li{Initialize the subsystem}
}
```

#### 5.2.3 Using Margin Notes Effectively
Margin notes are a powerful Pollen feature. Use them for:
- Important warnings or cautions
- Tips and tricks
- Version-specific information
- Cross-references to related sections
- Additional context that would disrupt the main flow

Good margin note:
```
◊margin{Make sure Racket is installed on your system before running these commands.}
```

Poor margin note (too lengthy or central to understanding):
```
◊margin{To install Racket, visit racket-lang.org and download the installer for your operating system. Run the installer and follow the on-screen instructions. After installation, verify it works by running 'racket --version' in your terminal.}
```

#### 5.2.4 Code Example Best Practices
- Always include the language class for syntax highlighting
- Use consistent indentation within code blocks
- Provide context before code examples
- Explain complex or non-obvious code
- Include complete, working examples where possible

```
◊p{Here's a complete example of a multi-agent conversation:}

◊pre{◊code[#:class "markdown"]{
### context >>>
system_message = "You are specialized in data analysis."
provider = "openai"
model = "gpt-4"

### user >>> researcher
Analyze the climate data from 2000-2020.

### researcher
[Analysis of climate trends...]
}}
```

#### 5.2.5 Maintaining Documentation
- Schedule regular reviews of documentation
- Update docs when features change
- Track documentation issues in your issue tracker
- Collect and incorporate user feedback
- Version documentation alongside software releases

Example version notice:
```
◊margin{This documentation applies to llm-md version 0.1.0-alpha.}
```

### 5.3 Tool-Specific Documentation

When documenting specific tools like llm-md, include:

#### 5.3.1 Installation and Environment Setup
Document installation methods:

```
◊h2{Installation}

◊h3{Prerequisites}
◊ul{
  ◊li{Racket programming language (version 8.0+)}
  ◊li{Git version control system}
  ◊li{Internet connection for downloading dependencies}
}

◊h3{Building from Source}
◊pre{◊code[#:class "bash"]{
git clone https://codeberg.org/anuna/llm-md.git
cd llm-md
raco pkg update -a && raco pkg install --auto --no-docs
raco exe -o llm-md main.rkt
}}
```

#### 5.3.2 Configuration
Document configuration options with examples:

```
◊h2{Configuration}

◊h3{Provider Settings}
◊p{Configure your preferred LLM provider in the context section:}

◊pre{◊code[#:class "markdown"]{
### context >>>
provider = "anthropic"
model = "claude-3-opus-20240229"
temperature = 0.7
max_tokens = 1000
}}

◊margin{API keys should be set as environment variables before running llm-md.}
```

#### 5.3.3 Common Use Cases
Document typical usage patterns with examples:

```
◊h2{Common Use Cases}

◊h3{Simple Question-Answer}
◊pre{◊code[#:class "markdown"]{
### context >>>
system_message = "You are a helpful assistant."

### user >>>
What is the capital of France?

### assistant >>>
The capital of France is Paris.
}}

◊h3{Multi-Agent Analysis}
◊pre{◊code[#:class "markdown"]{
### user >>> researcher
Analyze the climate data from 2000-2020.

### researcher >>> (climate_expert >>= policy_expert)
Here's what I found in the data...
}}
```

## Conclusion

This style guide provides a comprehensive framework for creating consistent, clear, and effective user documentation using Pollen. By following these guidelines, you'll help users understand and effectively use your tools and products.

Remember that good documentation evolves alongside the products it describes. Regularly review and update your documentation to reflect new features, changes in functionality, and user feedback.
