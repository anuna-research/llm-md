# #lang llm-md

![llm-md logo](./docs/img/llm-md-logo-x-sm.jpg)

## llm <-> markdown

llm-md is a tool to parse and evaluate markdown-style files representing conversations with large-language models. Model responses are appended to the conversation file.

llm-md removes some magic and creates an artefact for prompts and conversations with LLMs that is compatible with any text editor.

llm-md can bring relevant system or network resources into the conversation.

This tool strives to be simple, extensible, and accessible. And fun!

## Running 

Install `llm-md`, provide the required LLM api keys in your env, then;

```bash
$ llm-md -i <your-file>.md
```

This will parse the file, expand the llm-md syntax, evaluate the conversation, and append the LLM response to the file.


### Key Syntax Elements

#### Agent Chains

- **Agents and Operations:** Agents are represented by their identifiers. Operations define the flow between agents.
  - Sequential Flow: `>>>`
  - Fan-Out: `>>=`
  - Fan-In: `=>>`

- **Agent Labels and References:** Agents can be labeled for referencing and creating loops.
  - Labeling an agent: `A:`
  - Referencing a labeled agent: `@A`
  - Example Loop:
    ```markdown
    A: >>> B >>> @A
    ```

- **Ending with an Operation:** An agent chain can end with an operation, and the intended recipient is inferred.
  - Example:
    ```markdown
    user >>>
    ```
    - The program infers the intended recipient of the message from `user` (the default LLM model)

#### Variables and Accessing Conversation Data

- **Variables:** Variables start with `@` and can be used within command blocks.
  - Simple variable: `@variableName`
  - Property access: `@variable.property`
  - Array indexing: `@variable[0]`

- **Special Variables:**
  - `@conversation`: Represents the current conversation document.
    - Access properties like `@conversation.messages.length`

#### Command Blocks and Control Statements

- **Command Blocks:** Enclosed in `{{` and `}}`, used for variable operations, control statements, and more.
  - Example:
    ```markdown
    {{
      @count = @conversation.messages.length
      if (@count >= 5) {
        @return @count
      }
    }}
    ```

- **Control Statements:**
  - `@return`: Exits the current loop or function, optionally with a value.
  - `@break`: Exits the current loop.
  - `@continue`: Skips to the next iteration of the loop.

#### Comments and Escaping

- **Comments:** Use `;;` at the beginning of a line to include a comment.
  - Example:
    ```markdown
    ;; This is a comment
    ```

- **Escaping Text:** Wrap text in triple backticks to prevent parsing as llm-md syntax.
  - Example:
    ```markdown
    ```
    This text is not parsed as llm-md syntax.
    ```
    ```

#### Links and Images

- **Links:** Use standard markdown link syntax.
  - Example:
    ```markdown
    [some-link](/uri "title")
    ```
    - Calls `process-link` on `/uri`, inserts the result into the conversation.

- **Images:** Use standard markdown image syntax.
  - Example:
    ```markdown
    ![some-image](/url "title")
    ```
    - Calls `process-image` on `/url`, inserts the result into the conversation.

#### Pending Responses

- **Pending Response Placeholder:** Use `??` to indicate where a response is pending.
  - Example:
    ```markdown
    The answer is ??
    ```

#### Shell Commands

- **Executing Shell Commands:**
  - General syntax: `{{@shell $ command}}`
  - Example:
    ```markdown
    {{@shell $ ls -l}}
    ```
    - Executes `ls -l` and inserts the output into the conversation.

#### User Messages

- **Defining Variables:**
  - Define a variable: `{{@greeting "hello world"}}`
  - Insert a variable: `{{@greeting}}`

### Conversation Context

Define conversation context at the beginning of the conversation:

```markdown
context >>>

lang: llm-md       /* default=llm-md */
model: <llm-model>
system: <system prompt>  /* optional */
log: <log-file>          /* optional */
my-file: ./some-file.txt
my-func: <some-function>
tools:
  <tool-name>: <tool-endpoint>
```

### Example Conversation

```markdown
user >>>

Hello, how are you?

ai >>>

I am an AI model designed to assist with your questions.

user >>>

{{@conversation.messages.length}}

```

In this example, `{{@conversation.messages.length}}` inserts the number of messages exchanged so far into the conversation.

### Loop Example with Agent Labels and References

```markdown
A: >>> B >>> @A

;; Loop from agent A to B and back to A
```

- **Explanation:**
  - Labels agent `A` with `A:`
  - Defines a flow from `A` to `B` and loops back to `A` using `@A`.

### Agent Chain Ending with an Operation

```markdown
user >>>

What's the weather like today?
```

- **Explanation:**
  - The agent chain ends with `>>>`, meaning the program will infer the intended recipient of the message from `user`.

### Control Statements in Command Blocks

```markdown
{{ 
  @count = @conversation.messages.length
  if (@count >= 5) {
    @return "Maximum message count reached."
  }
}}
```

- **Explanation:**
  - Uses `@return` to exit the current execution and return a message when the condition is met.
  
### **Agent Chain example**

```markdown
Start: User >>> Controller >>= (
  ( DataCollector1 >>> Preprocessor1 )
  ( DataCollector2 >>> Preprocessor2 )
  ( DataCollector3 >>> Preprocessor3 )
) =>> Aggregator >>> Analyzer >>> DecisionMaker {{
  @iteration += 1
  if (@iteration >= 3) {
    @return "Process completed after @iteration iterations."
  }
}} >>> Reporter >>> @Start
```
  
