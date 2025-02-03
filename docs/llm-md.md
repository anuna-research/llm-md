# LLM-MD: Large Language Model Markdown Documentation

Hugo O'Connor

_This is an alpha release. The API may change significantly._

    1 Overview                                 
                                               
    2 Version History                          
                                               
    3 Parser Module                            
      3.1 Abstract Syntax Tree (AST)           
        3.1.1 Core Structures                  
        3.1.2 Agent Elements                   
        3.1.3 Operations and Chains            
        3.1.4 Content Structures               
        3.1.5 Commands and Operations          
        3.1.6 Labels and References            
        3.1.7 Control Flow Structures          
        3.1.8 Helper Functions                 
      3.2 Lexer                                
        3.2.1 Overview                         
        3.2.2 Exported Functions and Tokens    
        3.2.3 Token Types                      
          3.2.3.1 Syntax Tokens                
          3.2.3.2 Value Tokens                 
        3.2.4 Implementation Details           
      3.3 Parser                               
        3.3.1 Overview                         
          3.3.1.1 Primary Functions            
          3.3.1.2 Exceptions                   
          3.3.1.3 Parser Implementation Details
          3.3.1.4 Helper Functions             
                                               
    4 Interpreter Module                       
      4.1 Interpreter                          
        4.1.1 Overview                         
        4.1.2 Main Interface                   
        4.1.3 Initialization and Cleanup       
        4.1.4 Helper Functions                 
      4.2 Interpreter Types                    
        4.2.1 Overview                         
        4.2.2 Environment                      
        4.2.3 Agent State                      
        4.2.4 Execution Context                
        4.2.5 Type Predicates                  
      4.3 Agents                               
        4.3.1 Overview                         
        4.3.2 Agent State Management           
        4.3.3 Agent Interpretation             
        4.3.4 Agent Chain Processing           
        4.3.5 Types                            
      4.4 Commands                             
        4.4.1 Overview                         
        4.4.2 Command Interpretation           
        4.4.3 Helper Functions                 
      4.5 Context                              
        4.5.1 Overview                         
        4.5.2 Core Functions                   
        4.5.3 Structure Types                  
        4.5.4 Usage Examples                   
        4.5.5 Contracts                        
        4.5.6 Error Handling                   
      4.6 Environment                          
        4.6.1 Overview                         
        4.6.2 Data Structures                  
        4.6.3 Functions                        
        4.6.4 Examples                         
        4.6.5 Contracts                        
      4.7 Interpreter Utilities                
        4.7.1 Overview                         
        4.7.2 Caching Functions                
        4.7.3 Profiling Utilities              
        4.7.4 Debug Utilities                  
        4.7.5 Data Manipulation                
        4.7.6 File Operations                  
        4.7.7 Error Handling                   
                                               
    5 License                                  

## 1. Overview

LLM-MD is a domain-specific language for defining and managing
conversations with Large Language Models (LLMs). It provides a
structured way to:

* Define agent-based conversations

* Manage message flows between agents

* Handle context and state

* Process commands and operations

## 2. Version History

* **0.1.0-alpha** (2024)

  * Initial alpha release

  * Basic AST structure implementation

  * Core message and agent types

  * Basic command processing

## 3. Parser Module

### 3.1. Abstract Syntax Tree (AST)

#### 3.1.1. Core Structures

```racket
(struct llm-md-file (messages)                
    #:extra-constructor-name make-llm-md-file)
  messages : (listof message?)                
```

Represents an LLM-MD file containing multiple messages.

```racket
(struct message ()                        
    #:extra-constructor-name make-message)
```

Base structure for all message types.

```racket
(struct agent-message message (agent-chain content)
    #:extra-constructor-name make-agent-message)   
  agent-chain : agent-chain?                       
  content : any/c                                  
```

Represents a message from an agent.

```racket
(struct context-message message (toml-data)       
    #:extra-constructor-name make-context-message)
  toml-data : hash?                               
```

Represents a context message containing TOML data.

```racket
(struct agent-chain (elements)                
    #:extra-constructor-name make-agent-chain)
  elements : (listof agent-element?)          
```

Represents a chain of agents.

#### 3.1.2. Agent Elements

```racket
(struct agent-element (agent operation label)   
    #:extra-constructor-name make-agent-element)
  agent : agent-type?                           
  operation : (or/c operation? #f)              
  label : (or/c agent-label? #f)                
```

Represents an element in an agent chain.

```racket
(struct agent (identifier)              
    #:extra-constructor-name make-agent)
  identifier : agent-id?                
```

Represents an agent in the system.

```racket
(struct terminator ()                        
    #:extra-constructor-name make-terminator)
```

