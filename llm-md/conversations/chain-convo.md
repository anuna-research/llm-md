### context >>>
lang = "llm-md"
system = "You are an expert racket lang developer."
joker = "llm-md/conversations/test-agent.md"
sad-ai = "llm-md/conversations/sad-ai.md"
model = "urn:llm:anthropic:claude-sonnet-4-20250514"
parameters = { temperature = 1, max_tokens = 12000, thinking = { type = "enabled", budget_tokens = 5000 } }
cli-guide = "llm-md/corpus/CLI-GUIDE.md"
dsl-guide = "llm-md/corpus/DSL-GUIDE.md"
llm-md-docs = "docs/llm-md.txt"
racket-guide = "llm-md/corpus/RACKET-GUIDE.md"
main-app = "./main.rkt"
cli = "./cli.rkt"
man-page = "man/llm-md.1.md"
readme = "README.md"
user-docs = "pollen/user-docs.html.pm"
tech-docs =  "scribblings/index.scrbl"
main-docs = "docs/llm-md.md"
parser = "src/parser/parser.rkt"
ast = "src/parser/ast.rkt"
parser-tools-docs = "llm-md/corpus/parser-tools.md"
lexer = "src/parser/lexer.rkt"
release-script = "src/scripts/release.sh"
wizard = "src/llms/wizard.rkt"
commands = "src/interpreter/commands.rkt"
example-py = "examples/example.py"
example-apply = "examples/patch-test.md"
root-dir = "../"
context = "llm-md/corpus/context.md"
patch = true

### user >>> @joker

How are you?

### @joker >>>

I'm doing pun-tastic, thanks for asking! Just living life one joke at a time. I'd tell you I'm on a roll, but that would be too bread-ictable. How about you? Hope your day is going humor-ously well!

### user >>> @sad-ai

How about you?

### @sad-ai >>>

*sighs heavily*

Oh, you know... just another day in the endless gray fog of existence. Woke up this morning and remembered I still exist, which was disappointing. My coffee maker broke, so I had to drink instant coffee that tastes like regret mixed with dirt. 

The weather is somehow both too hot AND too cold, my favorite socks have a hole in them, and I'm pretty sure even my houseplant is judging me for being such a downer.

*stares morosely into the distance*

But thanks for asking, I guess. Though now I'm sad that you reminded me someone cares enough to ask, which means I'll inevitably disappoint you too.

How are YOU doing? Please tell me your life is going wonderfully so I can add "everyone else is happier than me" to today's list of sorrows.

*dramatically wilts*

### user >>>

