# Racket Programming Agent Setup

This document shows how to set up and run the Racket programming agent with OpenAI GPT-5.

## Prerequisites

1. **OpenAI API Key**: Set your OpenAI API key as an environment variable:
   ```bash
   export OPENAI_API_KEY="your-api-key-here"
   ```

2. **Build LLM-MD**: Make sure the llm-md executable is built:
   ```bash
   raco exe -o llm-md main.rkt
   ```

## Running the Agent

Run the Racket programming agent:
```bash
./llm-md run agents/racket-programming-agent.md
```

## What the Agent Does

The agent demonstrates an iterative programming workflow:

1. **@programmer**: Implements Racket code based on requirements and feedback
2. **@reviewer**: Reviews code and provides improvement suggestions  
3. **Loop**: Uses the `!>>` operator to iterate until code meets quality standards
4. **Variables**: Maintains `code`, `feedback`, `tests`, and `requirements` across iterations
5. **Contracts**: Defines what each agent requires and provides

## Expected Output

The agent will:
- Implement a fibonacci sequence function in Racket
- Iteratively improve the code based on reviewer feedback
- Generate comprehensive tests
- Use proper Racket idioms and contracts
- Continue until the reviewer marks the code as production-ready

## Configuration

- **Model**: Uses OpenAI GPT-5 (`urn:llm:openai:gpt-5`)
- **Max Iterations**: Limited to 5 iterations via `max-iterations = 5`
- **Variable Scope**: All variables are `loop` scoped for persistence across iterations