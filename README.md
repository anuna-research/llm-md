# #lang llmm-md

![llmm-md logo](./llmmmd-logo.png)

## LLM conversations as markdown files

llmm-md is a tool to parse and evaluate markdown-style files representing conversations with a large-language model.

llmm-md removes some magic and creates an artefact for prompts and conversations with LLMs that can shared and built upon using any text editor. 

This tool strives to be simple, extensible, and accessible.

## Syntax:

### `context>>>`

Define conversation context;

```markdown
model: <llm-model>
system: <system prompt>(optional)
log: <log-file>(optional)
foo: ./some-file.txt
my-func: <some-function>
```

### `user>>>`

User defined messages. 

`[link](/uri "title")` -> calls process-link on `/uri`, inserts the result to the conversation.

`![foo](/url "title")` -> calls process-image on `/url`, inserts the result to the conversation.

`{{foo}}` -> reads file-path from sytem, inserts the file contents

`{{!foo}}` -> reads file-path from sytem, recursively evaluates llmm-md files, inserts the result

`{{<<< my-func args}}` -> evaluates `my-func args` on system path, inserts the output string to the conversation.

### `ai>>>`

LLM response messages


## Running 

install `llmm-md`, provide the required LLM api keys in your env, then;

```bash
$ llmm-md <your-file>.md
```

This will parse the file, evaluate the conversation, and append the LLM response to the file.


## Text editor integration

### emacs;

```elisp
(defun run-llmm-md-on-buffer-file ()
  "Run llmm-md command on the current buffer's file asynchronously and refresh the buffer when done."
  (interactive)
  (let ((file-name (buffer-file-name)))
    (if file-name
        (progn
          (when (buffer-modified-p)
            (save-buffer))
          (let ((command (concat "llmm-md "
                                 (shell-quote-argument file-name)))
                (buffer (current-buffer)))
            (set-process-sentinel
             (start-process-shell-command "run-command" nil command)
             (lambda (process event)
               (when (string= event "finished\n")
                 (with-current-buffer buffer
                   (revert-buffer t t t))))))
        (message "Buffer is not visiting a file")))))
        
(global-set-key [f7] 'run-llmm-md-on-buffer-file)
```

### vim;

```bash
echo 'map <F7> !llmm-md %:p' >> ~/.vimrc
```
