# LLM-MD Formal Language Specification

**Version:** 0.1.0-alpha
**Authors:** Anuna Research
**Date:** 2025-11-17

---

## Abstract

This document provides a formal specification of LLM-MD (Large Language Model Markdown), a domain-specific language for defining, executing, and version-controlling conversations between AI agents. The specification includes the complete syntax (lexical and grammatical structure) and semantics (execution behavior) using formal notation systems including BNF, operational semantics, and denotational semantics.

---

## Table of Contents

1. [Introduction](#1-introduction)
2. [Lexical Structure](#2-lexical-structure)
3. [Syntactic Grammar](#3-syntactic-grammar)
4. [Abstract Syntax Tree](#4-abstract-syntax-tree)
5. [Type System](#5-type-system)
6. [Operational Semantics](#6-operational-semantics)
7. [Agent Chain Semantics](#7-agent-chain-semantics)
8. [Environment and State](#8-environment-and-state)
9. [Tool System Semantics](#9-tool-system-semantics)
10. [Examples](#10-examples)

---

## 1. Introduction

### 1.1 Purpose

LLM-MD is a markdown-based DSL designed for:
- **Declarative specification** of multi-agent AI conversations
- **Version control** of AI workflows as plain text
- **Composable agent orchestration** through chain operators
- **Integration** with external systems via shell commands and tools
- **Code generation and patching** with structured diff formats

### 1.2 Design Principles

1. **Plain text first**: All specifications are valid Markdown
2. **Composability**: Agents can be defined inline or imported from files/URLs
3. **Deterministic execution**: Given the same input and environment, produce consistent results
4. **Observable state**: All state changes are explicit and traceable
5. **Provider agnostic**: Abstract over LLM provider implementations

### 1.3 Notation Conventions

- `⟦·⟧`: Denotational semantics (meaning function)
- `⟨·, ·⟩ → ⟨·, ·⟩`: Operational semantics (state transitions)
- `⊢`: Judgment (typing or evaluation relation)
- `∈`: Set membership
- `::=`: Grammar production rule
- `ε`: Empty/null production
- `σ`: Environment/state
- `τ`: Type
- `*`: Kleene star (zero or more)
- `+`: Positive closure (one or more)
- `?`: Optional (zero or one)
- `|`: Alternation

---

## 2. Lexical Structure

### 2.1 Character Classes

```
Σ ::= {all Unicode code points}
```

**Character Sets:**
```
Letter     ::= [a-zA-Z]
Digit      ::= [0-9]
Whitespace ::= ' ' | '\t'
Newline    ::= '\n' | '\r' | '\r\n'
IdentChar  ::= Letter | Digit | '_' | '-' | '.'
```

### 2.2 Tokens

**Syntax Tokens (no value):**
```
NEWLINE              → '\n' | '\r' | '\r\n'
DOUBLE-NEWLINE       → NEWLINE NEWLINE
MESSAGE-DELIMITER    → '###'
FAN-OUT             → '>>='
FAN-IN              → '=>>'
SEQUENTIAL-FLOW     → '>>>'
AGENT-LOOP          → '!>>'
LEFT-PAREN          → '('
RIGHT-PAREN         → ')'
LEFT-BRACE          → '{'
RIGHT-BRACE         → '}'
LINK-START          → '['
LINK-END            → ']('
IMAGE-START         → '!['
COMMAND-START       → '{{'
COMMAND-END         → '}}'
FORCE-MODIFIER      → '!!'
PENDING-RESPONSE    → Whitespace+ '??'
COMMENT-START       → ';;'
ESCAPED-TEXT        → '```'
COLON               → ':'
STRING-DELIMITER    → '"'
EQUALS              → '='
DOLLAR              → '$'
PLACEHOLDER         → '_'
PIPE-OP             → '|>'
SOFT-PIPE-OP        → '||>'
```

**Control Keywords:**
```
RETURN-KEYWORD      → '@return'
BREAK-KEYWORD       → '@break'
CONTINUE-KEYWORD    → '@continue'
INPUT-KEYWORD       → '@input'
EVAL-KEYWORD        → 'eval!'
```

**Scope Keywords:**
```
SCOPE-KEYWORD       → 'global' | 'session' | 'agent' | 'local'
```

**Value Tokens:**
```
TEXT            ::= IdentChar+
URI             ::= Scheme ':' '//' Authority Path ('?' Query)? ('#' Fragment)?
PATH            ::= ('./' | '../' | '/') (IdentChar | '/')*
VARIABLE-NAME   ::= '@' IdentChar+
```

### 2.3 Lexical Analysis

**Lexer Function:** `lex: Σ* → Token*`

The lexer performs maximal munch tokenization with the following precedence (highest to lowest):

1. Keywords (reserved words)
2. Multi-character operators (`>>=`, `>>>`, `=>>`, `!>>`, `||>`, `|>`)
3. Command delimiters (`{{`, `}}`)
4. URIs and paths
5. Variable names (`@identifier`)
6. Text sequences

**Invariants:**
- No whitespace tokens (except in specific contexts like `??`)
- Line numbers preserved for error reporting
- Comments consume to end of line
- Escaped text blocks (```` ``` ````) bypass lexical analysis

---

## 3. Syntactic Grammar

### 3.1 Top-Level Structure

```bnf
⟨LLMFile⟩ ::= ⟨Message⟩*

⟨Message⟩ ::= ⟨ContextMessage⟩
           | ⟨AgentMessage⟩
```

### 3.2 Context Messages

```bnf
⟨ContextMessage⟩ ::= '###' 'context' '>>>' NEWLINE ⟨TOMLSection⟩

⟨TOMLSection⟩ ::= ⟨TOMLContent⟩
```

**Constraint:** `⟨TOMLContent⟩` must parse as valid TOML (per TOML v1.0.0 spec)

### 3.3 Agent Messages

```bnf
⟨AgentMessage⟩ ::= '###' ⟨AgentChain⟩ NEWLINE ⟨MessageContent⟩

⟨AgentChain⟩ ::= ⟨AgentElement⟩ (⟨ChainOp⟩ ⟨AgentElement⟩)*

⟨AgentElement⟩ ::= ⟨Agent⟩ (':' ⟨Label⟩)?
                 | '(' ⟨AgentChain⟩ ')'
                 | ⟨VariableRef⟩
                 | 'eval!'

⟨Agent⟩ ::= ⟨Identifier⟩ | '@' ⟨Identifier⟩

⟨Label⟩ ::= ⟨Identifier⟩

⟨ChainOp⟩ ::= '>>>' | '>>=' | '=>>' | '!>>'
```

**Operator Semantics:**
- `>>>`: Sequential execution (pipe)
- `>>=`: Fan-out (broadcast to parallel branches)
- `=>>`: Fan-in (aggregate from parallel branches)
- `!>>`: Loop (iterative execution)

### 3.4 Message Content

```bnf
⟨MessageContent⟩ ::= ⟨ContentItem⟩*

⟨ContentItem⟩ ::= ⟨Text⟩
               | ⟨String⟩
               | ⟨Link⟩
               | ⟨Image⟩
               | ⟨Command⟩
               | ⟨Comment⟩
               | ⟨EscapedText⟩
               | NEWLINE

⟨String⟩ ::= '"' ⟨Text⟩ '"'

⟨Link⟩ ::= '[' ⟨Text⟩ '](' ⟨URI⟩ (⟨Text⟩)? ')'

⟨Image⟩ ::= '![' ⟨Text⟩ '](' ⟨URI⟩ (⟨Text⟩)? ')'

⟨Comment⟩ ::= ';;' ⟨Text⟩ NEWLINE

⟨EscapedText⟩ ::= '```' ⟨Text⟩ '```'
```

### 3.5 Commands

```bnf
⟨Command⟩ ::= '{{' ('!!')? ⟨CommandContent⟩ '}}'

⟨CommandContent⟩ ::= ⟨Assignment⟩
                  | ⟨ShellCommand⟩
                  | ⟨ToolCommand⟩
                  | ⟨PipeExpression⟩
                  | ⟨ControlStatement⟩
                  | ⟨EvalCommand⟩
                  | ⟨VariableRef⟩
                  | '??'

⟨Assignment⟩ ::= (⟨Scope⟩)? ⟨VariableRef⟩ '=' ⟨Expression⟩

⟨Scope⟩ ::= 'global' | 'session' | 'agent' | 'local'

⟨Expression⟩ ::= ⟨Text⟩
              | ⟨String⟩
              | ⟨VariableRef⟩
              | ⟨Command⟩
              | '??'

⟨VariableRef⟩ ::= '@' ⟨Identifier⟩
               | '@{' ⟨Identifier⟩ '}'

⟨ShellCommand⟩ ::= (⟨VariableRef⟩)? '$' ⟨Text⟩

⟨ToolCommand⟩ ::= '@' ⟨Identifier⟩ ':' ⟨Identifier⟩ '$' ⟨ToolArgs⟩

⟨ToolArgs⟩ ::= ⟨ToolArg⟩*

⟨ToolArg⟩ ::= ⟨Text⟩
           | ⟨String⟩
           | ⟨VariableRef⟩
           | '--' ⟨Identifier⟩ ('=' ⟨Text⟩)?

⟨PipeExpression⟩ ::= ⟨ToolCommand⟩ ('|>' | '||>') ⟨ToolCommand⟩
                   | ⟨PipeExpression⟩ ('|>' | '||>') ⟨ToolCommand⟩

⟨ControlStatement⟩ ::= '@return' ⟨Expression⟩
                     | '@break'
                     | '@continue'
                     | '@input'

⟨EvalCommand⟩ ::= 'eval!' ⟨Command⟩
```

---

## 4. Abstract Syntax Tree

### 4.1 AST Node Types

```
AST Node Definitions:

LLMFile ::= llm-md-file(messages: Message*)

Message ::= ContextMessage | AgentMessage

ContextMessage ::= context-message(toml-data: TOMLHash)

AgentMessage ::= agent-message(
    chain: AgentChain,
    content: ContentItem*
)

AgentChain ::= agent-chain(elements: AgentElement*)

AgentElement ::= agent-element(
    agent: Agent,
    operation: Operation?,
    label: AgentLabel?
)

Agent ::= agent(identifier: AgentId)
       | eval-agent()
       | terminator()
       | node-reference(identifier: AgentId)

AgentId ::= agent-id(name: String)

Operation ::= operation(type: Symbol)
    where type ∈ {sequential, fan-out, fan-in, agent-loop}

AgentLabel ::= agent-label(name: String)

ContentItem ::= text-content(text: String)
             | string-text(text: String)
             | link(text: String, url: String, title: String?)
             | image(alt-text: String, url: String, title: String?)
             | llm-md-command(force?: Boolean, content: CommandContent)
             | comment(text: String)
             | escaped-text(text: String)
             | newline-content()

CommandContent ::= shell-command(shell: String?, command: String)
                | session-command(session-name: String?, command: String)
                | variable-operation(name: String, value: Value)
                | assignment(variable: Variable, operator: Symbol, value: Value)
                | tool-command(
                    tool-name: String,
                    operation: String,
                    arguments: String*,
                    flags: FlagHash,
                    target-variable: String?,
                    scope: Symbol?,
                    pipe-input-type: Symbol?
                  )
                | pipe-expression(
                    commands: ToolCommand*,
                    target-variable: String?,
                    scope: Symbol?
                  )
                | return-statement(expression: Expression)
                | break-statement()
                | continue-statement()
                | input-statement()
                | eval-command(expression: Expression)
                | pending-response()

Variable ::= variable(id: String)

VariableReference ::= variable-reference(name: String, scope: Symbol?)

Value ::= String | Number | Boolean | PendingResponse | Command | Variable
```

### 4.2 AST Construction

**Parser Function:** `parse: Token* → LLMFile`

The parser constructs an AST using recursive descent with operator precedence:

1. **Message splitting**: Split on `### ... >>>` patterns
2. **Context parsing**: TOML parsing for context messages
3. **Chain parsing**: Operator precedence parsing for agent chains
   - Precedence: `>>>` > `>>=` > `=>>` > `!>>`
   - Associativity: Left-to-right
4. **Content parsing**: Sequential token consumption with special handling for commands

---

## 5. Type System

### 5.1 Types

```
τ ::= String              (text values)
    | Number              (numeric values)
    | Boolean             (truth values)
    | Agent               (agent references)
    | Variable            (variable identifiers)
    | Command             (executable commands)
    | PendingResponse     (deferred values)
    | List(τ)             (sequences)
    | Hash(String, τ)     (key-value mappings)
    | Conversation        (message sequences)
    | Environment         (execution context)
    | ToolResult          (tool execution results)
    | ⊥                   (undefined/error)
```

### 5.2 Typing Judgments

**Environment Typing:** `Γ ⊢ e : τ`

Where:
- `Γ`: Type environment (maps variables to types)
- `e`: Expression
- `τ`: Type

**Typing Rules:**

```
────────────────────── [T-TEXT]
Γ ⊢ text(s) : String


────────────────────── [T-NUMBER]
Γ ⊢ num(n) : Number


Γ(x) = τ
──────────────────── [T-VAR]
Γ ⊢ variable(x) : τ


Γ ⊢ e₁ : String    Γ ⊢ e₂ : τ
─────────────────────────────── [T-ASSIGN]
Γ ⊢ assign(x, e₁, e₂) : τ


Γ ⊢ cmd : String
──────────────────────────── [T-SHELL]
Γ ⊢ shell-command(cmd) : String


Γ ⊢ tool : String    Γ ⊢ op : String    Γ ⊢ args : List(String)
───────────────────────────────────────────────────────────────── [T-TOOL]
Γ ⊢ tool-command(tool, op, args, ...) : ToolResult


Γ ⊢ c₁ : ToolResult    Γ ⊢ c₂ : ToolResult
────────────────────────────────────────────── [T-PIPE]
Γ ⊢ pipe-expression([c₁, c₂, ...]) : ToolResult
```

### 5.3 Scope Rules

Variables have scopes determining their visibility:

```
Scope ::= global    (visible across all files)
        | session   (visible within current execution)
        | agent     (visible within agent chain)
        | local     (visible within current message)
```

**Scope Hierarchy:** `global ⊇ session ⊇ agent ⊇ local`

**Lookup Rule:**
```
lookup(Γ, x) =
    if x ∈ Γ_local then Γ_local(x)
    else if x ∈ Γ_agent then Γ_agent(x)
    else if x ∈ Γ_session then Γ_session(x)
    else if x ∈ Γ_global then Γ_global(x)
    else ⊥
```

---

## 6. Operational Semantics

### 6.1 Evaluation States

A configuration is a tuple `⟨e, σ⟩` where:
- `e`: Expression to evaluate
- `σ`: State (environment + store)

```
State σ ::= ⟨Γ, μ, C, P⟩
    where:
        Γ : Environment    (variable bindings)
        μ : Store          (mutable state)
        C : Conversation   (message history)
        P : Providers      (LLM provider configuration)
```

### 6.2 Small-Step Semantics

**Transition Relation:** `⟨e, σ⟩ → ⟨e', σ'⟩`

**Variable Reference:**
```
x ∈ dom(σ.Γ)    σ.Γ(x) = v
───────────────────────────── [E-VAR]
⟨variable(x), σ⟩ → ⟨v, σ⟩
```

**Assignment:**
```
⟨e, σ⟩ → ⟨v, σ'⟩
─────────────────────────────────────────────── [E-ASSIGN]
⟨assign(x, e), σ⟩ → ⟨v, σ'[Γ ↦ σ'.Γ[x ↦ v]]⟩
```

**Shell Command:**
```
exec_shell(cmd) = output
───────────────────────────────────────── [E-SHELL]
⟨shell-command(cmd), σ⟩ → ⟨output, σ⟩
```

**Tool Command:**
```
exec_tool(tool, op, args, σ) = ⟨result, σ'⟩
───────────────────────────────────────────────────── [E-TOOL]
⟨tool-command(tool, op, args, ...), σ⟩ → ⟨result, σ'⟩
```

**Pipe Expression (Left-to-Right):**
```
⟨c₁, σ⟩ → ⟨v₁, σ₁⟩    ⟨c₂[input ↦ v₁], σ₁⟩ → ⟨v₂, σ₂⟩
───────────────────────────────────────────────────────── [E-PIPE]
⟨pipe([c₁, c₂], ...), σ⟩ → ⟨v₂, σ₂⟩
```

**Control Flow:**
```
──────────────────────────────────── [E-RETURN]
⟨return(e), σ⟩ → ⟨e, σ[control ↦ return]⟩


──────────────────────────────── [E-BREAK]
⟨break(), σ⟩ → ⟨⊥, σ[control ↦ break]⟩


──────────────────────────────────── [E-CONTINUE]
⟨continue(), σ⟩ → ⟨⊥, σ[control ↦ continue]⟩
```

### 6.3 Message Evaluation

**Message Evaluation Function:** `⟦·⟧_msg: Message → σ → ⟨Conversation, σ'⟩`

```
⟦context-message(data)⟧_msg(σ) =
    ⟨C, σ[Γ ↦ merge(σ.Γ, data), P ↦ update_providers(σ.P, data)]⟩

⟦agent-message(chain, content)⟧_msg(σ) =
    let ⟨rendered_content, σ₁⟩ = ⟦content⟧_content(σ)
    let ⟨response, σ₂⟩ = ⟦chain⟧_chain(rendered_content, σ₁)
    let C' = append(σ₂.C, [user: rendered_content, assistant: response])
    in ⟨C', σ₂[C ↦ C']⟩
```

**Content Evaluation Function:** `⟦·⟧_content: ContentItem* → σ → ⟨String, σ'⟩`

```
⟦[]⟧_content(σ) = ⟨"", σ⟩

⟦text-content(s) :: rest⟧_content(σ) =
    let ⟨s', σ'⟩ = ⟦rest⟧_content(σ)
    in ⟨s ++ s', σ'⟩

⟦llm-md-command(force?, cmd) :: rest⟧_content(σ) =
    let ⟨v, σ₁⟩ = ⟦cmd⟧(σ)
    let ⟨s', σ₂⟩ = ⟦rest⟧_content(σ₁)
    in if force? then ⟨render(v) ++ s', σ₂⟩
       else ⟨s', σ₂⟩
```

---

## 7. Agent Chain Semantics

### 7.1 Chain Evaluation

**Chain Evaluation Function:** `⟦·⟧_chain: AgentChain → Message → σ → ⟨Response, σ'⟩`

### 7.2 Sequential Execution (`>>>`)

```
⟦A >>> B⟧_chain(msg, σ) =
    let ⟨r₁, σ₁⟩ = ⟦A⟧_agent(msg, σ)
    let ⟨r₂, σ₂⟩ = ⟦B⟧_agent(r₁, σ₁)
    in ⟨r₂, σ₂⟩
```

**Denotational semantics:**
```
⟦A >>> B⟧ = λmsg. λσ.
    (⟦B⟧ ∘ ⟦A⟧)(msg, σ)
```

### 7.3 Fan-Out (`>>=`)

```
⟦A >>= (B₁, B₂, ..., Bₙ)⟧_chain(msg, σ) =
    let ⟨r, σ₁⟩ = ⟦A⟧_agent(msg, σ)
    let {⟨r₁, σ'₁⟩, ⟨r₂, σ'₂⟩, ..., ⟨rₙ, σ'ₙ⟩} =
        parallel_map(λBᵢ. ⟦Bᵢ⟧_agent(r, σ₁), [B₁, ..., Bₙ])
    let σ₂ = merge_states([σ'₁, σ'₂, ..., σ'ₙ])
    in ⟨[r₁, r₂, ..., rₙ], σ₂⟩
```

**Properties:**
- All branches receive the same input
- Branches execute in parallel (conceptually)
- State merging resolves conflicts (last-write-wins)

### 7.4 Fan-In (`=>>`)

```
⟦(A₁, A₂, ..., Aₙ) =>> B⟧_chain(msg, σ) =
    let {⟨r₁, σ'₁⟩, ⟨r₂, σ'₂⟩, ..., ⟨rₙ, σ'ₙ⟩} =
        parallel_map(λAᵢ. ⟦Aᵢ⟧_agent(msg, σ), [A₁, ..., Aₙ])
    let σ₁ = merge_states([σ'₁, σ'₂, ..., σ'ₙ])
    let aggregated = aggregate([r₁, r₂, ..., rₙ])
    let ⟨r, σ₂⟩ = ⟦B⟧_agent(aggregated, σ₁)
    in ⟨r, σ₂⟩
```

### 7.5 Agent Loop (`!>>`)

```
⟦A !>> B⟧_chain(msg, σ) = loop(msg, σ, 0)
    where
        loop(m, s, i) =
            if i ≥ max_iterations(s) then ⟨last_output(s), s⟩
            else
                let ⟨r₁, s₁⟩ = ⟦A⟧_agent(m, s)
                let s₂ = update_variables(s₁, provides(A), r₁)
                if termination_condition(s₂) then ⟨r₁, s₂⟩
                else
                    let ⟨r₂, s₃⟩ = ⟦B⟧_agent(r₁, s₂)
                    let s₄ = update_variables(s₃, provides(B), r₂)
                    let m' = construct_message(s₄, requires(A))
                    loop(m', s₄, i+1)
```

**Termination Conditions:**
- Maximum iteration count reached
- Explicit `@return` statement
- Agent produces empty response
- Contract satisfaction (all provided variables set)

### 7.6 Agent Execution

**Single Agent Evaluation:** `⟦·⟧_agent: Agent → Message → σ → ⟨Response, σ'⟩`

```
⟦agent(id)⟧_agent(msg, σ) =
    let spec = resolve_agent(id, σ)
    let prompt = construct_prompt(msg, spec, σ)
    let response = send_to_llm(prompt, spec.model, spec.params, σ.P)
    in ⟨response, σ⟩

⟦eval-agent()⟧_agent(msg, σ) =
    let commands = extract_eval_commands(σ)
    let ⟨results, σ'⟩ = execute_commands(commands, σ)
    in ⟨render_results(results), σ'⟩
```

**Agent Resolution:**
```
resolve_agent(id, σ) =
    if id ∈ σ.Γ.contracts.agents then
        let spec = σ.Γ.contracts.agents[id]
        case spec.type of
            "inline" → spec
            "file"   → load_and_parse(spec.source)
            "url"    → fetch_and_parse(spec.source)
            "urn"    → {model: spec.source, system: default_system}
    else
        {model: default_model(σ), system: default_system}
```

---

## 8. Environment and State

### 8.1 Environment Structure

```
Environment Γ ::= {
    variables: VarStore,
    contracts: Contracts,
    tools: ToolRegistry,
    root_directory: Path,
    current_context: ContextStack
}

VarStore ::= Scope → (Identifier → Value)

Contracts ::= {
    agents: AgentSpec*,
    variables: VarContract*,
    protocols: ProtocolConfig
}

AgentSpec ::= {
    name: String,
    type: AgentType,
    model: String?,
    source: String?,
    system: String?,
    parameters: Hash(String, Value),
    requires: String*,
    provides: String*,
    description: String?
}

AgentType ::= inline | file | url | urn | default

VarContract ::= {
    name: String,
    type: Type,
    scope: Scope,
    init: Value?,
    description: String?
}

ProtocolConfig ::= {
    max-iterations: Number,
    timeout: Number?,
    ...
}
```

### 8.2 State Operations

**Variable Binding:**
```
bind(Γ, scope, x, v) =
    Γ[variables ↦ Γ.variables[scope ↦ Γ.variables[scope][x ↦ v]]]
```

**Variable Lookup:**
```
lookup(Γ, x) =
    lookup_scope(Γ.variables, [local, agent, session, global], x)

lookup_scope(store, [], x) = ⊥
lookup_scope(store, scope::rest, x) =
    if x ∈ dom(store[scope]) then store[scope][x]
    else lookup_scope(store, rest, x)
```

**State Merging (for parallel execution):**
```
merge([σ₁, σ₂, ..., σₙ]) =
    let Γ' = fold(merge_env, σ₁.Γ, [σ₂.Γ, ..., σₙ.Γ])
    let C' = concat([σ₁.C, σ₂.C, ..., σₙ.C])
    in ⟨Γ', σ₁.μ, C', σ₁.P⟩

merge_env(Γ₁, Γ₂) =
    Γ₁[variables ↦ union(Γ₁.variables, Γ₂.variables)]
```

---

## 9. Tool System Semantics

### 9.1 Tool Execution

**Tool Command Execution:** `exec_tool: ToolCommand → σ → ⟨ToolResult, σ'⟩`

```
exec_tool(tool-command(tool, op, args, flags, target, scope, pipe_type), σ) =
    let impl = lookup_tool(σ.Γ.tools, tool, op)
    let resolved_args = map(λa. resolve_arg(a, σ), args)
    let ⟨result, σ'⟩ = impl(resolved_args, flags, σ)
    let σ'' = if target ≠ null then bind(σ', scope, target, result) else σ'
    in ⟨result, σ''⟩
```

**Tool Result:**
```
ToolResult ::= {
    success: Boolean,
    data: Value,
    message: String,
    type: Symbol,
    metadata: Hash(String, Value)
}
```

### 9.2 Pipe Composition

**Pipe Execution:** `exec_pipe: PipeExpression → σ → ⟨ToolResult, σ'⟩`

```
exec_pipe(pipe-expression([c₁, c₂, ..., cₙ], target, scope), σ) =
    pipe_fold([c₁, c₂, ..., cₙ], σ)
    where
        pipe_fold([c], σ) =
            let ⟨r, σ'⟩ = exec_tool(c, σ)
            let σ'' = if target then bind(σ', scope, target, r) else σ'
            in ⟨r, σ''⟩

        pipe_fold(c::rest, σ) =
            let ⟨r₁, σ₁⟩ = exec_tool(c, σ)
            let c' = inject_input(head(rest), r₁)
            pipe_fold(c'::tail(rest), σ₁)
```

**Input Injection:**
```
inject_input(tool-command(tool, op, args, ...), input) =
    case pipe_input_type of
        'replace → tool-command(tool, op, [input], ...)
        'append  → tool-command(tool, op, args ++ [input], ...)
        'prepend → tool-command(tool, op, [input] ++ args, ...)
```

### 9.3 Built-in Tools

**Tool Registry:**
```
BuiltInTools ::= {
    file: {
        read: (path: String) → String,
        write: (path: String, content: String) → Boolean,
        list: (path: String) → List(String),
        copy: (src: String, dst: String) → Boolean,
        delete: (path: String) → Boolean
    },
    search: {
        text: (pattern: String, flags: Hash) → List(Match),
        function: (name: String, flags: Hash) → List(Location)
    },
    shell: {
        exec: (command: String) → String,
        which: (program: String) → String?
    },
    extract: {
        field: (data: Value, field: String) → Value,
        item: (data: List, index: Number) → Value
    },
    diagnostics: {
        info: () → SystemInfo,
        health: () → HealthStatus
    },
    tools: {
        list: () → List(ToolInfo),
        describe: (tool: String) → ToolDoc,
        help: (topic: String) → String
    }
}
```

---

## 10. Examples

### 10.1 Simple Sequential Chain

**Source:**
```markdown
### user >>> assistant
What is 2 + 2?

### assistant >>>
```

**AST:**
```
llm-md-file([
    agent-message(
        agent-chain([
            agent-element(agent(agent-id("user")), operation('sequential), null),
            agent-element(agent(agent-id("assistant")), null, null)
        ]),
        [text-content("What is 2 + 2?")]
    )
])
```

**Evaluation:**
```
⟦agent-message(...)⟧_msg(σ₀)
  = let msg = "What is 2 + 2?"
    let ⟨response, σ₁⟩ = ⟦assistant⟧_agent(msg, σ₀)
    in ⟨[{role: "user", content: msg}, {role: "assistant", content: response}], σ₁⟩
```

### 10.2 Variable Assignment and Reference

**Source:**
```markdown
### user >>> assistant
{{@name = "Alice"}}
Hello, @name!

### assistant >>>
```

**Evaluation trace:**
```
⟨assign(name, "Alice"), σ₀⟩ → ⟨"Alice", σ₁⟩
    where σ₁ = σ₀[Γ ↦ σ₀.Γ[local ↦ [name ↦ "Alice"]]]

⟨variable(name), σ₁⟩ → ⟨"Alice", σ₁⟩

Final message: "Hello, Alice!"
```

### 10.3 Fan-Out Pattern

**Source:**
```markdown
### user >>= (analyst >>> validator) (researcher >>> critic)
Analyze this data: [1, 2, 3, 4, 5]
```

**Evaluation:**
```
⟦user >>= (analyst >>> validator) (researcher >>> critic)⟧_chain(msg, σ₀)
  = let ⟨r_user, σ₁⟩ = ⟦user⟧_agent(msg, σ₀)

    Branch 1:
    let ⟨r_analyst, σ₂⟩ = ⟦analyst⟧_agent(r_user, σ₁)
    let ⟨r_validator, σ₃⟩ = ⟦validator⟧_agent(r_analyst, σ₂)

    Branch 2:
    let ⟨r_researcher, σ₄⟩ = ⟦researcher⟧_agent(r_user, σ₁)
    let ⟨r_critic, σ₅⟩ = ⟦critic⟧_agent(r_researcher, σ₄)

    let σ₆ = merge([σ₃, σ₅])
    in ⟨[r_validator, r_critic], σ₆⟩
```

### 10.4 Tool Pipeline

**Source:**
```markdown
{{files = @file:list $ "src/" |> @extract:item $ 0 |> @file:read $}}
```

**Evaluation:**
```
⟨pipe([
    tool-command("file", "list", ["src/"], ...),
    tool-command("extract", "item", ["0"], ...),
    tool-command("file", "read", [], ...)
], "files", 'local), σ₀⟩

→ ⟨exec_tool(file:list, σ₀), σ₀⟩
→ ⟨["main.rkt", "parser.rkt"], σ₀⟩

→ ⟨exec_tool(extract:item[0], ["main.rkt", "parser.rkt"]), σ₀⟩
→ ⟨"main.rkt", σ₀⟩

→ ⟨exec_tool(file:read, ["main.rkt"]), σ₀⟩
→ ⟨"#lang racket...", σ₁⟩

→ ⟨"#lang racket...", σ₁[local ↦ [files ↦ "#lang racket..."]]⟩
```

### 10.5 Agent Loop

**Source:**
```markdown
### context >>>
[contracts.variables]
draft = { type = "string", scope = "shared", init = "" }
feedback = { type = "string", scope = "shared", init = "" }

[contracts.protocols]
max-iterations = 3

### @writer !>> @critic
Write a haiku about code.
```

**Evaluation:**
```
⟦writer !>> critic⟧_chain(msg, σ₀) = loop(msg, σ₀, 0)

Iteration 0:
⟨writer, σ₀⟩ → ⟨"Code flows like streams\nFunctions pure and elegant\nBugs are just features", σ₁⟩
σ₁ = σ₀[shared ↦ [draft ↦ "..."]]

⟨critic, σ₁⟩ → ⟨"Good start, but needs better syllable count", σ₂⟩
σ₂ = σ₁[shared ↦ [feedback ↦ "..."]]

Iteration 1:
⟨writer, σ₂⟩ → ⟨"Silent keystrokes dance\nVariables softly whisper\nAlgorithms breathe", σ₃⟩

⟨critic, σ₃⟩ → ⟨"Perfect! 5-7-5 structure achieved.", σ₄⟩

Iteration 2:
max-iterations not reached, but termination condition met
Final result: "Silent keystrokes dance..."
```

---

## Appendix A: Formal Notation Reference

### A.1 Symbols

| Symbol | Meaning |
|--------|---------|
| `⟦e⟧` | Denotational semantics of `e` |
| `⟨e, σ⟩ → ⟨e', σ'⟩` | Small-step transition |
| `⟨e, σ⟩ ⇓ ⟨v, σ'⟩` | Big-step evaluation |
| `Γ ⊢ e : τ` | Type judgment |
| `e₁ ∘ e₂` | Function composition |
| `σ[x ↦ v]` | State update |
| `dom(f)` | Domain of function `f` |
| `⊥` | Undefined/error |
| `ε` | Empty/epsilon |
| `++` | String/list concatenation |

### A.2 Metavariables

| Variable | Domain |
|----------|--------|
| `e` | Expressions |
| `v` | Values |
| `σ` | States |
| `Γ` | Environments |
| `τ` | Types |
| `x, y` | Variable identifiers |
| `A, B` | Agents |
| `C` | Conversations |
| `P` | Providers |

---

## Appendix B: Implementation Notes

### B.1 Parser Implementation

The parser is implemented using:
- **Lexer**: `parser-tools/lex` with maximal munch
- **Parser**: `parser-tools/yacc` with LALR(1) grammar
- **AST**: Racket structs with contract guards

### B.2 Interpreter Implementation

Key modules:
- `evaluation.rkt`: Top-level evaluation function
- `agent-chain.rkt`: Agent chain execution
- `agent-loop.rkt`: Loop iteration logic
- `commands.rkt`: Command execution
- `environment.rkt`: State management

### B.3 Execution Model

- **Message processing**: Sequential, in file order
- **Agent chains**: Evaluated according to operator semantics
- **Commands**: Evaluated eagerly during content rendering
- **Variables**: Lazy lookup with scope resolution

### B.4 LLM Integration

Provider abstraction:
- URN format: `urn:llm:<provider>:<model>`
- Supported providers: OpenAI, Anthropic, custom
- Request/response via HTTP APIs
- Conversation history management

---

## Appendix C: References

1. TOML v1.0.0 Specification: https://toml.io/en/v1.0.0
2. Markdown CommonMark Spec: https://spec.commonmark.org/
3. Operational Semantics: Pierce, B. C. (2002). *Types and Programming Languages*
4. Denotational Semantics: Schmidt, D. A. (1986). *Denotational Semantics*

---

**Document Version:** 1.0
**Last Updated:** 2025-11-17
**Status:** Draft

