### context >>>
lang = "llm-md"
system = "You are an expert command line interface designer and racket lang programmer"
model = "urn:llm:anthropic:claude-sonnet-4-20250214"
parameters = { temperature = 1, max_tokens = 32000, thinking = { type = "enabled", budget_tokens = 20000 } }
racket-guide = "llm-md/corpus/RACKET-GUIDE.md"
main-app = "./main.rkt"
man-page = "man/llm-md.1.md"
readme = "README.md"
user-docs = "pollen/user-docs.html.pm"
tech-docs =  "scribblings/index.scrbl"
main-docs = "docs/llm-md.md"
make-docs = "scripts/make-docs.sh"
parser = "src/parser/parser.rkt"
root-dir = "../"
hello = "echo 'hello world'"
list-files = "ls -la"
joker = "llm-md/conversations/test-agent.md"
patch = true
show-cost = true

### user >>> 

what are you doing?


### assistant >>>

<!-- message-cost: {"cost":{"amount":0.001265,"currency":"USD"},"performance":{"latency_seconds":4.59463427734375,"tps":38.95848705144025},"subtotal":{"amount":0.001265,"currency":"USD"},"timestamp":"2025-08-02T22:36:14Z","tokens":{"input":907,"output":179,"total":1086}} -->

```thinking

This seems to be a simple question asking what I'm doing. The context suggests I'm here to help with command line interface design and Racket programming, particularly by providing structured patches for code changes. Let me craft a clear response that explains my role.
```

I'm an AI assistant specialized in command line interface design and Racket programming. I'm here to help you with:

1. Designing effective command line interfaces
2. Writing and improving Racket code
3. Providing structured code patches in a clear format
4. Solving programming problems

I can suggest changes to existing files, create new files, or recommend deletions - all formatted as clear, structured patches that can be easily understood and applied.

How can I help with your Racket programming or command line interface design needs today?