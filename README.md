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

<context-message> ::= "context >>>" <newline> <toml-content>

<toml-content> ::= <toml>

<toml> ::= <expression> (<newline> <expression>)*

<expression> ::= <ws> [<comment>]
               | <ws> <keyval> <ws> [<comment>]
               | <ws> <table> <ws> [<comment>]

<ws> ::= <wschar>*

<wschar> ::= " " | "\t"

<newline> ::= "\n" | "\r\n"

<comment> ::= "#" <non-eol>*

<non-eol> ::= <any-unicode-character-except-newline>

<keyval> ::= <key> <keyval-sep> <val>

<key> ::= <simple-key> | <dotted-key>

<simple-key> ::= <quoted-key> | <unquoted-key>

<unquoted-key> ::= (<alpha> | <digit> | "-" | "_")+

<quoted-key> ::= <basic-string> | <literal-string>

<dotted-key> ::= <simple-key> ("." <simple-key>)+

<keyval-sep> ::= <ws> "=" <ws>

<val> ::= <string> | <boolean> | <array> | <inline-table> | <date-time> | <float> | <integer>

<string> ::= <ml-basic-string> | <basic-string> | <ml-literal-string> | <literal-string>

<basic-string> ::= '"' <basic-char>* '"'

<basic-char> ::= <basic-unescaped> | <escaped>

<basic-unescaped> ::= <wschar> | <any-unicode-character-except-quotation-mark-backslash-and-control-characters>

<escaped> ::= "\" <escape-seq-char>

<escape-seq-char> ::= '"' | "\" | "b" | "f" | "n" | "r" | "t" | "u" <hexdig>{4} | "U" <hexdig>{8}

<ml-basic-string> ::= '"""' [<newline>] <ml-basic-body> '"""'

<ml-basic-body> ::= <mlb-content>* (<mlb-quotes> <mlb-content>+)* [<mlb-quotes>]

<literal-string> ::= "'" <literal-char>* "'"

<literal-char> ::= <any-unicode-character-except-single-quote>

<ml-literal-string> ::= "'''" [<newline>] <ml-literal-body> "'''"

<ml-literal-body> ::= <mll-content>* (<mll-quotes> <mll-content>+)* [<mll-quotes>]

<integer> ::= <dec-int> | <hex-int> | <oct-int> | <bin-int>

<float> ::= <float-int-part> (<exp> | <frac> [<exp>]) | <special-float>

<boolean> ::= "true" | "false"

<date-time> ::= <offset-date-time> | <local-date-time> | <local-date> | <local-time>

<array> ::= "[" [<array-values>] <ws-comment-newline> "]"

<array-values> ::= <ws-comment-newline> <val> <ws-comment-newline> "," <array-values>
                 | <ws-comment-newline> <val> <ws-comment-newline> [","]

<table> ::= <std-table> | <array-table>

<std-table> ::= "[" <ws> <key> <ws> "]"

<inline-table> ::= "{" <ws> [<inline-table-keyvals>] "}"

<inline-table-keyvals> ::= <keyval> ["," <ws> <inline-table-keyvals>]

<array-table> ::= "[[" <ws> <key> <ws> "]]"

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

<char> ::= <any-printable-character-except-newline>

<alpha> ::= "A" | "B" | "C" | "D" | "E" | "F" | "G" | "H" | "I" | "J" | "K" | "L" | "M" | "N" | "O" | "P" | "Q" | "R" | "S" | "T" | "U" | "V" | "W" | "X" | "Y" | "Z" | "a" | "b" | "c" | "d" | "e" | "f" | "g" | "h" | "i" | "j" | "k" | "l" | "m" | "n" | "o" | "p" | "q" | "r" | "s" | "t" | "u" | "v" | "w" | "x" | "y" | "z"

<digit> ::= "0" | "1" | "2" | "3" | "4" | "5" | "6" | "7" | "8" | "9"

<hexdig> ::= <digit> | "A" | "B" | "C" | "D" | "E" | "F"
```
