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


## Syntax:

llm-md represents a conversation as an ordered list of messages in a markdown file;

```markdown
agent-x >>> agent-y

<message>
```

### `context >>>`

Define conversation context;

```markdown
lang: <llm-md>(default=llm-md)
model: <llm-model>
system: <system prompt>(optional)
log: <log-file>(optional)
my-file: ./some-file.txt
my-func: <some-function>
tools:
  <tool-name>: <tool-endpoint>
```

### `user >>>`

User defined messages. 

`[some-link](/uri "title")` -> calls process-link on `/uri`, inserts the result to the conversation.

`![some-image](/url "title")` -> calls process-image on `/url`, inserts the result to the conversation.

`{{@my-file}}` -> reads file from system, inserts the file contents.

`{{!! my-file}}` -> reads file from system, recursively expands llm-md syntax, inserts the result

`{{@shell(optional, default=bash) $ my-func args}}` -> evaluates `my-func args` with specified tool, inserts the output string to the conversation.

`;;` -> comment line, ignored during evaluation.

`
```<escaped-text>```
` 
-> escape llm-md syntax.

`??` -> the pending message response.

`{{@greeting "hello world"}}` -> define variable.

`{{@greeting}}` -> insert variable into document.

### `ai >>>`

LLM response messages

## Text editor integration

### emacs;

```elisp
(defun run-llm-md-on-buffer-file ()
  "Run llm-md command on the current buffer's file asynchronously and refresh the buffer when done."
  (interactive)
  (let ((file-name (buffer-file-name)))
    (if file-name
        (progn
          (when (buffer-modified-p)
            (save-buffer))
          (let ((command (concat "llm-md "
                                 (shell-quote-argument file-name)))
                (buffer (current-buffer)))
            (set-process-sentinel
             (start-process-shell-command "run-command" nil command)
             (lambda (process event)
               (when (string= event "finished\n")
                 (with-current-buffer buffer
                   (revert-buffer t t t))))))
        (message "Buffer is not visiting a file")))))
        
(global-set-key [f7] 'run-llm-md-on-buffer-file)
```

### vim;

```bash
echo 'map <F7> !llm-md %:p' >> ~/.vimrc
```

## BNF Grammar

```bnf
<llm-md-file> ::= (<message>)*

<message> ::= <agent-chain> <delimiter> <message-content>

<agent-chain> ::= <agent-element> ( <whitespace>? <operation> <whitespace>? <agent-element> )*

<agent-element> ::= <agent>
                  | '(' <whitespace>? <agent-chain> <whitespace>? ')'

<agent> ::= <agent-identifier>
          | <terminator>

<agent-identifier> ::= (<identifier-char>)+

<identifier-char> ::= Any Unicode character except:
                      - Control characters
                      - Whitespace characters (' ', '\t', '\n', '\r')
                      - Operation symbols ('<', '>', '=')
                      - Parentheses ('(', ')')
                      - Terminator symbol ('_')
                      - Other special symbols as needed

<operation> ::= '>>='    /* Fan-Out */
              | '>>>'    /* Sequential Flow */
              | '=>>'    /* Fan-In */

<terminator> ::= '_'     /* Indicates the termination of a conversation path */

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

<command-content> ::= <shell-command> | <variable-operation> | <pending-response>

<shell-command> ::= <shell-definition> '$' <shell-command-content>

<shell-definition> ::= '@' <shell-name> | ε

<shell-command-content> ::= (<text> | <pending-response> | <llm-md-command>)+

<variable-operation> ::= '@' <variable-name> ( <whitespace> <variable-value> )?

<pending-response> ::= '??'

<variable-value> ::= <string-value> | <number-value> | <boolean-value> | <pending-response> | <llm-md-command>

<string-value> ::= '"' <text> '"'

<number-value> ::= <integer> | <float>

<boolean-value> ::= 'true' | 'false'

<integer> ::= <digit>+

<float> ::= <digit>+ '.' <digit>+

<comment> ::= ';;' <text> <newline>

<escaped-text> ::= '```' <text> '```'

<optional-title> ::= '"' <text> '"' | ε

<uri> ::= <text>  /* Should conform to RFC 3986 */

<shell-name> ::= <text>

<variable-name> ::= <text>

<text> ::= <char>+

<char> ::= /* Any Unicode character except control characters */

<digit> ::= '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9'
```

---

**Note:** In this grammar, `<toml-content>` is now defined as `<text>`, representing content that conforms to the [TOML specification](https://toml.io/en). All detailed definitions of TOML syntax have been replaced by this reference, simplifying the grammar.
