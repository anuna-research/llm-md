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
<llm-md-file> ::= <message>*

<message> ::= <agent-message> | <context-message>

<agent-message> ::= <agent-chain> <newline> <message-content>

<agent-chain> ::= <fan-out-chain> | <sequential-chain>

<fan-out-chain> ::= <agent-identifier> ">>=" <agent-list> (">>>" <agent-identifier> | "=>>" <balanced-target-list>)

<sequential-chain> ::= <agent-identifier> (">>>" <agent-identifier>)+

<agent-list> ::= <agent-identifier> <whitespace> <agent-identifier>

<balanced-target-list> ::= <target> <whitespace> <target>

<target> ::= <agent-identifier> | <parallel-chain> | <message-terminator>

<parallel-chain> ::= <agent-identifier> ("(" <sequential-chain> ")")*

<agent-identifier> ::= "user" | "ai" | "@" <text> | <text> | ε

<message-terminator> ::= "_"

<message-content> ::= (<text> | <link> | <image> | <llm-md-command> | <comment> | <escaped-text>)*

<context-message> ::= "context >>>" <newline> <yaml-content>

<yaml-content> ::= <yaml-document>

<yaml-document> ::= <yaml-node>

<yaml-node> ::= <yaml-scalar> | <yaml-mapping> | <yaml-sequence>

<yaml-scalar> ::= <yaml-string> | <yaml-number> | <yaml-boolean> | <yaml-null>

<yaml-string> ::= <quoted-string> | <unquoted-string> | <multi-line-string>

<quoted-string> ::= '"' <text> '"' | "'" <text> "'"

<unquoted-string> ::= <text>

<multi-line-string> ::= "|" <newline> <indented-text> | ">" <newline> <indented-text>

<yaml-number> ::= <integer> | <float>

<yaml-boolean> ::= "true" | "false"

<yaml-null> ::= "null" | "~"

<yaml-mapping> ::= <yaml-block-mapping> | <yaml-flow-mapping>

<yaml-block-mapping> ::= (<yaml-block-map-entry> <newline>)+

<yaml-block-map-entry> ::= <yaml-key> ":" <ws> <yaml-node>

<yaml-flow-mapping> ::= "{" <yaml-flow-map-entry> ("," <yaml-flow-map-entry>)* "}"

<yaml-flow-map-entry> ::= <yaml-key> ":" <ws> <yaml-node>

<yaml-sequence> ::= <yaml-block-sequence> | <yaml-flow-sequence>

<yaml-block-sequence> ::= (<yaml-block-seq-entry> <newline>)+

<yaml-block-seq-entry> ::= "-" <ws> <yaml-node>

<yaml-flow-sequence> ::= "[" <yaml-node> ("," <yaml-node>)* "]"

<yaml-key> ::= <yaml-string>

<indented-text> ::= (<indent> <text> <newline>)+

<link> ::= "[" <text> "](" <uri> <optional-title> ")"

<image> ::= "![" <text> "](" <uri> <optional-title> ")"

<llm-md-command> ::= "{{" <force-modifier>? <command-content> "}}"

<force-modifier> ::= "!!"

<command-content> ::= <shell-command> | <variable-operation> | <pending-response>

<shell-command> ::= <shell-definition> "$" <shell-command-content>

<shell-definition> ::= "@" <shell-name> | ε

<shell-command-content> ::= (<text> | <pending-response> | <llm-md-command>)+

<variable-operation> ::= "@" <variable-name> (" " <variable-value>)?

<pending-response> ::= "??"

<variable-value> ::= <string-value> | <number-value> | <boolean-value> | <pending-response> | <llm-md-command>

<string-value> ::= '"' <text> '"'

<number-value> ::= <integer> | <float>

<boolean-value> ::= "true" | "false"

<comment> ::= ";;" <text> <newline>

<escaped-text> ::= "```" <text> "```"

<optional-title> ::= " \"" <text> "\"" | ε

<uri> ::= <text>  /* Should conform to RFC 3986 */

<shell-name> ::= <text>

<variable-name> ::= <text>

<text> ::= <char>+

<integer> ::= "-"? <digit>+

<float> ::= "-"? <digit>+ "." <digit>+

<ws> ::= <space>*

<indent> ::= "  " | "\t"

<newline> ::= "\n" | "\r\n"

<whitespace> ::= " " | "\t"

<space> ::= " " | "\t"

<char> ::= <any-printable-character-except-newline>

<digit> ::= "0" | "1" | "2" | "3" | "4" | "5" | "6" | "7" | "8" | "9"
```
