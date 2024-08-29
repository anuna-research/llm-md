# #lang llmmd
## LLM conversations as markdown files

llmmd is a tool to parse and evaluate markdown-style files representing conversations with a large-language model.

The motivation is to take some of the magic out and create an artefact for prompts and conversations with AI that can shared and built upon using any text editor. 

This tool strives to be simple, extensible, and accessible.

## Syntax:

### `context>>>`

Define conversation context;

```markdown
model: <llm-model>
system: <system prompt>
log: <log-file>
foo: ./some-file.txt
my-func: <some-function>
process-link: <custom-link-processor>
process-image: <custom-image-processor>
```

### `user>>>`

User defined messages. 

`[link](/uri "title")` -> calls process-link on `/uri`, inserts the result to the conversation.

`![foo](/url "title")` -> calls process-image on `/url`, inserts the result to the conversation.

`{{foo}}` -> reads file-path from sytem, inserts the file content

`{{!foo}}` -> reads file-path from sytem, recursively evaluates llmmd files, inserts the file content

`{{<<< my-func args}}` -> evaluates `my-func args` on system path and inserts the output string to the conversation.

### `ai>>>`

LLM response messages
