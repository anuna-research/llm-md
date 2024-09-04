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

`{{@my-file}}` -> reads file from sytem, inserts the file contents.

`{{!! my-file}}` -> reads file from sytem, recursively expands llm-md syntax, inserts the result

`{{<shell>(optional, default=bash) $ my-func args}}` -> evaluates `my-func args` with specified tool, inserts the output string to the conversation.

`;;` -> comment line, ignored during evaluation.

`
```<escaped-text>```
` 
-> escape llm-md syntax.

`??` -> the future model response.

`{{@greeting "hello world"}}` -> define variable.

`{{@greeting}}` -> insert variable into document.

`{{?? | bar}}` -> pipes the future model response to bar, inserts the result to the conversation.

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

<agent-chain> ::= <agent-identifier> (">>>" <agent-identifier>)+

<agent-identifier> ::= <text>

<message-content> ::= <user-content> | <ai-content>

<user-content> ::= (<text> | <link> | <image> | <file-insertion> | \
                    <shell-command> | <comment> | <escaped-text> | \
                    <future-response-command>)*

<ai-content> ::= <text>

<context-message> ::= "context >>>" <newline> <yaml-content>

<yaml-content> ::= <yaml-item>*

<yaml-item> ::= <yaml-key> ":" <yaml-value> <newline>
               | <yaml-key> ":" <newline> <yaml-block>

<yaml-block> ::= <indent> <yaml-item>+

<yaml-key> ::= <text>

<yaml-value> ::= <user-content> | <yaml-list>

<yaml-list> ::= <newline> (<indent> "- " <user-content> <newline>)+

<link> ::= "[" <text> "](" <uri> <optional-title> ")"

<image> ::= "![" <text> "](" <uri> <optional-title> ")"

<file-insertion> ::= <simple-file-insertion> | <recursive-file-insertion>

<simple-file-insertion> ::= "{{" <file-name> "}}"

<recursive-file-insertion> ::= "{{!!" <file-name> "}}"

<shell-command> ::= "{{" <optional-shell> "$" <command> "}}"

<comment> ::= ";;" <text> <newline>

<escaped-text> ::= "```" <text> "```"

<future-response-command> ::= "{{?? |" <command> "}}"

<optional-shell> ::= <shell-name> | ε

<optional-title> ::= " \"" <text> "\"" | ε

<file-name> ::= <text>

<uri> ::= <text>  /* Should conform to RFC 3986 */

<command> ::= <text>

<shell-name> ::= <text>

<text> ::= <char>+

<char> ::= <any-printable-character>

<indent> ::= "  " | "\t"

<newline> ::= "\n" | "\r\n"
```
