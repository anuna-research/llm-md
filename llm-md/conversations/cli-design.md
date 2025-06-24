### context >>>
lang = "llm-md"
system = "You are an expert command line interface designer"
model = "urn:llm:anthropic:claude-sonnet-4-20250214"
parameters = { temperature = 1, max_tokens = 32000, thinking = { type = "enabled", budget_tokens = 12000 } }
cli-guide = "llm-md/corpus/CLI-GUIDE.md"
dsl-guide = "llm-md/corpus/DSL-GUIDE.md"
llm-md-docs = "docs/llm-md.txt"
root-dir = "../"
context = "llm-md/corpus/context.md"


### user >>> 

Your task is to review how we might incorporate git worktrees to parralelise our llm-md workflow;

[](https://ainativedev.io/news/how-to-parallelize-ai-coding-agents)

Here is the documentation for llm-md;

{{@docs.tech-docs-md}}

Here is our cli guide;

{{@cli-guide}}

Here is our DSL guide;

{{@dsl-guide}}



### Assistant >>>

```thinking

I'm tasked with reviewing how we might incorporate git worktrees to parallelize the llm-md workflow, based on the article from ainativedev.io and the existing documentation for llm-md.

Let's first summarize the key points from the article about parallelizing AI coding agents:

1. Parallel execution can provide both speed (completing multiple tasks in parallel) and exploration (trying different approaches to the same problem).
2. Git worktrees enable parallel development by creating multiple working directories from the same repository.
3. This approach allows different AI agents to work on different tasks or explore different solutions to the same problem simultaneously.
4. The article mentions several tools and workflows around this concept, including Claude Code, AI Code King, Async Code Agent, etc.

Now, looking at the llm-md documentation, it's a tool for defining and managing conversations with Large Language Models (LLMs) through a markdown-inspired syntax. The tool allows for:
- Agent-based conversations with multiple participants
- Orchestrating directed graphs of messages between agents
- Managing context and state
- Processing embedded commands and shell operations
- Working with various LLM providers

The CLI documentation provides guidelines for good command-line interface design, focusing on human-first design, modularity, consistency, and clear error messaging.

The DSL guide emphasizes language purpose, realization, content, and syntax design principles.

Based on this information, I need to design a CLI extension for llm-md that incorporates git worktrees to enable parallel execution of LLM conversations. This would allow users to run multiple LLM agents simultaneously, each in its own worktree, and then merge the results.

Here's my approach:

1. **Understand the current llm-md CLI structure**: The current CLI has commands like parse, evaluate, create, validate, etc. We need to integrate git worktree functionality in a way that's consistent with this structure.

2. **Define the new functionality**: We need commands for creating worktrees, assigning tasks to them, running LLM agents in parallel, and merging results.

3. **Design the CLI interface**: Following the CLI design guidelines, we'll create intuitive, human-friendly commands with appropriate options and documentation.

4. **Consider implementation details**: While we're focusing on the CLI design, we should keep in mind how this would be implemented, especially regarding integration with git and managing parallel LLM processes.

Let's design the extension:

## Command Structure

I'm thinking of adding a new top-level command called `parallel` with subcommands for managing parallel execution using git worktrees:

```
llm-md parallel [subcommand] [options]
```

Subcommands would include:
- `init`: Initialize a repository for parallel processing
- `create`: Create a new worktree with a task
- `list`: List all active worktrees and their tasks
- `run`: Run tasks in all worktrees in parallel
- `merge`: Merge completed tasks back to the main branch
- `cleanup`: Remove worktrees and temporary branches

## Detailed Command Design

### 1. Initialize for Parallel Processing

```
llm-md parallel init [--dir <directory>]
```

Options:
- `--dir <directory>`: The directory to initialize for parallel processing (defaults to current directory)

This would:
- Ensure the directory is a git repository (or initialize one if not)
- Create a configuration file for parallel processing (.llm-md-parallel.yml)
- Set up any necessary git hooks or configuration

### 2. Create a Worktree

```
llm-md parallel create [--name <name>] [--task <task-file>] [--template <template>]
```

Options:
- `--name <name>`: Name for the worktree/branch (defaults to task-NNNN)
- `--task <task-file>`: Path to a file containing the task description
- `--template <template>`: Template to use for creating the task file

This would:
- Create a new git branch for the task
- Create a new worktree for that branch
- Set up the task file in the worktree

### 3. List Worktrees

```
llm-md parallel list [--status] [--output <format>]
```

Options:
- `--status`: Show the status of each worktree (running, completed, error)
- `--output <format>`: Output format (text, json, yaml)

This would:
- List all worktrees with their names, locations, and associated tasks
- Optionally show their current status

### 4. Run Tasks in Parallel

```
llm-md parallel run [--worktrees <worktree-list>] [--max-parallel <n>] [--timeout <seconds>]
```

Options:
- `--worktrees <worktree-list>`: Comma-separated list of worktrees to run (defaults to all)
- `--max-parallel <n>`: Maximum number of parallel processes (defaults to number of CPU cores)
- `--timeout <seconds>`: Timeout for each task (defaults to no timeout)

This would:
- Start the llm-md process in each specified worktree
- Monitor progress and report results

### 5. Merge Results

```
llm-md parallel merge [--worktrees <worktree-list>] [--strategy <strategy>]
```

Options:
- `--worktrees <worktree-list>`: Comma-separated list of worktrees to merge (defaults to all)
- `--strategy <strategy>`: Merge strategy (select, combine, manual)

This would:
- Merge the results from completed worktrees back to the main branch
- Use the specified strategy to resolve conflicts

### 6. Cleanup

```
llm-md parallel cleanup [--worktrees <worktree-list>] [--force]
```

Options:
- `--worktrees <worktree-list>`: Comma-separated list of worktrees to clean up (defaults to all)
- `--force`: Force cleanup even if tasks are still running

This would:
- Remove specified worktrees and their associated branches
- Clean up any temporary files

## Example Usage

Here's how a user might use this extension:

```bash
# Initialize the repository for parallel processing
llm-md parallel init

# Create two worktrees for different approaches to the same problem
llm-md parallel create --name approach1 --task "Implement feature X using approach A"
llm-md parallel create --name approach2 --task "Implement feature X using approach B"

# List the created worktrees
llm-md parallel list

# Run the tasks in parallel
llm-md parallel run

# Check the status
llm-md parallel list --status

# Merge the results (selecting the best approach)
llm-md parallel merge --strategy select

# Clean up
llm-md parallel cleanup
```

## Considerations for Implementation

1. **Integration with git**: The commands would need to interact with git to create and manage worktrees. This might require shell commands or a git library.

2. **Task management**: There needs to be a way to define tasks and track their progress. This could be done with a simple YAML file in each worktree.

3. **Process management**: Running multiple LLM processes in parallel requires careful process management to avoid resource contention and provide proper progress reporting.

4. **Result merging**: Merging results might involve complex conflict resolution, especially if different approaches modify the same files.

5. **Error handling**: Robust error handling is crucial, as parallel processing introduces more potential failure points.

Based on this analysis, I'll now design a comprehensive CLI extension for llm-md that incorporates git worktrees for parallel processing. Let me put this together in a formal CLI specification.
```

# CLI Extension Design: Git Worktree Integration for llm-md

## Overview

This proposal outlines a CLI extension for llm-md that incorporates git worktrees to enable parallel execution of LLM agents. This integration would allow users to explore multiple approaches or complete several tasks simultaneously, improving both throughput and exploration capabilities.

## Motivation

As highlighted in the article, AI coding agents often work better in a parallel, asynchronous model:

1. **Speed** - Complete multiple tasks simultaneously rather than sequentially
2. **Exploration** - Try different approaches to the same problem in parallel
3. **Resource Utilization** - Make better use of available compute and API capacity

Git worktrees provide an ideal mechanism for this parallelization, offering:
- Isolated working directories with shared repository history
- Built-in versioning and merge capabilities
- Standard workflows familiar to developers

## Command Structure

I propose adding a new top-level command `worktree` to the llm-md CLI with several subcommands:

```
llm-md worktree <subcommand> [options] [arguments]
```

### Subcommands

#### 1. Create a Worktree

```
llm-md worktree create [--name <name>] [--base <base-branch>] [--template <template>] [<directory>]
```

**Options:**
- `--name <name>`: Branch name for the worktree (defaults to generated name)
- `--base <base-branch>`: Base branch to create from (defaults to current branch)
- `--template <template>`: Initialize with template (basic, coding, creative)
- `<directory>`: Path for the new worktree (defaults to name in parent directory)

**Example:**
```bash
llm-md worktree create feature-login --template coding ./worktrees/login
```

#### 2. List Worktrees

```
llm-md worktree list [--status] [--output <format>]
```

**Options:**
- `--status`: Include execution status of LLM processes
- `--output <format>`: Output format (text, json)

**Example:**
```bash
llm-md worktree list --status --output json
```

#### 3. Run Tasks in Parallel

```
llm-md worktree run [--worktrees <dirs>] [--max-parallel <n>] [--provider <provider>] [--model <model>]
```

**Options:**
- `--worktrees <dirs>`: Comma-separated list of worktrees to process
- `--max-parallel <n>`: Maximum number of parallel processes
- `--provider <provider>`: Override the LLM provider
- `--model <model>`: Override the LLM model

**Example:**
```bash
llm-md worktree run --max-parallel 3 --provider anthropic
```

#### 4. Compare Results

```
llm-md worktree compare <worktree1> <worktree2> [--output <file>]
```

**Options:**
- `--output <file>`: Save comparison to file

**Example:**
```bash
llm-md worktree compare ./approach-a ./approach-b --output comparison.md
```

#### 5. Merge Results

```
llm-md worktree merge <worktree> [--strategy <strategy>]
```

**Options:**
- `--strategy <strategy>`: Merge strategy (ours, theirs, interactive)

**Example:**
```bash
llm-md worktree merge ./feature-complete --strategy interactive
```

#### 6. Clean Up

```
llm-md worktree clean [--worktrees <dirs>] [--force]
```

**Options:**
- `--worktrees <dirs>`: Worktrees to remove
- `--force`: Force cleanup of running tasks

**Example:**
```bash
llm-md worktree clean --worktrees ./old-approach,./test-run
```

## Usage Examples

### Exploring Multiple Approaches

```bash
# Create worktrees for different approaches
llm-md worktree create --name approach-a
llm-md worktree create --name approach-b

# Create task files in each worktree
echo "### user
Create a REST API using Express.js" > approach-a/task.md

echo "### user
Create a REST API using Fastify" > approach-b/task.md

# Run tasks in parallel
llm-md worktree run

# Compare results
llm-md worktree compare approach-a approach-b --output comparison.md

# Merge the chosen approach
llm-md worktree merge approach-a
```

### Parallel Task Execution

```bash
# Create worktrees for different tasks
llm-md worktree create task1 --template coding
llm-md worktree create task2 --template coding
llm-md worktree create task3 --template coding

# Edit the task files in each worktree with specific instructions

# Run all tasks in parallel
llm-md worktree run --max-parallel 3

# Merge all completed tasks
for dir in task1 task2 task3; do
  llm-md worktree merge $dir
done

# Clean up
llm-md worktree clean
```

## Implementation Considerations

1. **Git Integration**: Uses the git command-line tool via subprocess calls to manage worktrees

2. **Process Management**: 
   - Spawns and monitors separate llm-md processes for each worktree
   - Provides real-time status updates during parallel execution
   - Handles resource allocation to prevent API rate limiting

3. **Result Management**:
   - Standardized output format for easy comparison
   - Integrated diff and merge capabilities
   - Option to generate summaries of different approaches

4. **Configuration**:
   - Worktree-specific configurations for different providers/models
   - Global settings for parallel execution parameters

## Benefits

1. **Exploration**: Try multiple solutions simultaneously, comparing different approaches

2. **Efficiency**: Better utilization of available compute and API capacity

3. **Organization**: Clear separation of tasks in different directories

4. **Collaboration**: Multiple team members can review different approaches

5. **Version Control**: Built-in history and auditability through git

## Future Extensions

1. **Templates**: Pre-configured templates for common parallel workflows

2. **Web Interface**: Visual comparison and management of parallel worktrees

3. **Resource Optimization**: Smart scheduling based on task priority and resource availability

4. **Automated Evaluation**: Objective comparison of results based on metrics

This extension maintains the existing CLI philosophy of llm-md while adding powerful parallelization capabilities that align with modern AI-assisted development workflows.

### user >>>

Ok, but how can we incoporate this into our agent-chain flow?

{{@src.readme}}


### Assistant >>>

```thinking

Let me analyze how to best incorporate git worktrees into the agent-chain flow of llm-md. Based on the provided repository structure and the agent-chain concept in llm-md, I need to design a solution that:

1. Leverages the existing agent system in llm-md
2. Integrates git worktrees for parallel execution
3. Maintains the DSL philosophy and CLI design principles

From the documentation, I understand that llm-md already has an agent system with:
- Agent state management
- Agent chain interpretation
- Fan-out, fan-in, and sequential operations
- Agent context and history tracking

The goal is to extend this to work across git worktrees, enabling parallel execution of agent chains.

## Integration Approach

The key insight is that we need to bridge two levels of parallelism:

1. **Agent-level parallelism** - Already supported by llm-md through fan-out operations
2. **Process-level parallelism** - What we want to add with git worktrees

Here's how I envision the integration:

### 1. Extend the Agent Model

Create a new concept of a "distributed agent" that can operate across worktrees. This would be a higher-level abstraction that coordinates work across multiple physical worktrees.

```racket
;; In types.rkt - Add a new struct for distributed agents
(struct distributed-agent (id coordinator-agent worker-agents)
  #:extra-constructor-name make-distributed-agent)
```

### 2. Worktree-Aware Operations

Extend the existing fan-out, fan-in, and sequential operations to be aware of worktrees:

```racket
;; In agents.rkt - Extend the fan-out operation
(define (interpret-fan-out-chain chain env)
  (let* ([source (fan-out-chain-source chain)]
         [targets (fan-out-chain-targets chain)]
         [source-agent (interpret-agent-element source env)])
    ;; Check if this is a distributed operation
    (if (distributed-operation? env)
        (distribute-fan-out source-agent targets env)
        (regular-fan-out source-agent targets env))))

;; New function for distributed fan-out
(define (distribute-fan-out source-agent targets env)
  (for/list ([target targets])
    (let* ([target-agent (interpret-agent-element target env)]
           [worktree (allocate-worktree target-agent env)])
      ;; Create a task file in the worktree
      (create-task-file target-agent source-agent worktree)
      ;; Queue for parallel execution
      (queue-worktree-task worktree)
      ;; Return a reference to the distributed task
      (make-distributed-task target-agent worktree))))
```

### 3. CLI Commands for Worktree Management

Implement the CLI commands as described in my previous response:

```
llm-md worktree create [--name <name>] [--base <base-branch>] [--template <template>] [<directory>]
llm-md worktree list [--status] [--output <format>]
llm-md worktree run [--worktrees <dirs>] [--max-parallel <n>] [--provider <provider>] [--model <model>]
llm-md worktree compare <worktree1> <worktree2> [--output <file>]
llm-md worktree merge <worktree> [--strategy <strategy>]
llm-md worktree clean [--worktrees <dirs>] [--force]
```

### 4. Distributed Execution Engine

Create a new module `distributed.rkt` that handles the distributed execution:

```racket
;; In distributed.rkt
(define (queue-worktree-task worktree)
  ;; Add task to execution queue
  (hash-set! execution-queue worktree 'pending))

(define (run-parallel-tasks max-parallel)
  ;; Execute tasks in parallel up to max-parallel
  (let ([pending-tasks (filter (lambda (kv) (eq? (cdr kv) 'pending)) 
                              (hash->list execution-queue))])
    (for/list ([task (take pending-tasks max-parallel)])
      (let ([worktree (car task)])
        (hash-set! execution-queue worktree 'running)
        (thread (lambda () 
                 (execute-worktree-task worktree)
                 (hash-set! execution-queue worktree 'completed)))))))

(define (execute-worktree-task worktree)
  ;; Run llm-md in the worktree directory
  (system (format "cd ~a && llm-md run task.md" worktree)))
```

### 5. Result Collection and Merging

Implement functions to collect and merge results from distributed tasks:

```racket
;; In distributed.rkt
(define (collect-results distributed-tasks)
  (for/list ([task distributed-tasks])
    (let* ([worktree (distributed-task-worktree task)]
           [agent (distributed-task-agent task)]
           [result-file (format "~a/result.md" worktree)])
      (if (file-exists? result-file)
          (let ([content (file->string result-file)])
            (make-agent-result agent content))
          (make-agent-result agent "Task failed or not completed")))))

(define (merge-results results target-branch strategy)
  (case strategy
    [(select) (merge-select-strategy results target-branch)]
    [(combine) (merge-combine-strategy results target-branch)]
    [(interactive) (merge-interactive-strategy results target-branch)]
    [else (error "Unknown merge strategy")]))
```

### 6. Extended DSL Syntax

Extend the llm-md DSL to support distributed operations:

```
## user
Define a distributed task to implement authentication

## distributed-agent auth-implementation >>> 
Implement user authentication with the following requirements:
1. Support email/password login
2. Support OAuth with Google and GitHub
3. Implement password reset flow

## auth-implementation::approach-a >>= (in-worktree)
Write the authentication module using JWT and Express.js

## auth-implementation::approach-b >>= (in-worktree)
Write the authentication module using session cookies and Passport.js
```

The `(in-worktree)` directive indicates that this branch of the agent chain should be executed in a separate worktree.

## Implementation Plan

1. Create a new module `src/interpreter/distributed.rkt` for distributed execution
2. Extend `src/interpreter/agents.rkt` to support distributed operations
3. Extend `src/parser/ast.rkt` with new AST nodes for distributed operations
4. Update `src/parser/parser.rkt` to parse the extended syntax
5. Implement the CLI commands in a new file `src/cli/worktree.rkt`
6. Update `src/cli.rkt` to include the new worktree commands

## Example Usage Scenarios

### Scenario 1: Exploring Different Implementations

```
### user
Let's explore different ways to implement a login system

## distributed-agent login-system >>> 
We need to create a login system with these requirements:
- Email/password authentication
- OAuth integration
- Remember me functionality
- CSRF protection

## login-system::jwt-approach >>= (in-worktree "./approaches/jwt")
Implement the login system using JWT tokens

## login-system::session-approach >>= (in-worktree "./approaches/session")
Implement the login system using server-side sessions
```

Command:
```bash
llm-md worktree run --max-parallel 2
llm-md worktree compare ./approaches/jwt ./approaches/session
```

### Scenario 2: Parallel Feature Development

```
## distributed-agent feature-team >>>
Let's implement several features in parallel

## feature-team::user-profile >>= (in-worktree "./features/profile")
Implement a user profile page with edit capabilities

## feature-team::notifications >>= (in-worktree "./features/notifications")
Implement a notification system with read/unread status

## feature-team::dashboard >>= (in-worktree "./features/dashboard")
Implement a user dashboard with activity summary
```

Command:
```bash
llm-md worktree run --max-parallel 3
llm-md worktree merge ./features/profile
llm-md worktree merge ./features/notifications
llm-md worktree merge ./features/dashboard
```

Let me now formalize this integration into a comprehensive command line interface specification.
```

# Integrating Git Worktrees with llm-md Agent Chains

## Overview

This proposal outlines how to extend llm-md to leverage git worktrees for parallel agent execution, enabling both higher throughput and exploration of alternative approaches.

## Design Philosophy

The integration follows these principles:
1. **Maintain current DSL semantics** - Preserve the existing agent chain syntax
2. **Extend rather than modify** - Add new capabilities without breaking existing workflows
3. **Scalable architecture** - Support from simple to complex parallel scenarios
4. **Intuitive CLI design** - Follow human-first design principles

## Command Interface

I propose adding a new `worktree` command to llm-md with several subcommands:

```
llm-md worktree <subcommand> [options] [arguments]
```

### Core Subcommands

#### 1. Create Worktree

```
llm-md worktree create [--name <name>] [--from <md-file>] [--agent <agent-id>] [<directory>]
```

**Options:**
- `--name <name>`: Branch name for the worktree (default: auto-generated)
- `--from <md-file>`: Source llm-md file to use as template
- `--agent <agent-id>`: Extract specific agent's conversation chain
- `<directory>`: Target directory (default: ./worktrees/<name>)

**Example:**
```bash
llm-md worktree create --from main.md --agent auth-service ./worktrees/auth
```

#### 2. Run Parallel Tasks

```
llm-md worktree run [--dirs <directories>] [--max <num>] [--provider <provider>] [--model <model>]
```

**Options:**
- `--dirs <directories>`: Comma-separated list of worktree directories
- `--max <num>`: Maximum parallel processes (default: CPU cores)
- `--provider <provider>`: Override LLM provider
- `--model <model>`: Override LLM model

**Example:**
```bash
llm-md worktree run --max 3 --provider anthropic
```

#### 3. Status Reporting

```
llm-md worktree status [--watch] [--output <format>]
```

**Options:**
- `--watch`: Continuously update status (like `watch` command)
- `--output <format>`: Output format (text, json, yaml)

**Example:**
```bash
llm-md worktree status --watch
```

#### 4. Compare and Merge

```
llm-md worktree compare <dir1> <dir2> [--output <file>]
llm-md worktree merge <directory> [--strategy <strategy>]
```

**Options:**
- `--output <file>`: Save comparison to file
- `--strategy <strategy>`: Merge strategy (ours, theirs, interactive)

**Example:**
```bash
llm-md worktree compare ./approach-a ./approach-b --output comparison.md
llm-md worktree merge ./approach-a
```

## Integration with Agent Chains

The real power comes from integrating worktrees with llm-md's agent chain functionality. I propose two approaches:

### 1. Explicit Worktree Directives

Extend the DSL with a new `(in-worktree)` directive:

```markdown
## agent1 >>> 
Process this in the main branch

## agent2 >>= (in-worktree)
Process this in a separate worktree

## agent3 >>= (in-worktree "./custom-path")
Process this in a specific worktree path
```

This allows specific agent chains to execute in separate worktrees.

### 2. Distributed Agent Pattern

Introduce a "distributed agent" concept that spans multiple worktrees:

```markdown
## distributed-agent implementation-team >>>
We need to implement a user authentication system

## implementation-team::approach-a >>= (in-worktree)
Implement using JWT and stateless authentication

## implementation-team::approach-b >>= (in-worktree)
Implement using session cookies and Redis
```

The parser would recognize this pattern and automatically create the necessary worktree structure.

## Implementation Architecture

This extension would require modifications to several components:

1. **Parser Enhancement**
   - Add syntax for worktree directives
   - Extend AST to represent distributed operations

2. **Agent System Extension**
   - Modify agent chain interpreter to handle distributed execution
   - Add worktree-aware variants of fan-out and fan-in operations

3. **Process Management**
   - Add components for spawning and monitoring llm-md processes
   - Implement status tracking and resource management

4. **Git Integration**
   - Add utility functions for git worktree operations
   - Implement merge strategies for combining results

## Example Workflow

```bash
# Create an initial llm-md file with distributed agents
cat > project.md << 'EOF'
## context >>>
system_message = "You are a coding assistant focused on code quality and best practices."

### user
Design a REST API for a todo app with these approaches:
1. Express/MongoDB
2. FastAPI/PostgreSQL

## distributed-agent api-design >>>
I'll design both API approaches with attention to best practices.

## api-design::express >>= (in-worktree)
Design the Express.js and MongoDB implementation

## api-design::fastapi >>= (in-worktree)
Design the FastAPI and PostgreSQL implementation
EOF

# Process the file to create worktrees
llm-md worktree create --from project.md --agent api-design::express ./worktrees/express
llm-md worktree create --from project.md --agent api-design::fastapi ./worktrees/fastapi

# Run both implementations in parallel
llm-md worktree run

# Compare the results
llm-md worktree compare ./worktrees/express ./worktrees/fastapi --output comparison.md

# Choose one approach and merge it
llm-md worktree merge ./worktrees/express
```

## Benefits

1. **Increased Throughput**: Run multiple LLM tasks simultaneously
2. **Exploration**: Compare different approaches to the same problem
3. **Organization**: Clear separation of work into isolated directories
4. **Version Control**: Leverage git's powerful branching and merging

## Future Extensions

1. **Automated Testing**: Run tests against multiple implementations
2. **Interactive Comparison**: Web UI for comparing approaches
3. **Result Analytics**: Score different approaches on metrics
4. **CI/CD Integration**: Automate parallel exploration in pipelines

This design maintains the simplicity and power of llm-md while adding significant parallel processing capabilities through git worktrees.

### user >>>

This is still too confusing.

We need an abstraction that can either work inside the agent-chain, or in as a subcommand from the cli.

Refer to;

{{@docs.tech-docs-md}}


### Assistant >>>

```thinking

You're right, I think my previous approach was too complex. Let's simplify the design and make it more focused.

Based on your feedback, I need to:
1. Create a simpler abstraction that works both in the agent-chain flow and as a CLI subcommand
2. Focus on the core functionality of git worktrees for parallel LLM executions
3. Design something that fits naturally with the existing llm-md command structure

The article's core idea is that git worktrees allow multiple instances of an LLM to work on the same codebase in parallel, either exploring different approaches to the same problem or working on different tasks simultaneously.

Let me think about the core functionality we need:

1. A way to create and manage git worktrees
2. A way to execute llm-md commands in these worktrees
3. A way to compare and merge results

Let's design a simpler approach that focuses on the essential functionality.

## Core Commands

I think we should add a single `worktree` command with essential subcommands:

```
llm-md worktree <subcommand> [options]
```

Essential subcommands:
- `create`: Create a new git worktree
- `run`: Run llm-md in one or more worktrees
- `list`: List existing worktrees
- `merge`: Merge a worktree back into the main branch

These four operations cover the basic workflow for parallel execution.

## Command Designs

### 1. Create a Worktree

```
llm-md worktree create [--name <name>] [--prompt <prompt-text>] [<directory>]
```

This creates a new git worktree with:
- A branch named `<name>` (defaults to a generated name like `worktree-1`)
- A directory at `<directory>` (defaults to `./<name>`)
- Optionally adds a user prompt to start the conversation

Example:
```bash
llm-md worktree create --name approach-a --prompt "Solve the problem using functional programming"
```

This would:
1. Create a git branch named "approach-a"
2. Create a worktree for that branch at "./approach-a"
3. Create an llm-md file in that directory with the specified prompt

### 2. Run in Worktrees

```
llm-md worktree run [--all | --name <name>] [--parallel <n>] [<other-llm-md-options>]
```

This runs llm-md in one or more worktrees:
- `--all`: Run in all worktrees
- `--name <name>`: Run in the specified worktree
- `--parallel <n>`: Maximum number of parallel processes
- Additional options are passed to the llm-md command

Example:
```bash
llm-md worktree run --all --parallel 3 --provider anthropic
```

This would:
1. Find all worktrees
2. Run `llm-md evaluate task.md --provider anthropic` in each worktree
3. Limit parallel execution to 3 processes

### 3. List Worktrees

```
llm-md worktree list [--status]
```

This lists all worktrees:
- `--status`: Show execution status (completed, running, pending)

Example:
```bash
llm-md worktree list --status
```

Output:
```
Worktree    Directory      Status     Branch
approach-a  ./approach-a   Completed  approach-a
approach-b  ./approach-b   Running    approach-b
task-1      ./task-1       Pending    task-1
```

### 4. Merge Worktree

```
llm-md worktree merge <name> [--strategy <strategy>]
```

This merges a worktree back into the main branch:
- `<name>`: The worktree to merge
- `--strategy`: Git merge strategy (e.g., ours, theirs)

Example:
```bash
llm-md worktree merge approach-a
```

This would:
1. Switch to the main branch
2. Merge the "approach-a" branch
3. Handle conflicts based on the strategy

## Integration with Agent Chain

For agent-chain integration, we can add a new command in the llm-md DSL:

```
{{worktree create --name <name> --prompt <prompt>}}
```

This would allow an agent to create a new worktree from within an llm-md file, with a different agent working in that worktree.

Similarly:

```
{{worktree run --all}}
{{worktree merge approach-a}}
```

This allows for orchestrating parallel workstreams from within an agent chain.

## Workflow Example

Here's a simplified workflow:

```bash
# Create a main task.md file
llm-md create main-task.md

# Edit main-task.md to set up the problem

# Create worktrees for different approaches
llm-md worktree create --name approach-a --prompt "Solve using approach A"
llm-md worktree create --name approach-b --prompt "Solve using approach B"

# Run both approaches in parallel
llm-md worktree run --all --parallel 2

# Check status
llm-md worktree list --status

# Compare results (view the files or use git diff)
git diff approach-a approach-b

# Choose the best approach and merge it
llm-md worktree merge approach-a
```

This simplified design focuses on the core functionality of parallel execution with git worktrees, is consistent with the existing command structure, and should be easy to understand and use.
```

# Git Worktree Integration for llm-md

## Summary

I recommend implementing a simplified `worktree` subcommand for llm-md that leverages git worktrees to enable parallel execution of LLM agents. This approach allows running multiple LLM conversations simultaneously, either exploring different solutions to the same problem or tackling different tasks in parallel.

## Command Structure

```
llm-md worktree <subcommand> [options]
```

### Proposed Subcommands

#### 1. Create a Worktree

```
llm-md worktree create [--branch <branch>] [--from <file>] [<directory>]
```

**Options:**
- `--branch <branch>`: Name of the git branch (defaults to auto-generated name)
- `--from <file>`: Copy an existing llm-md file as starting point
- `<directory>`: Location for the worktree (defaults to `./worktrees/<branch>`)

**Example:**
```bash
# Create a new worktree for exploring an alternative approach
llm-md worktree create --branch functional-approach --from main-solution.md
```

#### 2. Run in Worktrees

```
llm-md worktree run [--all | --worktrees <dirs>] [--parallel <n>] [--options <opts>]
```

**Options:**
- `--all`: Run in all worktrees
- `--worktrees <dirs>`: Comma-separated list of specific worktrees to run
- `--parallel <n>`: Maximum parallel processes (default: available CPU cores)
- `--options <opts>`: Options to pass to llm-md evaluation (provider, model, etc.)

**Example:**
```bash
# Run all worktrees in parallel with specific provider
llm-md worktree run --all --parallel 3 --options "--provider anthropic"
```

#### 3. List Worktrees

```
llm-md worktree list [--status]
```

**Options:**
- `--status`: Show execution status of each worktree

**Example:**
```bash
llm-md worktree list --status
```

#### 4. Merge Worktree

```
llm-md worktree merge <directory> [--strategy <strategy>]
```

**Options:**
- `--strategy <strategy>`: Git merge strategy (ours, theirs, recursive, etc.)

**Example:**
```bash
llm-md worktree merge ./worktrees/functional-approach
```

## Implementation Strategy

1. **Git Integration**: Use subprocess calls to git for worktree operations
2. **Process Management**: Spawn separate llm-md processes for each worktree
3. **State Tracking**: Simple JSON file in each worktree to track execution status
4. **Command Interface**: Extend llm-md CLI with the new worktree subcommand

## Integration with Agent Chains

To support worktrees within agent chains, add a shell command pattern:

```markdown
### user
Let's explore multiple approaches to this problem

### assistant
I'll explore two different approaches:

{{!! $ llm-md worktree create --branch approach-a}}
{{!! $ llm-md worktree create --branch approach-b}}

Now let's run both in parallel:

{{!! $ llm-md worktree run --all --parallel 2}}
```

## Usage Example

Here's a complete workflow example:

```bash
# 1. Start with a problem description
llm-md create problem.md
echo "Design a REST API for a todo app" >> problem.md

# 2. Create worktrees for different approaches
llm-md worktree create --branch express-mongo --from problem.md
llm-md worktree create --branch fastapi-postgres --from problem.md

# 3. Edit the approach-specific files
echo "Implement using Express and MongoDB" >> worktrees/express-mongo/problem.md
echo "Implement using FastAPI and PostgreSQL" >> worktrees/fastapi-postgres/problem.md

# 4. Run both approaches in parallel
llm-md worktree run --all --parallel 2

# 5. Compare the results
git diff express-mongo fastapi-postgres

# 6. Merge the preferred approach
llm-md worktree merge worktrees/express-mongo
```

## Benefits

1. **Exploration**: Run multiple LLM approaches in parallel to explore solution space
2. **Efficiency**: Better utilize available compute and API capacity
3. **Organization**: Keep different approaches or tasks cleanly separated
4. **Integration**: Leverages existing git workflows familiar to developers
5. **Simplicity**: Focused design with minimal new concepts to learn

This approach provides the parallelization benefits described in the article while maintaining a simple, consistent interface that fits naturally with llm-md's existing command structure.

### user >>>

Would it not be better to implicitly create worktrees based on the context of the llm-md file?

for example, when using the fan-out operator in the agent chain?


### Assistant >>>

```thinking

This is a good suggestion. Rather than having separate CLI commands for managing worktrees, we could have the llm-md interpreter automatically create worktrees when it encounters fan-out operations in the agent chain. This would be more integrated with the existing agent chain concept and potentially more intuitive to use.

Let's think about how this would work:

1. When the interpreter encounters a fan-out operation in an agent chain, it could automatically create git worktrees for each target agent.
2. Each target agent would then execute in its own worktree.
3. When the fan-in operation is used, the results from each worktree could be merged back.

This is a more elegant solution as it leverages the existing agent chain syntax and semantics, making the parallelization implicit rather than explicit.

Let me sketch how this would work:

### Implicit Worktree Creation with Fan-out/Fan-in

When llm-md encounters a fan-out operation like:

```markdown
### user
Let's solve this problem

### agent1 >>= agent2 agent3 agent4
Here's a problem to solve...
```

The interpreter would:

1. Create git worktrees for `agent2`, `agent3`, and `agent4`
2. Copy the prompt from `agent1` to each worktree
3. Execute each agent in its own worktree in parallel
4. When execution completes, the results would be available in the worktrees

Similarly, for a fan-in operation:

```markdown
### agent2 agent3 agent4 =>> agent5
```

The interpreter would:
1. Wait for all source agents to complete
2. Merge the git worktrees back to the main branch
3. Provide the collected results to `agent5`

### Implementation Approach

To implement this, we would need to:

1. Modify the agent chain interpreter to detect fan-out and fan-in operations
2. Add git worktree management code to create/delete/merge worktrees
3. Add parallel execution capabilities to run multiple agent chains simultaneously
4. Implement result collection and merging for fan-in operations

### Configuration Options

We might want to add some configuration options in the context section:

```markdown
### context >>>
[worktree]
enabled = true
parallel_limit = 4
auto_merge = true
```

### CLI Support

We could still provide CLI commands for inspecting and managing worktrees:

```
llm-md worktree list
llm-md worktree prune
```

But the creation and execution would be handled implicitly by the agent chain interpreter.

This approach has several advantages:

1. **Seamless integration** with the existing agent chain syntax
2. **Declarative parallelism** - you just express what you want to happen in parallel
3. **Consistent mental model** - the fan-out/fan-in operators already suggest parallel execution

It does have some challenges too:

1. **Implementation complexity** - we need to carefully handle git operations
2. **Error handling** - failures in worktrees need to be properly reported
3. **Resource management** - need to limit parallel execution based on available resources

Let me craft a response that proposes this approach.
```

# Integrating Git Worktrees with llm-md Agent Chains

You've raised an excellent point. Instead of creating a separate CLI command structure, we can take advantage of llm-md's existing agent chain semantics to implicitly manage git worktrees. This approach would be more elegant and intuitive.

## Implicit Worktree Creation with Fan-Out Operations

The fan-out operator (`>>=`) already conceptually represents parallel execution paths. We can leverage this by having the interpreter automatically create git worktrees when it encounters fan-out operations:

```markdown
### user
Let's explore multiple implementations of a sorting algorithm

### designer >>= implementationA implementationB implementationC
Design three different sorting algorithms:
1. A quick sort implementation
2. A merge sort implementation 
3. A heap sort implementation
```

When the interpreter processes this, it would:

1. Automatically create a git worktree for each target agent (implementationA, implementationB, implementationC)
2. Execute each agent's task in its own worktree in parallel
3. Continue execution in each worktree independently

## Fan-In for Result Collection

Similarly, the fan-in operator (`=>>`) can be used to merge results:

```markdown
### implementationA implementationB implementationC =>> evaluator
```

This would:
1. Wait for all parallel executions to complete
2. Collect the results from each worktree
3. Present them to the evaluator agent
4. Optionally merge the git worktrees back to main

## Configuration in Context

To control this behavior, we could add configuration in the context section:

```markdown
### context >>>
[worktree]
enabled = true
max_parallel = 4
worktree_dir = "./worktrees"
auto_merge = false
```

## Implementation Details

This approach would require:

1. Enhancing the agent chain interpreter to detect fan-out/fan-in operations and manage git worktrees
2. Adding parallel execution capabilities to run multiple llm-md processes
3. Implementing result collection and merging for fan-in operations

## Benefits of This Approach

1. **Natural integration** with existing llm-md syntax
2. **Implicit parallelism** without adding new syntax
3. **Declarative workflow** - just express what should happen in parallel
4. **Reduced cognitive load** - no separate CLI commands to learn

## CLI Support

We could still provide minimal CLI commands for inspection and management:

```
llm-md worktree list      # List active worktrees
llm-md worktree prune     # Clean up unused worktrees
```

But the core creation and execution would be handled implicitly by the interpreter.

## Example Workflow

Here's how a complete workflow might look:

```markdown
### context >>>
[worktree]
enabled = true
max_parallel = 3

### user
Implement a RESTful API for a todo application

### architect >>= backendA backendB
Design two different backend implementations:
1. Express.js with MongoDB
2. FastAPI with PostgreSQL

### backendA
# This runs in worktree backendA
# Implementing Express.js + MongoDB solution...

### backendB
# This runs in worktree backendB
# Implementing FastAPI + PostgreSQL solution...

### backendA backendB =>> reviewer
# This collects results from both worktrees
Let me review both implementations and compare them...
```

This approach maintains the power of git worktrees for parallel execution while preserving the elegant, declarative syntax of llm-md agent chains.

### user >>>