### **Visualization of an example Agent Chain:**


```plaintext

      +---------------+
      | Start: User   |
      +---------------+
             |
           '>>>'
             |
      +---------------+
      |  Controller   |
      +---------------+
             |
          '>>=' (Fan-Out)
             |
    +--------+--------+--------+
    |        |        |        |
    |        |        |        |
+-------------+  +-------------+  +-------------+
| DataCollector1 | DataCollector2 | DataCollector3 |
+-------------+  +-------------+  +-------------+
        |               |               |
      '>>>'           '>>>'           '>>>'
        |               |               |
  +-------------+  +-------------+  +-------------+
  | Preprocessor1 | Preprocessor2 | Preprocessor3 |
  +-------------+  +-------------+  +-------------+
        |               |               |
         \              |              /
          \             |             /
           \            |            /
            '-----------+-----------'
                        |
                      '=>>' (Fan-In)
                        |
                  +----------------+
                  |   Aggregator   |
                  +----------------+
                        |
                      '>>>'
                        |
                  +----------------+
                  |    Analyzer    |
                  +----------------+
                        |
                      '>>>'
                        |
                  +----------------+
                  | DecisionMaker  |
                  |{{ Loop Control }}|
                  +----------------+
                        |
                      '>>>'
                        |
                  +----------------+
                  |    Reporter    |
                  +----------------+
                        |
                      '>>>'
                        |
                      @Start
```
  

### vim;

```bash
echo 'map <F7> !llm-md %:p' >> ~/.vimrc
```

## BNF Grammar

```bnf
<llm-md-file> ::= (<message>)*

<message> ::= <agent-chain> <delimiter> <message-content>

<agent-chain> ::= <agent-element>
                  ( ( <whitespace>? <operation> <whitespace>? <agent-element> )* )
                  ( <whitespace>? <operation> )?    /* Allows ending with an operation */

<agent-element> ::= ( <agent-label>? <agent> )
                  | <node-reference>
                  | '(' <whitespace>? <agent-chain> <whitespace>? ')'

<agent-label> ::= <agent-identifier> ':'

<agent> ::= <agent-identifier>

<agent-identifier> ::= (<identifier-char>)+

<node-reference> ::= '@' <agent-identifier>  /* Reference to a labeled agent */

<operation> ::= '>>='    /* Fan-Out */
              | '>>>'    /* Sequential Flow */
              | '=>>'    /* Fan-In */

<delimiter> ::= <newline> <newline>    /* Double empty newline as the delimiter */

<message-content> ::= (<text> | <link> | <image> | <llm-md-command> | <comment> | <escaped-text> | <newline>)*

<text> ::= (<char>)+

<char> ::= Any Unicode character except control characters

<newline> ::= '\n' | '\r\n'

<whitespace> ::= ' ' | '\t'

<link> ::= '[' <text> ']' '(' <uri> ( <whitespace>? <optional-title> )? ')'

<image> ::= '![' <text> ']' '(' <uri> ( <whitespace>? <optional-title> )? ')'

<llm-md-command> ::= '{{' <force-modifier>? <command-content> '}}'

<force-modifier> ::= '!!'

<command-content> ::= <variable-operation>
                    | <control-statement>
                    | <shell-command>
                    | <pending-response>
                    | <comment>
                    | <text>

<variable-operation> ::= <variable> <whitespace>? <assignment-operator> <whitespace>? <expression>

<variable> ::= '@' <variable-name> ( ( '.' <property-name> ) | ( '[' <index> ']' ) )*

<variable-name> ::= (<identifier-char>)+

<property-name> ::= (<identifier-char>)+

<index> ::= <integer>

<integer> ::= <digit>+

<assignment-operator> ::= '=' | '+=' | '-=' | '*=' | '/='

<expression> ::= <value>
               | <variable>
               | <expression> <arithmetic-operator> <expression>
               | '(' <expression> ')'

<value> ::= <number-value> | <boolean-value> | <string-value>

<number-value> ::= <integer> | <float>

<boolean-value> ::= 'true' | 'false'

<string-value> ::= '"' <text> '"'

<float> ::= <digit>+ '.' <digit>+

<arithmetic-operator> ::= '+' | '-' | '*' | '/'

<control-statement> ::= '@return' ( <whitespace>? <expression> )?
                      | '@break'
                      | '@continue'

<shell-command> ::= <shell-definition> '$' <shell-command-content>

<shell-definition> ::= '@' <shell-name> | ε

<shell-command-content> ::= (<text> | <pending-response> | <llm-md-command>)+

<pending-response> ::= '??'

<comment> ::= ';;' <text> <newline>

<escaped-text> ::= '```' <text> '```'

<optional-title> ::= '"' <text> '"' | ε

<uri> ::= <text>  /* Should conform to RFC 3986 */

<digit> ::= '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9'

<identifier-char> ::= Any Unicode character except:
                      - Control characters
                      - Whitespace characters (' ', '\t', '\n', '\r')
                      - Operation symbols ('<', '>', '=', ':', '@')
                      - Parentheses ('(', ')')
                      - Terminator symbol ('_')
                      - Other special symbols as needed
```

---

**Note:** In this grammar context messages are  `<toml-content>`, now defined as `<text>`, representing content that conforms to the [TOML specification](https://toml.io/en). All detailed definitions of TOML syntax have been replaced by this reference, simplifying the grammar.
