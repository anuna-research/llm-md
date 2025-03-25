### context >>>
lang = "llm-md"
system = "You are an expert racket lang developer."
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
parameters = { temperature = 1, max_tokens = 64000, thinking = { type = "enabled", budget_tokens = 12000 } }
cli-guide = "llm-md/corpus/CLI-GUIDE.md"
dsl-guide = "llm-md/corpus/DSL-GUIDE.md"
llm-md-docs = "docs/llm-md.txt"
racket-guide = "llm-md/corpus/RACKET-GUIDE.md"
main-app = "./main.rkt"
man-page = "man/llm-md.1.md"
readme = "README.md"
user-docs = "pollen/user-docs.html.pm"
tech-docs =  "scribblings/index.scrbl"
main-docs = "docs/llm-md.md"
parser = "src/parser/parser.rkt"
parser-tools-docs = "llm-md/corpus/parser-tools.md"
lexer = "src/parser/lexer.rkt"
release-script = "src/scripts/release.sh"
wizard = "src/llms/wizard.rkt"
commands = "src/interpreter/commands.rkt"

### user >>>

Your task is to contiune implementing the parsing and interpretation of markdown style image links in our cli tool llm-md.

Make these ammendments to the parser;

- Relative file paths should be valid;

```
![](./some/file.png)
```

- URLs to images should also be valid;

```
![](http://llm.md/some-image.png)
```

- llm-md commands should be valid, provided they evaluate to a valid file-path or image url

```
my-image = "http://llm.md/some-image.png"

![]({{@my-image}})

OR

![](@my-image)
```

We will need to update our parser to handle these new requirments.

It may be best to update our image ast to deliniate the image into url, file-path, or llm-md-command.

Then, we need to update our response formatters for openai and anthropic;

see;
[images in anthropic](https://docs.anthropic.com/en/api/messages-examples)
[images in openai](https://platform.openai.com/docs/guides/images)


Here is our main.rkt;

{{@main-app}}

Here is our src code

{{$ code2prompt ./src --json}}

Here is our project documentation;

{{@main-docs}}

Follow our code style guide;

{{@racket-guide}}