Represents a terminator in the agent chain.

```racket
(struct agent-id (name)                    
    #:extra-constructor-name make-agent-id)
  name : string?                           
```

Represents an agent identifier.

#### 3.1.3. Operations and Chains

```racket
(struct operation (type)                    
    #:extra-constructor-name make-operation)
  type : symbol?                            
```

Represents an operation between agents.

```racket
(struct fan-out-chain (source targets)          
    #:extra-constructor-name make-fan-out-chain)
  source : agent-element?                       
  targets : (listof agent-element?)             
```

Represents a fan-out operation chain.

```racket
(struct fan-in-chain (sources target)          
    #:extra-constructor-name make-fan-in-chain)
  sources : (listof agent-element?)            
  target : agent-element?                      
```

Represents a fan-in operation chain.

```racket
(struct sequential-chain (agents)                  
    #:extra-constructor-name make-sequential-chain)
  agents : (listof agent-element?)                 
```

Represents a sequential chain of agents.

#### 3.1.4. Content Structures

```racket
(struct text-content (text)                    
    #:extra-constructor-name make-text-content)
  text : string?                               
```

Represents plain text in message content.

```racket
(struct string-text (text)                    
    #:extra-constructor-name make-string-text)
  text : string?                              
```

Represents quoted text in message content.

```racket
(struct link (text url title)          
    #:extra-constructor-name make-link)
  text : string?                       
  url : string?                        
  title : (or/c string? #f)            
```

Represents a link in message content.

```racket
(struct image (alt-text url title)      
    #:extra-constructor-name make-image)
  alt-text : string?                    
  url : string?                         
  title : (or/c string? #f)             
```

Represents an image in message content.

#### 3.1.5. Commands and Operations

```racket
(struct llm-md-command (force-modifier? content) 
    #:extra-constructor-name make-llm-md-command)
  force-modifier? : boolean?                     
  content : command-content?                     
```

Represents an LLM-MD command.

```racket
(struct shell-command (shell command)           
    #:extra-constructor-name make-shell-command)
  shell : (or/c string? #f)                     
  command : string?                             
```

Represents a shell command.

```racket
(struct variable-operation (name value)              
    #:extra-constructor-name make-variable-operation)
  name : string?                                     
  value : any/c                                      
```

Represents a variable operation.

```racket
(struct pending-response ()                        
    #:extra-constructor-name make-pending-response)
```

Represents a pending response placeholder.

```racket
(struct comment (text)                    
    #:extra-constructor-name make-comment)
  text : string?                          
```

Represents a comment in the message content.

```racket
(struct escaped-text (text)                    
    #:extra-constructor-name make-escaped-text)
  text : string?                               
```

Represents escaped text in the message content.

```racket
(struct newline-content ()                        
    #:extra-constructor-name make-newline-content)
```

Represents a newline in the message content.

#### 3.1.6. Labels and References

```racket
(struct agent-label (name)                    
    #:extra-constructor-name make-agent-label)
  name : string?                              
```

Represents a label for an agent.

```racket
(struct node-reference (identifier)              
    #:extra-constructor-name make-node-reference)
  identifier : any/c                             
```

Represents a reference to a node.

```racket
(struct variable (id)                      
    #:extra-constructor-name make-variable)
  id : any/c                               
```

Represents a variable.

#### 3.1.7. Control Flow Structures

```racket
(struct assignment (variable operator value) 
    #:extra-constructor-name make-assignment)
  variable : any/c                           
  operator : any/c                           
  value : any/c                              
```

Represents a variable assignment.

```racket
(struct return-statement (expression)              
    #:extra-constructor-name make-return-statement)
  expression : any/c                               
```

Represents a return statement.

```racket
(struct break-statement ()                        
    #:extra-constructor-name make-break-statement)
```

Represents a break statement.

```racket
(struct continue-statement ()                        
    #:extra-constructor-name make-continue-statement)
```

Represents a continue statement.

#### 3.1.8. Helper Functions

```racket
(message-content-item? x) -> boolean?
  x : any/c                          
```

Checks if `x` is a valid message content item.

The following are considered valid message content items:

* `text-content?`

* `string-text?`

* `link?`

* `image?`

* `llm-md-command?`

* `comment?`

* `escaped-text?`

* `newline-content?`

```racket
(agent-type? x) -> boolean?
  x : any/c                
```

Checks if `x` is a valid agent type.

Valid agent types include:

* `agent?`

* `terminator?`

* `agent-chain?`

* `node-reference?`

```racket
(command-content? x) -> boolean?
  x : any/c                     
```

Checks if `x` is valid command content.

Valid command content includes:

* `shell-command?`

* `variable-operation?`

* `assignment?`

