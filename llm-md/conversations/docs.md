### context >>>
lang = "llm-md"
system = "You are an expert command line interface designer"
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
parameters = { temperature = 1, max_tokens = 64000, thinking = { type = "enabled", budget_tokens = 8000 } }
cli-guide = "llm-md/corpus/CLI-GUIDE.md"
dsl-guide = "llm-md/corpus/DSL-GUIDE.md"
llm-md-docs = "docs/llm-md.txt"
racket-guide = "llm-md/corpus/RACKET-GUIDE.md"
main = "main.rkt"
man-page = "man/llm-md.1.md"
readme = "README.md"
wizard = "src/llms/wizard.rkt"
user-docs = "pollen/user-docs.html.pm"
tech-docs =  "scribblings/index.scrbl"

### user >>>

Lets update our documentation to reflect the new cli flag

--splice

or using stdin to splice into an input control statement of a given file.


{{@main}}

Only update the relevant sections in;

1. Update our man page;

{{@man-page}}

2. Upadate our readme;

{{@readme}}

3. Update our pollen user-docs;

{{@user-docs}}

4. Update our scribble tech-docs;

{{@tech-docs}}


### Assistant >>>

```thinking

I need to update the documentation to reflect the new CLI flag `--splice` that allows users to provide content to splice into an input control statement (`{{@input}}`) in an LLM-MD file. This functionality can also be achieved by piping content via stdin.

Let's break down the updates needed:

1. Update the man page
2. Update the README.md
3. Update the Pollen user docs
4. Update the Scribble tech docs

Let me work through each of these systematically:

## 1. Update the Man Page

The man page should include:
- A new entry in the OPTIONS section for `--splice` 
- Update the EXAMPLES section to show how to use it
- Make sure piping via stdin is also documented

## 2. Update the README.md

The README needs:
- Add the new flag to any CLI examples section
- Include examples showing both methods (--splice and piping via stdin)

## 3. Update the Pollen User Docs

Need to:
- Add information about input splicing in the appropriate section 
- Show examples of both methods

## 4. Update the Scribble Tech Docs

Need to:
- Add the new flag to the options list
- Show examples for both methods

Let me craft these updates one by one:

### Man Page Updates

I need to add a new option to the OPTIONS section:
```
**--splice**=*FILE-OR-TEXT*
: Content to splice into {{@input}} tags in the LLM-MD file
```

And add examples:
```
Splice content from a file into an LLM-MD file with {{@input}} tags:
: **llm-md evaluate input.md --splice content.txt**

Use content from stdin to splice into an LLM-MD file:
: **echo 'hello world' | llm-md evaluate input.md**
```

### README Updates

I need to add to the Command Line Options section:
```bash
--splice FILE-OR-TEXT        # Content to splice into {{@input}} tags
```

And add examples:
```bash
# Splice content from file into {{@input}} in prompt
llm-md evaluate input.md --splice content.txt

# Pipe content from stdin into {{@input}} in prompt
echo "hello world" | llm-md evaluate input.md
```

### Pollen User Docs Updates

I should add a new section or update the "Commands and Variables" section to include:
```
◊h3{Input Splicing}

◊p{You can splice external content into your prompts using the {{@input}} tag:}

◊pre{◊code[#:class "markdown"]{
### user >>>
Here's the text to analyze: {{@input}}
}}

◊p{To provide the input content, you can use either:}

◊pre{◊code[#:class "bash"]{
# Using the --splice flag
llm-md evaluate input.md --splice content.txt

# Or piping from stdin
echo "This is the text to analyze" | llm-md evaluate input.md
}}
```

### Scribble Tech Docs Updates

I need to add to the Options section:
```
@tt{--splice <file-or-text>}
@linebreak{}
@hspace[2]Content to splice into {{@input}} tags in the LLM-MD file
```

And add examples:
```
@tt{llm-md evaluate file.md --splice content.txt}
@linebreak{}
@hspace[2]Splice content from file into {{@input}} tags

@tt{echo "hello world" | llm-md evaluate file.md}
@linebreak{}
@hspace[2]Pipe content from stdin into {{@input}} tags
```

Now let me go through the documents provided and make these changes.
```

# CLI Documentation Updates for `--splice` Flag

I'll update the documentation to reflect the new `--splice` flag and stdin input functionality for splicing content into LLM-MD files.

## 1. Man Page Updates

```
**--splice**=*CONTENT-OR-FILE*
: Content to splice into {{@input}} tags in the LLM-MD file
```

Adding to EXAMPLES section:
```
Splice content into input control statements:
: **llm-md input.md --splice hello-world.txt**   Splice file content into {{@input}}
: **echo 'hello world' | llm-md input.md**       Splice stdin into {{@input}}
```

## 2. README Updates

In the Command Line Options section:
```bash
--splice CONTENT-OR-FILE     # Content to splice into {{@input}} tags
```

Adding examples:
```bash
# Splice content from a file into {{@input}} tags
llm-md input.md --splice hello-world.txt

# Pipe content from stdin into {{@input}} tags
echo "hello world" | llm-md input.md
```

## 3. Pollen User Docs Updates

I'll add a section about input splicing in the Commands and Variables section:

```
◊h3{Input Splicing}

◊p{You can dynamically insert external content into your prompts using the {{@input}} tag:}

◊pre{◊code[#:class "markdown"]{
### user >>>
Please analyze this text: {{@input}}
}}

◊p{There are two ways to provide the content:}

◊margin{Input splicing is perfect for workflow automation and integrating llm-md into scripts and pipelines.}

◊pre{◊code[#:class "bash"]{
# Using the --splice flag with a file
llm-md evaluate input.md --splice data.txt

# Or using the --splice flag with direct content
llm-md evaluate input.md --splice "Text to analyze"

# Or piping content directly from stdin
cat data.txt | llm-md evaluate input.md
}}
```

## 4. Scribble Tech Docs Updates

In the OPTIONS section:
```
@tt{--splice <content-or-file>}
@linebreak{}
@hspace[2]Content to splice into {{@input}} tags in the LLM-MD file
```

And adding these examples:
```
@tt{echo 'hello world' | llm-md file.md}
@linebreak{}
@hspace[2]Splice 'hello world' into {{@input}}

@tt{llm-md input.md --splice hello-world.txt}
@linebreak{}
@hspace[2]Splice content from hello-world.txt into {{@input}}
```

These updates comprehensively document both methods for providing content to splice into the `{{@input}}` control statement:
1. Using the `--splice` flag to specify content or a file
2. Piping content via stdin

The documentation now clearly explains this functionality across all documentation formats, maintaining consistency in the examples and explanations.
