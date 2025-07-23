#!/bin/bash

# LLM-MD Smoke Test Runner
# Run smoke tests for all available LLM providers

echo "🧪 Running LLM-MD Smoke Tests..."
echo "================================="
echo "These tests send: 'Please respond with exactly the word OK and nothing else.'"
echo "Expected response: 'OK' (or variants containing 'OK')"
echo ""

# Check if we're in the right directory
if [ ! -f "../main.rkt" ]; then
    echo "❌ Error: Please run this script from the smoke/ directory"
    exit 1
fi

# Run individual provider tests
echo "🔬 Testing OpenAI..."
raco test openai-smoke.rkt

echo -e "\n🔬 Testing Anthropic..."
raco test anthropic-smoke.rkt

echo -e "\n🔬 Testing Google..."
raco test google-smoke.rkt

echo -e "\n🔬 Testing Other Providers..."
raco test other-providers-smoke.rkt

echo -e "\n📊 Summary:"
echo "Tests completed. Check output above for results."
echo "✅ = API call successful"
echo "⚠ = Provider skipped (no API key or configuration issue)"
echo "❌ = Test failed"