* `return-statement?`

* `break-statement?`

* `continue-statement?`

* `pending-response?`

* `comment?`

* `text-content?`

* `variable?`

```racket
(valid-toml-data? data) -> boolean?
  data : any/c                     
```

Validates that the given data is a valid TOML data structure.

A valid TOML data structure must:

* Be a hash table (`hash?`)

* Have string keys (`string?`)

* Have values that are one of:

  * Strings (`string?`)

  * Numbers (`number?`)

  * Booleans (`boolean?`)

  * Hash tables (`hash?`)

  * Lists (`list?`)

### 3.2. Lexer

#### 3.2.1. Overview

This module provides a lexical analyzer for LLM Markdown, a specialized
markdown format for LLM interactions.

#### 3.2.2. Exported Functions and Tokens

```racket
(llm-md-lexer) -> (-> input-port? position-token?)
```

Creates and returns a lexical analyzer function that processes LLM
Markdown syntax. The returned function takes an input port and returns
position tokens.

Here’s a basic example:

```racket
(define lexer (llm-md-lexer))                            
(define input-port (open-input-string "### context >>>"))
(lexer input-port) ; Returns a position-token            
```

```racket
(un-lex tokens) -> string?         
  tokens : (list/c position-token?)
```

Converts a list of position tokens back into their original text
representation. This is useful for reconstructing the original input
from lexed tokens.

#### 3.2.3. Token Types

##### 3.2.3.1. Syntax Tokens

The module defines the following syntax tokens through `syntax-tokens`:

```racket
syntax-tokens : symbol?
```

The following token types are included:

`NEWLINE` - Represents a single newline

`DOUBLE-NEWLINE` - Represents two consecutive newlines

`CONTEXT-START` - Matches "\#\#\# context >>>"

`MESSAGE-DELIMITER` - Matches "\#\#\#"

`FAN-OUT` - Matches ">>="

`FAN-IN` - Matches "=>>"

`SEQUENTIAL-FLOW` - Matches ">>>"

`LEFT-PAREN` - Matches "("

`RIGHT-PAREN` - Matches ")"

`LINK-START` - Matches "\["

`LINK-END` - Matches "\]\("

`IMAGE-START` - Matches "!\["

`COMMAND-START` - Matches "{{"

`COMMAND-END` - Matches "}}"

`FORCE-MODIFIER` - Matches "!!"

`PENDING-RESPONSE` - Matches "??"

`COMMENT-START` - Matches ";;"

`ESCAPED-TEXT` - Matches "“‘"

`TERMINATOR` - Matches "\_"

`SHELL-COMMAND-SEPARATOR` - Matches "$"

`COLON` - Matches ":"

`STRING-DELIMITER` - Matches "\""

`RETURN-KEYWORD` - Matches "@return"

`BREAK-KEYWORD` - Matches "@break"

`CONTINUE-KEYWORD` - Matches "@continue"

`EQUALS` - Matches "="

`CONTEXT` - Represents a context marker

`EOF` - Represents end of file

##### 3.2.3.2. Value Tokens

The module defines the following value tokens through `value-tokens`:

```racket
value-tokens : symbol?
```

The following token types are included:

`TEXT` - Regular text content

`URI` - URI/URL strings

`VARIABLE-NAME` - Variable names (prefixed with @)

#### 3.2.4. Implementation Details

The lexer uses `parser-tools/lex` for lexical analysis and implements:

* URI parsing according to RFC 3986

* Special character handling

* Whitespace management

* Command and control structure recognition

* Variable and text content parsing

The lexer is designed to handle the full LLM Markdown syntax, including:

* Context markers and message delimiters

* Flow control operators (>>>, >>=, =>>)

* Links and images

* Commands and variables

* Comments and escaped text

* TOML-style configuration syntax

### 3.3. Parser

#### 3.3.1. Overview

The parser module provides functionality to parse LLM-MD files into
their abstract syntax tree (AST) representation. It handles the
syntactic analysis of the input and produces structured data according
to the AST specification.

##### 3.3.1.1. Primary Functions

```racket
(parse-llm-md input) -> llm-md-file?              
                        exact-nonnegative-integer?
                        exact-nonnegative-integer?
  input : input-port?                             
```

Parses an LLM-MD file from the given input port.

Returns three values:

* An `llm-md-file?` containing the parsed AST

* The starting position in the input

* The ending position in the input

If parsing fails, raises `exn:fail:llm-md`.

##### 3.3.1.2. Exceptions

```racket
(struct exn:fail:llm-md exn:fail:syntax (token start-pos end-pos)
    #:extra-constructor-name make-exn:fail:llm-md)               
  token : any/c                                                  
  start-pos : exact-nonnegative-integer?                         
  end-pos : exact-nonnegative-integer?                           
```

