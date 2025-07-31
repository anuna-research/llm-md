# Explanations System

## Overview

The Explanations System provides transparency and auditability for agent decisions, planning choices, and belief updates. It automatically tracks reasoning processes and generates human-readable explanations for debugging, compliance, and understanding agent behavior.

## Key Features

### ✅ **Decision Transparency**
- Track why agents made specific decisions
- Record reasoning steps and evidence
- Maintain audit trails for compliance

### ✅ **Multiple Explanation Types**
- **Belief Changes**: Why confidence levels were updated
- **Planning Decisions**: Why specific plans were chosen
- **Tool Choices**: Why particular tools were selected
- **Custom Explanations**: Domain-specific reasoning

### ✅ **Integration with Existing Systems**
- Uses existing agent context for storage
- Works with agent knowledge and planning systems
- Follows established tool patterns

### ✅ **Formatted Output**
- Human-readable explanations
- Summary views for quick overview
- Detailed breakdowns for analysis

## Core Data Structure

```racket
(struct explanation 
  (id type agent-id timestamp decision reasoning evidence alternatives confidence))
```

- **id**: Unique identifier for the explanation
- **type**: Category of explanation (belief-change, planning, etc.)
- **agent-id**: Agent that made the decision  
- **timestamp**: When the decision was made
- **decision**: What decision was made
- **reasoning**: Step-by-step reasoning process
- **evidence**: Supporting evidence
- **alternatives**: Other options considered
- **confidence**: Confidence in the explanation

## API Reference

### Core Functions

```racket
;; Add detailed explanation
(add-explanation! agent-id type decision reasoning evidence confidence)

;; Add simple text explanation
(add-simple-explanation! agent-id type decision reason)

;; Retrieve explanations
(get-explanations agent-id)
(get-explanations-by-type agent-id type)
(get-latest-explanation agent-id type)

;; Format for display
(format-explanation explanation)
(format-explanation-summary explanation)
```

### Domain-Specific Functions

```racket
;; Explain belief confidence changes
(explain-belief-change agent-id proposition old-conf new-conf reason)

;; Explain planning decisions
(explain-planning-decision agent-id chosen-plan alternatives criteria)

;; Explain tool selection
(explain-tool-choice agent-id chosen-tool available-tools task)
```

### Tool Operations

```
explanations:add-explanation
explanations:add-simple-explanation
explanations:get-explanations
explanations:format-explanation
explanations:explain-belief-change
explanations:explain-planning-decision
explanations:explain-tool-choice
```

## Usage Examples

### Basic Explanation Recording

```racket
;; Record a simple decision explanation
(add-simple-explanation! "security-agent" 'vulnerability-detection 
                         "SQL injection found" 
                         "Pattern matching detected unsanitized input")

;; Record detailed explanation with evidence
(add-explanation! "planner-agent" 'deployment-strategy 
                 "canary-deployment"
                 '("Low risk tolerance" "Gradual rollout preferred" "Quick rollback needed")
                 '("risk-assessment" "requirements-doc")
                 0.9)
```

### Belief Change Tracking

```racket
;; Automatically explain belief updates
(explain-belief-change "analyst-agent" 
                      (proposition 'market-trend '(bullish))
                      0.6 0.9
                      "New earnings reports exceeded expectations")
```

### Planning Decision Documentation

```racket
;; Document why a specific plan was chosen
(explain-planning-decision "project-manager"
                          "agile-methodology"
                          '("waterfall" "agile-methodology" "hybrid-approach")
                          "Team experience and project uncertainty favor iterative approach")
```

### Viewing Explanations

```racket
;; Get all explanations for an agent
(define explanations (get-explanations "security-agent"))

;; Get formatted explanation for display
(define formatted (format-explanation (first explanations)))
(displayln formatted)

;; Get summary for quick overview
(define summary (format-explanation-summary (first explanations)))
```

## LLM-MD Integration

### In Agent Workflows

```
# Agent makes decision
> security_expert "Analyze this code for vulnerabilities"

# Record explanation for the analysis
explanations:add-simple-explanation
  agent_id="security_expert"
  type="vulnerability_analysis"
  decision="high_risk_found"
  reason="Multiple injection vectors detected in user input handling"

# Use explanations in subsequent decisions
$analysis_reasoning = explanations:get-explanations agent_id="security_expert"
> project_manager "Based on security analysis: $analysis_reasoning, what should our next steps be?"
```

### Audit Trail Generation

```
# Collect explanations from all agents
$security_explanations = explanations:get-explanations agent_id="security_expert"
$performance_explanations = explanations:get-explanations agent_id="performance_analyst"

# Generate comprehensive audit report
export audit_trail {
  security_analysis: $security_explanations
  performance_analysis: $performance_explanations
  decision_timeline: explanations:format-explanation(agent_id="project_manager", type="planning_decision")
}
```

## Practical Applications

### 🔍 **Code Review Systems**
- Explain why certain issues were flagged
- Document reviewer decision processes
- Track resolution rationale

### 📋 **Project Planning**
- Record why specific approaches were chosen
- Document risk assessments and mitigation strategies
- Explain resource allocation decisions

### 🏥 **Medical Diagnosis**
- Track diagnostic reasoning processes
- Document evidence evaluation
- Explain treatment recommendations

### 🚨 **Security Analysis**
- Record threat assessment reasoning
- Document incident response decisions
- Explain risk prioritization

### 💼 **Business Intelligence**
- Explain data analysis conclusions
- Document recommendation rationale
- Track decision-making processes

## Storage and Retrieval

### Context Integration
Explanations are stored in agent context using the key `"agent-explanations"`:

```racket
;; Stored as list of explanation structs in agent context
(hash-ref (agent-state-context state) "agent-explanations" '())
```

### Chronological Ordering
Explanations are stored in reverse chronological order (newest first) for efficient retrieval of recent decisions.

### Type-Based Filtering
Quick retrieval by explanation type for focused analysis:

```racket
;; Get only planning-related explanations
(get-explanations-by-type "planner-agent" 'planning-decision)
```

## Benefits

### 🎯 **Debugging and Development**
- Understand why agents made unexpected decisions
- Trace reasoning paths through complex workflows
- Identify areas for improvement

### 📊 **Compliance and Auditing**
- Maintain detailed decision trails
- Generate compliance reports
- Support regulatory requirements

### 🤝 **Team Collaboration**
- Share reasoning across team members
- Document collective decision processes
- Improve communication about agent behavior

### 🔬 **Analysis and Optimization**
- Identify common decision patterns
- Analyze explanation confidence trends
- Optimize agent reasoning processes

## Future Enhancements

### Planned Features
- **Counterfactual Explanations**: "What would have happened if..."
- **Causal Explanations**: Root cause analysis
- **Contrastive Explanations**: "Why this and not that"
- **Visual Explanation Diagrams**: Graphical reasoning trees

### Integration Opportunities
- **Natural Language Generation**: Convert structured explanations to prose
- **Explanation Validation**: Cross-check explanations against evidence
- **Explanation Confidence**: Track reliability of explanations themselves

The Explanations System provides essential transparency for multi-agent reasoning while maintaining the simplicity and practical focus of the LLM-MD architecture.
