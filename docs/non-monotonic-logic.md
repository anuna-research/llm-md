# Non-Monotonic Logic Tool

## Overview

The Non-Monotonic Logic Tool implements McCarthy's circumscription for handling default reasoning and exceptions in logical systems. This tool allows you to record logical propositions, define predicates, and evaluate circumscribed theories to find minimal models.

## Core Concepts

### Circumscription

Circumscription is a form of non-monotonic reasoning introduced by John McCarthy. It allows us to make "closed world" assumptions by minimizing the extension of certain predicates. This is useful for:

- Default reasoning (e.g., "birds typically fly")
- Handling exceptions (e.g., "penguins don't fly")
- Drawing conclusions with incomplete information

### Key Data Structures

#### Proposition
A logical statement with a predicate and arguments:
```racket
(proposition 'bird '(tweety))  ; "tweety is a bird"
```

#### Predicate
A predicate definition with name and arity:
```racket
(predicate 'flies 1)  ; "flies" takes one argument
```

#### Theory
A collection of propositions:
```racket
(theory (list (proposition 'bird '(tweety))
              (proposition 'bird '(opus))))
```

## Tool Operations

### create-proposition
Creates a logical proposition.

**Parameters:**
- `predicate` (string): The predicate symbol
- `args` (list): List of arguments

**Example:**
```
non-monotonic:create-proposition predicate="bird" args=["tweety"]
```

### create-theory
Creates a logical theory from a list of propositions.

**Parameters:**
- `propositions` (list): List of proposition structures

### apply-circumscription
Applies circumscription to minimize specified predicates.

**Parameters:**
- `theory`: The theory to circumscribe
- `predicates`: List of predicates to minimize

### find-minimal-models
Finds minimal models of a circumscribed theory.

**Parameters:**
- `theory`: The theory
- `predicates`: List of predicates to minimize

## Usage Examples

### Basic Example: Flying Birds

```racket
#lang racket
(require "src/tools/non-monotonic.rkt")

;; Create propositions
(define tweety-bird (proposition 'bird '(tweety)))
(define opus-bird (proposition 'bird '(opus)))
(define penguin-bird (proposition 'bird '(pingu)))
(define penguin-prop (proposition 'penguin '(pingu)))

;; Create theory
(define bird-theory (theory (list tweety-bird opus-bird penguin-bird penguin-prop)))

;; Define predicate to minimize
(define flies-predicate (predicate 'flies 1))

;; Apply circumscription
(define circumscribed-theory (circumscribe bird-theory (list flies-predicate)))

;; Find minimal models
(define models (minimal-models bird-theory (list flies-predicate)))
```

### Default Reasoning

The tool handles default reasoning where we assume certain properties hold unless explicitly contradicted:

1. **Default Rule**: Birds typically fly
2. **Exception**: Penguins are birds but don't fly
3. **Conclusion**: Minimize the "flies" predicate to handle this exception

### Formal Semantics

The tool implements the formal circumscription axiom:

```
Circ(T; P) = T ∧ ¬∃X(T(X) ∧ X < P)
```

Where:
- `T` is the theory
- `P` is the predicate being circumscribed
- `X < P` means X is a proper subset of P

## Applications

### 1. Knowledge Representation
- Representing common-sense knowledge with exceptions
- Database integrity constraints with defaults
- Expert systems with default rules

### 2. Logic Programming
- Enhancing Prolog-style reasoning
- Closed-world assumptions
- Negation as failure

### 3. AI Planning
- Default assumptions about actions
- Handling incomplete world knowledge
- Exception handling in plans

## Technical Implementation

### Model-Theoretic Semantics
The tool evaluates theories by:
1. Generating candidate interpretations
2. Checking which interpretations satisfy the theory
3. Finding minimal models that minimize circumscribed predicates

### Evaluation Algorithm
1. Parse propositions and predicates
2. Apply circumscription constraints
3. Generate interpretations
4. Filter for minimal models

## Integration with LLM-MD

The non-monotonic logic tool is registered as part of the LLM-MD tools system and can be used in DSL scripts:

```
# Create a proposition about birds
non-monotonic:create-proposition predicate="bird" args=["tweety"]

# Apply circumscription for default reasoning
non-monotonic:apply-circumscription theory=$bird_theory predicates=[$flies_predicate]
```

## Limitations and Future Work

### Current Limitations
- Basic implementation of circumscription
- Limited to simple predicate minimization
- No support for prioritized circumscription

### Future Enhancements
- Support for parallel circumscription
- Integration with theorem provers
- Performance optimizations for large theories
- Probabilistic extensions

## References

1. McCarthy, J. (1980). Circumscription—A Form of Non-Monotonic Reasoning. Artificial Intelligence, 13:27-39.
2. Lifschitz, V. (1994). Circumscription. In Handbook of Logic in Artificial Intelligence and Logic Programming.
3. Reiter, R. (1980). A Logic for Default Reasoning. Artificial Intelligence, 13:81-132.

## See Also

- [Tool Registry Documentation](tool-registry.md)
- [LLM-MD DSL Reference](llm-md-dsl.md)
- [Examples Directory](../examples/)