Represents a parsing error in LLM-MD syntax.

Fields:

* `token` - The token where the error occurred

* `start-pos` - Starting position of the error

* `end-pos` - Ending position of the error

Inherits from `exn:fail:syntax`, providing standard syntax error
functionality.

##### 3.3.1.3. Parser Implementation Details

The parser is implemented using `parser-tools/yacc` and handles:

* Context messages with TOML data

* Agent messages with chains and content

* Operations between agents (fan-out, fan-in, sequential)

* Message content including text, links, images, and commands

The grammar includes precedence rules for operators:

* MESSAGE-DELIMITER (lowest precedence)

* NEWLINE

* TEXT, URI, VARIABLE-NAME, EQUALS (left associative)

* COMMAND-END

* FAN-IN (right associative)

* SEQUENTIAL-FLOW (right associative)

* FAN-OUT (right associative)

##### 3.3.1.4. Helper Functions

```racket
(extract-agents text)                        
 -> (listof (cons string? (or/c string? #f)))
  text : string?                             
```

Extracts agent names and optional labels from text.

Returns a list of pairs where:

* `car` is the agent name

* `cdr` is either the label or `#f`

```racket
(extract-value pos-token) -> any/c
  pos-token : any/c               
```

Extracts the value from a position token.

```racket
(parse-context-message content) -> context-message?
  content : (listof any/c)                         
```

Parses TOML content into a context message.

Returns a `context-message` struct containing the parsed TOML data. If
parsing fails, returns a context message with an empty hash.

## 4. Interpreter Module

### 4.1. Interpreter

#### 4.1.1. Overview

The interpreter module provides functionality for executing LLM-MD files
and strings, processing messages, and managing the interpretation
environment.

#### 4.1.2. Main Interface

```racket
(interpret-file  path                          
                [#:debug? debug?               
                 #:profile? profile?]) -> any/c
  path : path-string?                          
  debug? : boolean? = #f                       
  profile? : boolean? = #f                     
```

Interprets an LLM-MD file from the given path.

Arguments:

* **path** - Path to the LLM-MD file to interpret

* **debug?** - When true, enables debug output

* **profile?** - When true, enables performance profiling

```racket
(interpret-content-item _item env) -> any/c
  _item : any/c                            
  env : environment?                       
```

Interprets a single content item within a message.

Supports these content types:

* **Text content:** Plain text content

* **Links:** Hyperlinks with optional titles

* **Images:** Images with alt text and optional titles

* **Commands:** LLM-MD commands

* **Comments:** Comments in the content

* **Escaped text:** Escaped text content

* **Newlines:** Explicit newlines

#### 4.1.3. Initialization and Cleanup

```racket
(initialize-interpreter!) -> void?
```

Initializes the interpreter by clearing caches and agent states. Should
be called before starting interpretation.

```racket
(shutdown-interpreter!) -> void?
```

Performs cleanup operations including cache clearing and agent state
cleanup. Should be called when finished with interpretation.

#### 4.1.4. Helper Functions

```racket
(process-link text url title env) -> list?
  text : string?                          
  url : string?                           
  title : (or/c string? #f)               
  env : environment?                      
```

Processes a link, optionally fetching its content if configured in the
environment. Returns a link structure with text, URL, title, and
optionally fetched content.

```racket
(fetch-url-content url-string) -> (or/c string? #f)
  url-string : string?                             
```

Fetches and processes content from a URL. Returns the processed text
content (the text of the <body />) or \#f if fetching fails.

### 4.2. Interpreter Types

#### 4.2.1. Overview

This module provides the core type definitions used throughout the
interpreter implementation. These types handle environment management,
agent state tracking, and execution context management.

#### 4.2.2. Environment

```racket
(struct environment (bindings parent)        
    #:extra-constructor-name make-environment
    #:mutable                                
    #:transparent)                           
  bindings : hash?                           
  parent : (or/c environment? #f)            
```

Represents a mutable environment that maintains variable bindings and
supports lexical scoping.

**Fields:**

* `bindings` - A hash table containing variable bindings

* `parent` - Reference to parent environment or `#f` if this is the root
  environment

**Example Usage:**

```racket
(define root-env                                 
  (environment (make-hash) #f))                  
                                                 
(define child-env                                
  (environment (make-hash) root-env))            
                                                 
; Modify bindings                                
(hash-set! (environment-bindings root-env) 'x 42)
```

#### 4.2.3. Agent State

```racket
(struct agent-state (id context history last-access)
    #:extra-constructor-name make-agent-state       
    #:mutable                                       
    #:transparent)                                  
  id : string?                                      
  context : hash?                                   
  history : list?                                   
  last-access : exact-integer?                      
```

