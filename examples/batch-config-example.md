# Batch Processing Configuration Example

This example demonstrates how to configure batch processing using the new `batch` parameter in LLM-MD context files.

## Context Configuration

### context >>>
model = "urn:llm:anthropic:claude-3-haiku-20240307"
parameters = { temperature = 0.7, max_tokens = 1000, batch = true }
### context <<<

## Example Usage

When the `batch = true` parameter is set in the context, all LLM requests in this file will be processed using batch mode instead of real-time API calls.

```llm-md
## Request 1
What is the capital of France?

## Request 2  
Explain quantum computing in simple terms.

## Request 3
Write a haiku about programming.
```

## Configuration Options

You can also configure batch processing with more specific settings:

### context >>>
model = "urn:llm:anthropic:claude-3-haiku-20240307"  
parameters = { 
  temperature = 0.7, 
  max_tokens = 1000, 
  batch = { 
    enabled = true, 
    max_requests = 50,
    poll_interval = 30 
  } 
}
### context <<<

## Benefits of Batch Processing

- **Cost Efficiency**: Batch processing typically costs 50% less than real-time API calls
- **Higher Throughput**: Process many requests simultaneously  
- **Resource Optimization**: Better utilization of API rate limits
- **Suitable for**: Document processing, bulk analysis, non-interactive workflows

## When to Use Batch Mode

- ✅ Processing multiple documents or sections
- ✅ Bulk content generation or analysis
- ✅ Background processing tasks
- ✅ Cost-sensitive applications

- ❌ Interactive chat applications
- ❌ Real-time responses needed
- ❌ Single request processing
- ❌ Streaming responses required

## Implementation Status

**Current Status**: Batch processing infrastructure is implemented with:
- ✅ Generic batch processing framework in `src/llms/batch.rkt`
- ✅ Anthropic batch API integration
- ✅ Configurable parsers and endpoints
- ✅ Parameter handling in configuration system
- 🚧 Context file integration (in progress)
- 🚧 CLI flag support (in progress)

**Next Steps**: 
1. Complete integration with context evaluation system
2. Add batch request accumulation and processing
3. Implement result retrieval and formatting
4. Add comprehensive testing and examples
