### context >>>
model = "urn:llm:openai:gpt-5"

[contracts.variables]
code = { type = "string", scope = "loop", description = "The current Racket code being developed." }
feedback = { type = "string", scope = "loop", description = "Code review feedback and suggestions for improvement." }
tests = { type = "string", scope = "loop", description = "Test cases to verify code correctness." }
requirements = { type = "string", scope = "loop", description = "Current programming requirements or task specification." }

[contracts.agents.programmer]
description = "A Racket programming expert that writes idiomatic, well-structured code"
requires = ["requirements", "feedback"]
provides = ["code", "tests"]

[contracts.agents.reviewer]
description = "Code reviewer that analyzes Racket code for correctness, style, and best practices"
requires = ["code", "tests"]
provides = ["feedback"]

[contracts.protocols]
max-iterations = 5

### @programmer !>> reviewer

Please implement a function that calculates the factorial of a number using proper Racket idioms.

### @programmer >>>

Variables available to you:
- @requirements = ""
- @feedback = ""

You should set these variables using the assignment operator:
- Use {{@code = value}} to set code
- Use {{@tests = value}} to set tests

I'll implement a factorial function using proper Racket idioms.

{{@requirements = "Implement a factorial function using proper Racket idioms"}}

{{@code = "#lang racket

(provide factorial)

;; Calculates the factorial of a non-negative integer
;; factorial : Natural -> Natural
(define (factorial n)
  (cond
    [(< n 0) (error 'factorial \"Expected non-negative integer, got ~a\" n)]
    [(or (= n 0) (= n 1)) 1]
    [else (* n (factorial (- n 1)))]))"}}

{{@tests = "#lang racket

(require rackunit \"factorial.rkt\")

(module+ test
  ;; Test basic cases
  (check-equal? (factorial 0) 1 \"0! should be 1\")
  (check-equal? (factorial 1) 1 \"1! should be 1\")
  (check-equal? (factorial 5) 120 \"5! should be 120\")
  (check-equal? (factorial 10) 3628800 \"10! should be 3628800\")
  
  ;; Test error cases
  (check-exn exn:fail? (λ () (factorial -1)) \"Should error on negative input\"))"}}

### @reviewer >>>

Variables available to you:
- @code = "#lang racket

(provide factorial)

;; Calculates the factorial of a non-negative integer
;; factorial : Natural -> Natural
(define (factorial n)
  (cond
    [(< n 0) (error 'factorial \"Expected non-negative integer, got ~a\" n)]
    [(or (= n 0) (= n 1)) 1]
    [else (* n (factorial (- n 1)))]))"
- @tests = "#lang racket

(require rackunit \"factorial.rkt\")

(module+ test
  ;; Test basic cases
  (check-equal? (factorial 0) 1 \"0! should be 1\")
  (check-equal? (factorial 1) 1 \"1! should be 1\")
  (check-equal? (factorial 5) 120 \"5! should be 120\")
  (check-equal? (factorial 10) 3628800 \"10! should be 3628800\")
  
  ;; Test error cases
  (check-exn exn:fail? (λ () (factorial -1)) \"Should error on negative input\"))"

You should set these variables using the assignment operator:
- Use {{@feedback = value}} to set feedback

Good Racket code! Here's my review:

**Strengths:**
1. Proper error handling for negative inputs
2. Clear type annotation and documentation
3. Good use of `cond` for multiple conditions
4. Comprehensive test coverage

**Suggestions for improvement:**

{{@feedback = "The code is solid! Consider these enhancements:
1. Add racket/contract for runtime type checking
2. Consider a tail-recursive version for better performance
3. Add more edge case tests
4. The current implementation is good but could benefit from contracts"}}