Represents the mutable state of an agent in the system.

**Fields:**

* `id` - String identifier for the agent

* `context` - Hash table containing the agent’s context

* `history` - List of historical actions performed by the agent

* `last-access` - Timestamp of the agent’s last access

**Example Usage:**

```racket
(define agent1-state                         
  (agent-state "agent1"                      
               (make-hash)                   
               '()                           
               (current-seconds)))           
                                             
; Update context                             
(hash-set! (agent-state-context agent1-state)
           'status                           
           'active)                          
                                             
; Update history                             
(set-agent-state-history!                    
  agent1-state                               
  (cons 'new-action                          
        (agent-state-history agent1-state))) 
```

#### 4.2.4. Execution Context

```racket
(struct execution-context (current-agent           
                           flow-type               
                           parent-context          
                           variables)              
    #:extra-constructor-name make-execution-context
    #:mutable                                      
    #:transparent)                                 
  current-agent : string?                          
  flow-type : symbol?                              
  parent-context : (or/c execution-context? #f)    
  variables : environment?                         
```

Represents a mutable execution context that tracks the current state of
execution.

**Fields:**

* `current-agent` - Identifier of the currently executing agent

* `flow-type` - Symbol indicating the current flow control type (e.g.,
  ’sequential, ’fan-out)

* `parent-context` - Reference to parent execution context or `#f` if
  this is the root context

* `variables` - Environment containing variables for this execution
  context

**Example Usage:**

```racket
(define root-context                                         
  (execution-context                                         
    "main-agent"                                             
    'sequential                                              
    #f                                                       
    (environment (make-hash) #f)))                           
                                                             
(define child-context                                        
  (execution-context                                         
    "sub-agent"                                              
    'fan-out                                                 
    root-context                                             
    (environment (make-hash)                                 
                (execution-context-variables root-context))))
                                                             
; Update current agent                                       
(set-execution-context-current-agent!                        
  child-context                                              
  "new-agent")                                               
```

#### 4.2.5. Type Predicates

```racket
(environment? v) -> boolean?
  v : any/c                 
```

Returns `#t` if `v` is an `environment` struct, `#f` otherwise.

```racket
(agent-state? v) -> boolean?
  v : any/c                 
```

Returns `#t` if `v` is an `agent-state` struct, `#f` otherwise.

```racket
(execution-context? v) -> boolean?
  v : any/c                       
```

Returns `#t` if `v` is an `execution-context` struct, `#f` otherwise.

### 4.3. Agents

#### 4.3.1. Overview

This module provides functionality for interpreting and managing
agent-based operations and their states.

#### 4.3.2. Agent State Management

```racket
(make-agent-state id) -> agent-state?
  id : string?                       
```

Creates a new agent state with the given identifier. The state includes
context, history, and timestamp information.

`(make-agent-state "test-agent")`

```racket
(get-agent-state agent-id) -> agent-state?
  agent-id : string?                      
```

Retrieves an existing agent state or creates a new one if it doesn’t
exist.

```racket
(update-agent-context! agent-id key value) -> void?
  agent-id : string?                               
  key : any/c                                      
  value : any/c                                    
```

Updates the context of an agent with the specified key-value pair.

```racket
(add-to-agent-history! agent-id entry) -> void?
  agent-id : string?                           
  entry : any/c                                
```

Adds a new entry to the agent’s history.

#### 4.3.3. Agent Interpretation

```racket
(interpret-agent agent env) -> string? 
  agent : (or/c agent? node-reference?)
  env : environment?                   
```

Interprets an agent or agent reference, returning the agent’s
identifier.

If given an `agent?`, activates the agent and records the activation in
its history. If given a `node-reference?`, looks up the referenced agent
in the environment.

```racket
(interpret-operation op env) -> (or/c symbol? #f)
  op : (or/c operation? #f)                      
  env : environment?                             
```

Interprets an operation type, which must be one of `'fan-out`,
`'sequential`, or `'fan-in`. Returns `#f` if no operation is provided.

```racket
(interpret-label label env) -> (or/c string? #f)
  label : (or/c agent-label? #f)                
  env : environment?                            
```

Interprets an agent label, returning the label string or `#f` if no
label is provided.

#### 4.3.4. Agent Chain Processing

```racket
(interpret-agent-element element env) -> any/c
  element : agent-element?                    
  env : environment?                          
```

Interprets a single element in an agent chain, processing its agent,
operation, and label components.

```racket
(interpret-agent-chain chain env) -> any/c
  chain : agent-chain?                    
  env : environment?                      
```

