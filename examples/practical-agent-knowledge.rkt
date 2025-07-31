#lang racket

#|
 @title{Practical Agent Knowledge Example}
 @author{LLM-MD Development Team}
 @date{2025-01-31}

 Simple demonstration of agent knowledge management using the existing
 LLM-MD agent system with context variables and belief revision.
|#

(require "../src/tools/non-monotonic.rkt"
         "../src/tools/agent-knowledge.rkt"
         "../src/interpreter/agents.rkt")

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Practical Example: Code Review System
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (code-review-example)
  (displayln "=== Practical Agent Knowledge: Code Review System ===\n")

  ;; Create agents for different aspects of code review
  (define agents '("security-expert" "performance-analyst" "maintainability-checker"))

  ;; Initialize agents (this creates their state)
  (for ([agent-id agents])
    (get-agent-state agent-id))

  (displayln "Phase 1: Individual Agent Analysis")
  (displayln "===================================")

  ;; Security expert finds potential issues
  (add-agent-belief! "security-expert"
                     (proposition 'security-issue '(sql-injection line-45))
                     0.9
                     "static-analysis")

  (add-agent-belief! "security-expert"
                     (proposition 'security-issue '(xss-vulnerability line-78))
                     0.7
                     "pattern-matching")

  ;; Performance analyst evaluates efficiency
  (add-agent-belief! "performance-analyst"
                     (proposition 'performance-issue '(inefficient-loop line-23))
                     0.8
                     "complexity-analysis")

  (add-agent-belief! "performance-analyst"
                     (proposition 'performance-ok '(database-queries))
                     0.85
                     "query-analysis")

  ;; Maintainability checker reviews code structure
  (add-agent-belief! "maintainability-checker"
                     (proposition 'maintainability-issue '(complex-function line-15))
                     0.75
                     "cyclomatic-complexity")

  (add-agent-belief! "maintainability-checker"
                     (proposition 'good-practice '(clear-naming))
                     0.9
                     "naming-conventions")

  ;; Display individual agent findings
  (for ([agent-id agents])
    (define confident-beliefs (get-agent-confident-beliefs agent-id 0.7))
    (displayln (format "~a found ~a high-confidence issues:" agent-id (length confident-beliefs)))
    (for ([belief confident-beliefs])
      (displayln
       (format "  - ~a (confidence: ~a)" (belief-proposition belief) (belief-confidence belief))))
    (displayln ""))

  (displayln "Phase 2: Belief Revision Based on New Information")
  (displayln "==============================================")

  ;; Security expert gets additional context and revises beliefs
  (displayln "Security expert receives additional context about SQL injection...")
  (update-agent-belief! "security-expert"
                        (proposition 'security-issue '(sql-injection line-45))
                        0.95) ; Higher confidence after deeper analysis

  ;; Performance analyst discovers caching, reducing performance concerns
  (displayln "Performance analyst discovers existing caching mechanism...")
  (update-agent-belief! "performance-analyst"
                        (proposition 'performance-issue '(inefficient-loop line-23))
                        0.4) ; Lower confidence - caching mitigates issue

  (displayln "Updated beliefs after revision:")
  (define security-belief
    (query-agent-belief "security-expert" (proposition 'security-issue '(sql-injection line-45))))
  (displayln (format "Security: SQL injection now ~a confidence" (belief-confidence security-belief)))

  (define perf-belief
    (query-agent-belief "performance-analyst"
                        (proposition 'performance-issue '(inefficient-loop line-23))))
  (displayln (format "Performance: Loop efficiency now ~a confidence"
                     (belief-confidence perf-belief)))
  (displayln "")

  (displayln "Phase 3: Agent Collaboration and Consensus")
  (displayln "========================================")

  ;; Merge insights from all agents into a consensus view
  (merge-agent-beliefs agents "code-review-consensus")

  ;; Set a higher threshold for the consensus agent (only high-confidence issues)
  (set-agent-confidence-threshold! "code-review-consensus" 0.8)

  (define consensus-issues (get-agent-confident-beliefs "code-review-consensus"))

  (displayln "Final Code Review Report (high-confidence issues only):")
  (displayln "=======================================================")
  (if (null? consensus-issues)
      (displayln "No high-confidence issues found.")
      (for ([issue consensus-issues]
            [i (in-naturals 1)])
        (displayln (format "~a. ~a" i (belief-proposition issue)))
        (displayln
         (format "   Confidence: ~a | Source: ~a" (belief-confidence issue) (belief-source issue)))))
  (displayln ""))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Simple Agent Belief Checking
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (belief-checking-example)
  (displayln "=== Agent Belief Checking Example ===")
  (displayln "")

  ;; Create a monitoring agent
  (get-agent-state "monitor-agent")

  ;; Add some beliefs about system status
  (add-agent-belief! "monitor-agent" (proposition 'system-status '(healthy)) 0.95 "health-check")

  (add-agent-belief! "monitor-agent" (proposition 'disk-usage '(high)) 0.6 "disk-monitor")

  ;; Check what the agent believes
  (displayln "Checking agent beliefs:")
  (if (agent-believes? "monitor-agent" (proposition 'system-status '(healthy)))
      (displayln "✓ Monitor agent believes system is healthy")
      (displayln "✗ Monitor agent doesn't believe system is healthy"))

  (if (agent-believes? "monitor-agent" (proposition 'disk-usage '(high)))
      (displayln "✓ Monitor agent believes disk usage is high")
      (displayln "✗ Monitor agent doesn't believe disk usage is high"))

  ;; Show how confidence threshold affects beliefs
  (displayln "")
  (displayln "Adjusting confidence threshold:")
  (set-agent-confidence-threshold! "monitor-agent" 0.8)

  (if (agent-believes? "monitor-agent" (proposition 'disk-usage '(high)))
      (displayln "✓ Agent still believes disk usage is high (>= 0.8)")
      (displayln "✗ Agent no longer believes disk usage is high (< 0.8)"))
  (displayln ""))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Integration with Non-Monotonic Logic
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (non-monotonic-integration-example)
  (displayln "=== Integration with Non-Monotonic Logic ===")
  (displayln "")

  ;; Create a reasoning agent
  (get-agent-state "reasoning-agent")

  ;; Add default rule: typically, if something is a bird, it flies
  (add-agent-belief! "reasoning-agent" (proposition 'flies '(tweety)) 0.8 "default-rule")

  (add-agent-belief! "reasoning-agent" (proposition 'bird '(tweety)) 0.95 "observation")

  ;; Later, learn that tweety is a penguin (exception to the rule)
  (displayln "Learning new information: tweety is a penguin...")
  (add-agent-belief! "reasoning-agent" (proposition 'penguin '(tweety)) 0.9 "identification")

  ;; Revise the flying belief based on new information
  (update-agent-belief! "reasoning-agent"
                        (proposition 'flies '(tweety))
                        0.2) ; Much lower confidence now

  (displayln "Agent beliefs after non-monotonic revision:")
  (define flying-belief (query-agent-belief "reasoning-agent" (proposition 'flies '(tweety))))
  (displayln (format "Belief that tweety flies: ~a confidence" (belief-confidence flying-belief)))

  (if (agent-believes? "reasoning-agent" (proposition 'flies '(tweety)))
      (displayln "Agent still believes tweety flies")
      (displayln "Agent no longer believes tweety flies (non-monotonic revision)"))
  (displayln ""))

;; Run all examples
(code-review-example)
(belief-checking-example)
(non-monotonic-integration-example)

(displayln "=== Summary of Practical Features ===")
(displayln "✓ Uses existing agent state and context system")
(displayln "✓ Simple belief addition and revision")
(displayln "✓ Confidence-based reasoning")
(displayln "✓ Agent collaboration through belief merging")
(displayln "✓ Integration with non-monotonic logic")
(displayln "✓ Practical for real agent loops and workflows")
