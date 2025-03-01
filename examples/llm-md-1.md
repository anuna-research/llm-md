### context >>>
title = "Example LLM-MD File"
system = "You are a helpful research assistant"
description = "Demonstrates key features of LLM-MD"
lang = "llm-md"
version = "1.0"
models = ["gpt-4", "claude-3-opus-20240229"]
temperature = 0.7

[agents]
default_model = "gpt-4"
max_tokens = 2000

[settings]
fetch_urls = true
debug = true

### User >>> Assistant
I need help analyzing this research paper. Can you help me break it down?

### Assistant >>> Researcher >>= Analyst Critic
I'll help coordinate the analysis of the paper. Let me break this down into steps:

1. First, let's have our Analyst examine the paper:

### Analyst >>>
I'll analyze the key components:

{{!! $ python analyze_paper.py --input paper.pdf}}

Based on the analysis, here are the key findings:
- Main hypothesis
- Methodology
- Results
- Limitations

### Critic >>>
Let me evaluate the analysis:

Strong points:
1. Clear methodology
2. Well-supported conclusions

Areas for improvement:
1. Sample size considerations
2. Potential biases

[Read more](https://example.com/research-methods) "Research Methodology Guide"

### Assistant >>> 
Thank you both. Let me summarize the findings:

```code
Analysis complete:
- Methodology: ✓
- Results: ✓
- Critique: ✓
```

Would you like me to focus on any specific aspect?

### User >>> Assistant >>> Summarizer
Yes, please focus on the methodology section.

### Summarizer >>>
Here's a concise summary of the methodology:

![Methodology Diagram](https://example.com/diagram.png) "Research Flow"

Key steps:
1. Data collection
2. Analysis
3. Validation

### Assistant >>>
Excellent summary. Let me add some context:

### user >>>

What is the output of;

{{!! @shell $ echo "Adding context to summary..."}}



### Assistant >>>

I notice that you've shared what appears to be a template or script for analyzing research papers, but there's no actual research paper provided for me to analyze. The text contains references to commands like "python analyze_paper.py" and placeholder content that would normally be filled in during an actual analysis.

If you have a specific research paper you'd like me to help you analyze, please share the paper (or key details from it) and I'd be happy to:

1. Identify the main hypothesis or research questions
2. Break down the methodology used
3. Summarize the key results and findings
4. Discuss limitations and implications
5. Evaluate the strength of the evidence

Once you share the paper details, I can provide a thoughtful analysis tailored to that specific research.
