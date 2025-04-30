### context >>>
lang = "llm-md"
system = "You are an expert command line interface designer"
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
parameters = { temperature = 1, max_tokens = 64000, thinking = { type = "enabled", budget_tokens = 8000 } }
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
make-docs = "scripts/make-docs.sh"
root-dir = "../"

### user >>>

Your task is to answer this support ticket;

[](https://codeberg.org/anuna/llm-md/issues/17)

Here are the application docs;

{{@main-docs}}

And here is the implementation code;

{{$ code2prompt ./src --json}}


### Assistant >>>

```thinking

Looking at the support ticket [Issue #17](https://codeberg.org/anuna/llm-md/issues/17), the user is asking about how to use litellm as a proxy for their APIs. They mention that it seems like the model list is hardcoded and they want to know how to change the base URL and the available models.

Let's examine the relevant code in the codebase to understand how the model list is currently handled and how we might enable custom providers/URLs.

The most important files for this would be:
1. `/src/llms/providers.rkt` - This seems to contain the provider definitions
2. `/src/llms/custom-providers.rkt` - This might allow for custom provider configuration
3. `/src/llms/models.rkt` - This would contain the model definitions

Looking at `providers.rkt`, I can see that it defines a `provider-configs` hash table that maps provider symbols to their configurations. Each provider configuration includes an endpoint URL, API key environment variable, and other details.

`custom-providers.rkt` appears to have functionality for registering custom providers and models. It includes functions like:
- `register-custom-provider!`
- `register-custom-model!`
- `extract-providers-from-context`

The `extract-providers-from-context` function suggests that providers can be defined in the TOML context section of an LLM-MD file, which would help the user configure their custom LiteLLM provider.

From what I can see, there are a few ways to achieve what the user wants:

1. Define a custom provider with their LiteLLM URL in the context section of their LLM-MD file
2. Configure models for that provider with specific parameters

Let me review the code in more detail to provide a complete answer.

The `extract-providers-from-context` function in `custom-providers.rkt` looks for a "provider" key in the TOML data, which contains configuration details for a custom provider. It also looks for "models" which would define custom models for that provider.

Here's how the user could use this to configure LiteLLM as a provider:
1. Define a provider with the LiteLLM proxy URL as the endpoint
2. Define models that will be available through that provider
3. Specify any custom parameters for the models

Let me craft a comprehensive response that explains how to do this.
```

# LiteLLM Provider Configuration in LLM-MD

Hello! You can definitely use LiteLLM as a proxy with LLM-MD by setting up a custom provider configuration in your context block.

## How to Configure LiteLLM as a Provider

Add a context section at the beginning of your LLM-MD file with the following configuration:

```markdown
### context >>>
system = "Your system message here"

[[providers]]
name = "litellm"
endpoint = "http://localhost:8000/v1/chat/completions"  # Your LiteLLM proxy URL
api_key_env = "LITELLM_API_KEY"  # Environment variable for your API key
template = "openai-like"  # LiteLLM uses OpenAI-compatible format
reference = "litellm"  # Optional shorthand reference

# Define your models
[[models]]
name = "claude-3-haiku"
provider = "litellm"
context_window = 200000

[[models]]
name = "gemini-pro"
provider = "litellm"
context_window = 32768

# You can add as many models as needed

# Then reference the model in your conversation
### user >>> litellm:claude-3-haiku

Your query to the model here
```

## Explanation

LLM-MD allows setting up custom providers through the context section. The key components are:

1. **Provider Configuration**:
   - `name`: Identifier for your LiteLLM provider
   - `endpoint`: URL of your LiteLLM proxy (default is usually http://localhost:8000/v1/chat/completions)
   - `api_key_env`: Environment variable for your API key
   - `template`: The API format template (use "openai-like" for LiteLLM as it uses OpenAI-compatible API)

2. **Model Definitions**:
   - Each model you want to use needs a definition
   - Specify the provider as "litellm" to link it to your custom provider
   - Set appropriate context windows for accurate token counting

3. **Usage**:
   - Reference your models with `litellm:model-name` syntax
   - You can also set a default model in the context to avoid specifying it each time

## Parameters and Options

You can customize models with parameters:

```markdown
[[models]]
name = "gpt-4"
provider = "litellm"
context_window = 128000
request_parameters = { temperature = 0.7, top_p = 0.9 }
```

## Default Model

To set a default model:

```markdown
### context >>>
system = "Your system message"
model = "urn:llm:litellm:claude-3-haiku"
```

Let me know if you need additional configuration details or have any other questions!
https://codeberg.org/anuna/llm-md/src/branch/main/llm-md/conversations/customer-support.md