Interprets a complete agent chain, handling different flow types:

* `'fan-out`: Processes elements in parallel

* `'fan-in`: Combines results from multiple elements

* `'sequential`: Processes elements in sequence

#### 4.3.5. Types

The module uses the following main types:

* `agent?`: Represents an agent definition

* `agent-state?`: Represents an agent’s current state

* `agent-chain?`: Represents a sequence of connected agents

* `agent-element?`: Represents a single element in an agent chain

* `operation?`: Represents an operation type

### 4.4. Commands

#### 4.4.1. Overview

This module provides the core interpretation functionality for LLM-MD
commands and expressions.

#### 4.4.2. Command Interpretation

```racket
(interpret-command cmd force? env) -> any/c
  cmd : any/c                              
  force? : boolean?                        
  env : environment?                       
```

Interprets an LLM-MD command within the given environment.

The function handles various types of commands including:

* Variables - Retrieves variable values from the environment

* Shell commands - Executes system commands when `force?` is true

* Variable operations - Handles variable assignments and modifications

* Assignment statements - Sets variable values in the environment

* Control flow statements - Handles return, break, and continue

* Text content - Processes raw text, converting to numbers when possible

**Parameters:**

* `cmd` - The command to interpret

* `force?` - Boolean flag indicating whether to execute shell commands

* `env` - The current environment context

Returns the result of executing the command, or raises an error for
invalid commands.

```racket
(interpret-expression expr env) -> any/c
  expr : any/c                          
  env : environment?                    
```

Evaluates an LLM-MD expression within the given environment.

Handles various expression types including:

* Variables - Resolves variable references

* Text content - Processes raw text

* Pending responses - Returns ’pending symbol

* LLM-MD commands - Delegates to interpret-command

* Primitive values (numbers, strings, booleans)

**Parameters:**

* `expr` - The expression to evaluate

* `env` - The current environment context

Returns the evaluated result, or raises an error for invalid
expressions.

```racket
(convert-to-number val) -> number?
  val : any/c                     
```

Safely converts a value to a number.

Supports conversion from:

* Numbers (returned as-is)

* Strings (parsed as numbers)

* Text content structures

**Parameters:**

* `val` - The value to convert to a number

Returns the converted number value. Raises an error if conversion fails.

#### 4.4.3. Helper Functions

```racket
(variable-name var) -> string?
  var : any/c                 
```

Extracts the name from a variable structure.

**Parameters:**

* `var` - A variable structure

Returns the variable name as a string. Raises an error if given an
invalid variable structure.

### 4.5. Context

#### 4.5.1. Overview

This module provides functionality for managing execution contexts in a
program. Execution contexts help track the current execution state,
including agent information and hierarchical relationships between
different execution contexts.

#### 4.5.2. Core Functions

```racket
(make-execution-context agent-id [parent]) -> execution-context?
  agent-id : string?                                            
  parent : (or/c execution-context? #f) = #f                    
```

Creates a new execution context with the specified `agent-id` and
optional `parent` context.

The context includes:

* The agent identifier as a string

* A flow type (always ’sequential)

* An optional parent context

* A new environment that inherits from the parent’s environment if
  present

```racket
(require context)                              
(define ctx (make-execution-context "agent-1"))
(execution-context? ctx)                       
```

```racket
(current-execution-context) -> (or/c execution-context? #f)
(current-execution-context context) -> void?               
  context : (or/c execution-context? #f)                   
```

A parameter that holds the current execution context. The default value
is `#f`. This parameter is typically managed using `with-new-context`
rather than being set directly.

```racket
(with-new-context agent-id thunk) -> any
  agent-id : string?                    
  thunk : (-> any)                      
```

Executes the given `thunk` within a new execution context created with
the specified `agent-id`. The new context is set as the current context
for the duration of the `thunk`’s execution and uses the previous
context (if any) as its parent.

```racket
(require context)                           
(with-new-context "agent-1"                 
  (λ ()                                     
    (define ctx (current-execution-context))
    (execution-context-current-agent ctx))) 
```

#### 4.5.3. Structure Types

The module relies on the following structure types defined in
`"types.rkt"`:

```racket
(struct execution-context (current-agent            
                           flow-type                
                           parent-context           
                           variables)               
    #:extra-constructor-name make-execution-context)
  current-agent : string?                           
  flow-type : symbol?                               
  parent-context : (or/c execution-context? #f)     
  variables : environment?                          
```

Represents an execution context with the following fields:

* `current-agent`: The identifier of the current agent

* `flow-type`: The type of execution flow (always ’sequential)

* `parent-context`: The parent execution context, if any

* `variables`: An environment containing context variables

#### 4.5.4. Usage Examples

