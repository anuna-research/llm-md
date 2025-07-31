# Agent Knowledge Management

## Overview

A practical enhancement to the non-monotonic reasoning system that integrates cleanly with LLM-MD's existing agent architecture. Uses existing context variables and agent state management for belief storage and revision.

## Key Features

### ✅ **Simple & Practical**
- Uses existing agent state and context system
- No complex new data structures 
- Integrates seamlessly with current agent loops

### ✅ **Belief Management**
- Add beliefs with confidence levels
- Update beliefs as new information arrives
- Query specific agent beliefs
- Confidence threshold filtering

### ✅ **Agent Collaboration**
- Merge beliefs from multiple agents
- Simple consensus mechanisms
- Conflict resolution through confidence weighting

### ✅ **Non-Monotonic Integration**
- Belief revision when new information contradicts old
- Default reasoning with exceptions
- Works with existing circumscription logic

## API Reference

### Core Functions
```racket
;; Add a belief to an agent
(add-agent-belief! agent-id proposition confidence source)

;; Update existing belief confidence
(update-agent-belief! agent-id proposition new-confidence)

;; Query a specific belief
(query-agent-belief agent-id proposition)

;; Get high-confidence beliefs
(get-agent-confident-beliefs agent-id [threshold])

;; Check if agent believes something
(agent-believes? agent-id proposition)

;; Merge beliefs from multiple agents
(merge-agent-beliefs source-agent-ids target-agent-id)

;; Set confidence threshold
(set-agent-confidence-threshold! agent-id threshold)
```

### Tool Operations
```
agent-knowledge:add-belief
agent-knowledge:update-belief  
agent-knowledge:query-belief
agent-knowledge:get-confident-beliefs
agent-knowledge:merge-beliefs
agent-knowledge:set-confidence-threshold
agent-knowledge:agent-believes
```

## Usage Example

```racket
;; Add belief to security agent
(add-agent-belief! "security-agent" 
                   (proposition 'vulnerability '(sql-injection))
                   0.9 "static-analysis")

;; Check if agent believes it
(agent-believes? "security-agent" (proposition 'vulnerability '(sql-injection)))
;; => #t

;; Update confidence after more analysis  
(update-agent-belief! "security-agent"
                      (proposition 'vulnerability '(sql-injection))
                      0.95)

;; Merge with other agents for consensus
(merge-agent-beliefs '("security-agent" "code-reviewer") "consensus")
```

## LLM-MD Integration

Works naturally with existing agent patterns:

```
# Agent analyzes code
> security_agent "Review this code for vulnerabilities"

# Store findings with confidence
agent-knowledge:add-belief 
  agent_id="security_agent"
  proposition="sql_injection_risk"
  confidence=0.9

# Collaborate with other agents
agent-knowledge:merge-beliefs
  source_agents=["security_agent", "code_reviewer"]
  target_agent="final_assessment"
```

## Benefits

1. **Leverages Existing Infrastructure**: Uses current agent state and context
2. **Simple Mental Model**: Just beliefs with confidence levels
3. **Practical for Real Workflows**: Code review, analysis, monitoring
4. **Non-Monotonic Reasoning**: Handles belief revision naturally
5. **Agent Collaboration**: Simple consensus and conflict resolution

## Storage

Beliefs are stored in agent context using keys:
- `"agent-beliefs"`: Hash of proposition → belief objects
- `"confidence-threshold"`: Agent's confidence threshold

This integrates seamlessly with existing variable scoping and agent state management.

## Example Applications

- **Code Review Systems**: Multiple reviewers with different expertise
- **Medical Diagnosis**: Specialists collaborating on patient assessment  
- **System Monitoring**: Multiple sensors with different reliability
- **Research Analysis**: Team members with different perspectives

The system is designed to be practical and useful for real agent loops rather than showcasing theoretical capabilities.
