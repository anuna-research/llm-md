# LLM-MD Smoke Tests

This directory contains smoke tests for all LLM providers and models supported by LLM-MD. These tests make real API calls to verify that the integration works correctly.

## Overview

Smoke tests send a precise prompt asking the LLM to respond with exactly "OK" and validate:
- The API call succeeds
- The response contains "OK" (case-insensitive)
- No error messages are returned
- The integration pipeline works end-to-end

## Test Files

- `smoke-test.rkt` - Comprehensive tests for all providers
- `openai-smoke.rkt` - OpenAI-specific tests (GPT models, O1 models)
- `anthropic-smoke.rkt` - Anthropic Claude model tests
- `google-smoke.rkt` - Google Gemini model tests
- `other-providers-smoke.rkt` - Tests for Mistral, Cohere, Together AI, Perplexity, Ollama

## Running Tests

### Run all smoke tests:
```bash
raco test smoke/
```

### Run specific provider tests:
```bash
raco test smoke/openai-smoke.rkt
raco test smoke/anthropic-smoke.rkt
raco test smoke/google-smoke.rkt
```

### Run comprehensive test suite:
```bash
raco test smoke/smoke-test.rkt
```

## Required Environment Variables

The tests require API keys to be set as environment variables:

### Primary Providers:
- `OPENAI_API_KEY` - OpenAI API key
- `ANTHROPIC_API_KEY` - Anthropic API key
- `GOOGLE_API_KEY` - Google Gemini API key

### Additional Providers:
- `MISTRAL_API_KEY` - Mistral AI API key
- `COHERE_API_KEY` - Cohere API key
- `TOGETHER_API_KEY` - Together AI API key
- `PERPLEXITY_API_KEY` - Perplexity API key
- `OLLAMA_API_KEY` - Ollama API key (optional for local installs)

### Additional Providers (not commonly tested):
- `AI21_API_KEY` - AI21 Studio API key
- `STABILITY_API_KEY` - Stability AI API key
- `DEEPINFRA_API_KEY` - DeepInfra API key
- `LEMONFOX_API_KEY` - LemonFox AI API key
- `MOONSHOT_API_KEY` - Moonshot API key
- `SILICONFLOW_API_KEY` - SiliconFlow API key
- `DEEPBRICKS_API_KEY` - DeepBricks API key
- `VOYAGE_API_KEY` - Voyage AI API key
- `NOVITA_API_KEY` - Novita AI API key

## Expected Behavior

- Tests with available API keys will run and should pass
- Tests without API keys will be skipped with a warning message
- Failed tests indicate a problem with the provider integration
- Successful tests show a truncated response preview

## Example Output

```
🧪 OpenAI Smoke Tests
Testing OpenAI gpt-4o-mini... ✓ Response: 'OK'
Testing OpenAI gpt-3.5-turbo... ✓ Response: 'OK'

🧪 Anthropic Smoke Tests
Testing Anthropic claude-3-5-haiku-20241022... ✓ Response: 'OK'
Testing Anthropic claude-3-haiku-20240307... ✓ Response: 'OK'

⚠ Skipping Google tests - API configuration needs review
```

## Cost Considerations

These tests make real API calls and will incur minimal costs:
- Each test sends ~15-20 tokens as input (precise "OK" request)
- Responses are limited to 10 tokens (just "OK")
- Total cost per full test run is typically under $0.05

## Adding New Providers

To add smoke tests for new providers:

1. Add the provider to `provider-configs` in `src/llms/providers.rkt`
2. Add models to `provider-models` in `src/llms/models.rkt`
3. Add test cases to the appropriate smoke test file
4. Update this README with the required environment variable

## Troubleshooting

### Test Failures
- Verify API keys are correctly set
- Check network connectivity
- Ensure sufficient API quota/credits
- Review provider-specific rate limits

### Skipped Tests
- Set the required environment variables
- Verify API key format and permissions
- Check if the provider service is available