Here’s an example demonstrating nested contexts:

```racket
(with-new-context "parent-agent"                      
  (λ ()                                               
    (with-new-context "child-agent"                   
      (λ ()                                           
        (define ctx (current-execution-context))      
        (list                                         
         (execution-context-current-agent ctx)        
         (execution-context-current-agent             
          (execution-context-parent-context ctx)))))))
; Returns '("child-agent" "parent-agent")             
```

#### 4.5.5. Contracts

All exported functions are protected by contracts:

* `make-execution-context`: `(->* (string?) ((or/c execution-context?
  #f)) execution-context?)`

* `current-execution-context`: `(parameter/c (or/c execution-context?
  #f))`

* `with-new-context`: `(-> string? (-> any) any)`

#### 4.5.6. Error Handling

The module includes proper error checking:

* Both `make-execution-context` and `with-new-context` will raise an
  error if the `agent-id` is not a string

* Contract violations will be reported for any invalid arguments to the
  exported functions

### 4.6. Environment

#### 4.6.1. Overview

This module implements a lexical environment system for managing
variable bindings with support for nested scopes.

#### 4.6.2. Data Structures

```racket
(struct environment (bindings parent)         
    #:extra-constructor-name make-environment)
  bindings : hash?                            
  parent : (or/c environment? #f)             
```

Represents an environment that holds variable bindings.

* `bindings` - A hash table containing the variable bindings

* `parent` - Reference to parent environment or `#f` if none

#### 4.6.3. Functions

```racket
(make-environment parent) -> environment?
  parent : (or/c environment? #f)        
```

Creates a new environment with an optional parent environment.

```racket
; Create a base environment                   
(define base-env (make-environment #f))       
                                              
; Create a child environment                  
(define child-env (make-environment base-env))
```

```racket
(lookup-variable name env) -> any/c
  name : string?                   
  env : environment?               
```

Looks up a variable’s value in the environment chain. Searches the
current environment and then proceeds up through parent environments if
not found.

```racket
(define env (make-environment #f))    
(set-variable! "x" 42 env)            
(lookup-variable "x" env) ; Returns 42
```

```racket
(set-variable! name value env) -> void?
  name : string?                       
  value : any/c                        
  env : environment?                   
```

Sets a variable’s value in the specified environment.

```racket
(define env (make-environment #f))
(set-variable! "x" 42 env)        
```

```racket
(extend-environment vars vals base-env) -> environment?
  vars : (listof string?)                              
  vals : (listof any/c)                                
  base-env : environment?                              
```

Creates a new environment extending `base-env` with the given variables
and values. Raises an error if the number of variables doesn’t match the
number of values.

```racket
(define base-env (make-environment #f))
(define extended-env                   
  (extend-environment                  
    '("x" "y")                         
    '(1 2)                             
    base-env))                         
```

```racket
(define-variable! var val env) -> void?
  var : string?                        
  val : any/c                          
  env : environment?                   
```

Defines a new variable with the given value in the specified
environment. Raises an error if the variable name is not a string.

```racket
(define env (make-environment #f))
(define-variable! "x" 42 env)     
```

```racket
(find-defining-environment name env) -> (or/c environment? #f)
  name : string?                                              
  env : environment?                                          
```

Finds and returns the environment where the specified variable is
defined. Returns `#f` if the variable is not found in the environment
chain.

```racket
(define parent-env (make-environment #f))                     
(define child-env (make-environment parent-env))              
(define-variable! "x" 42 parent-env)                          
(find-defining-environment "x" child-env) ; Returns parent-env
```

#### 4.6.4. Examples

Here are some examples demonstrating the usage of the environment
system:

```racket
; Create a base environment                   
(define base-env (make-environment #f))       
                                              
; Define some variables                       
(define-variable! "x" 42 base-env)            
(define-variable! "y" 100 base-env)           
                                              
; Create a child environment                  
(define child-env (make-environment base-env))
                                              
; Variables from parent are accessible        
(lookup-variable "x" child-env) ; => 42       
                                              
; Define new variable in child                
(define-variable! "z" 200 child-env)          
                                              
; Parent can't see child's variables          
(lookup-variable "z" base-env) ; => #f        
                                              
; Extend environment with multiple bindings   
(define extended-env                          
  (extend-environment                         
    '("a" "b")                                
    '(1 2)                                    
    base-env))                                
```

#### 4.6.5. Contracts

All exported functions are protected by contracts:

* `make-environment`: `(->* () ((or/c environment? #f)) environment?)`

* `lookup-variable`: `(-> string? environment? any/c)`

* `set-variable!`: `(-> string? any/c environment? void?)`

* `extend-environment`: `(-> (listof string?) (listof any/c)
  environment? environment?)`

