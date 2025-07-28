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

Hi how are you?


### assistant >>>

<!-- message-cost: {"cost":{"amount":0.001173,"currency":"USD"},"performance":{"latency_seconds":3.73755908203125,"tps":35.584721761165724},"subtotal":{"amount":0.001173,"currency":"USD"},"timestamp":"2025-07-28T22:31:29Z","tokens":{"input":907,"output":133,"total":1040}} -->

```thinking

The user just sent a greeting without specifying any specific task or problem to solve. Since I'm supposed to be an expert in command line interface design and Racket programming, I should respond professionally while indicating my readiness to help with those specific topics.
```

Hello! I'm doing well, thank you for asking. I'm ready to help you with command line interface design and Racket programming. What project or problem would you like assistance with today? Whether you're designing a CLI tool, working on a Racket program, or have questions about either topic, I'm here to help.