* `define-variable!`: `(-> string? any/c environment? void?)`

* `find-defining-environment`: `(-> string? environment? (or/c
  environment? #f))`

### 4.7. Interpreter Utilities

#### 4.7.1. Overview

This module provides utility functions used throughout the interpreter
implementation for handling common operations like caching, profiling,
and data manipulation.

#### 4.7.2. Caching Functions

```racket
(cache-get key) -> (or/c any/c #f)
  key : any/c                     
```

Retrieves a value from the interpreter cache using the provided key.
Returns \#f if the key is not found.

```racket
(define result (cache-get 'example-key))
```

```racket
(cache-set! key value) -> void?
  key : any/c                  
  value : any/c                
```

Stores a value in the interpreter cache with the specified key.

```racket
(cache-set! 'example-key "cached value")
```

```racket
(clear-cache!) -> void?
```

Removes all entries from the interpreter cache.

```racket
(clear-cache!)
```

#### 4.7.3. Profiling Utilities

```racket
(start-profile!) -> void?
```

Begins performance profiling of interpreter operations.

```racket
(start-profile!)
```

```racket
(stop-profile!) -> void?
```

Stops performance profiling and returns collected metrics.

```racket
(stop-profile!)
```

```racket
(with-profiling thunk) -> any/c
  thunk : (-> any/c)           
```

Executes the provided thunk with profiling enabled. Returns the result
of the thunk.

```racket
(with-profiling         
 (λ ()                  
   (perform-operation)))
```

#### 4.7.4. Debug Utilities

```racket
(debug-log message [#:level level]) -> void?  
  message : string?                           
  level : (or/c 'info 'warning 'error) = 'info
```

Logs a debug message at the specified level.

```racket
(debug-log "Processing started" #:level 'info)
```

```racket
(with-debug thunk) -> any/c
  thunk : (-> any/c)       
```

Executes the provided thunk with debug logging enabled. Returns the
result of the thunk.

```racket
(with-debug           
 (λ ()                
   (process-content)))
```

#### 4.7.5. Data Manipulation

```racket
(deep-copy value) -> any/c
  value : any/c           
```

Creates a deep copy of the provided value. Handles nested structures
including lists, vectors, and hash tables.

```racket
(define original (hash 'a 1 'b (list 1 2 3)))
(define copy (deep-copy original))           
```

```racket
(merge-environments env1 env2) -> environment?
  env1 : environment?                         
  env2 : environment?                         
```

Merges two environments, with env2 taking precedence for overlapping
bindings.

```racket
(define merged                               
  (merge-environments base-env override-env))
```

```racket
(sanitize-string input) -> string?
  input : string?                 
```

Sanitizes a string by removing or escaping unsafe characters.

```racket
(define safe-string                            
  (sanitize-string "input<with>special&chars"))
```

#### 4.7.6. File Operations

```racket
(ensure-directory! path) -> void?
  path : path-string?            
```

Ensures that the specified directory exists, creating it if necessary.

```racket
(ensure-directory! "cache/data")
```

```racket
(safe-file-write content path) -> void?
  content : any/c                      
  path : path-string?                  
```

Safely writes content to a file with atomic operations.

```racket
(safe-file-write  
 '(data structure)
 "output.dat")    
```

```racket
(read-file-content path) -> (or/c string? #f)
  path : path-string?                        
```

Reads the content of a file, returning \#f if the file cannot be read.

```racket
(define content                   
  (read-file-content "input.txt"))
```

#### 4.7.7. Error Handling

```racket
(with-error-handling  thunk                        
                     [#:on-error handler]) -> any/c
  thunk : (-> any/c)                               
  handler : (-> exn? any/c) = raise                
```

Executes a thunk with error handling, using the provided error handler.

```racket
(with-error-handling          
 (λ () (risky-operation))     
 #:on-error (λ (e)            
              (log-error e)   
              'default-value))
```

```racket
(format-error-message  msg                           
                      [#:details details]) -> string?
  msg : string?                                      
  details : (or/c string? #f) = #f                   
```

Formats an error message with optional details.

```racket
(define error-msg             
  (format-error-message       
   "Operation failed"         
   #:details "Invalid input"))
```

```racket
(struct exn:fail:interpreter exn:fail (message continuation-marks)
    #:extra-constructor-name make-exn:fail:interpreter)           
  message : string?                                               
  continuation-marks : continuation-mark-set?                     
```

Represents an interpreter-specific exception.

```racket
(raise (exn:fail:interpreter          
        "Interpretation failed"       
        (current-continuation-marks)))
```

## 5. License

This documentation and the associated software are provided under the
Apache License Version 2.0
