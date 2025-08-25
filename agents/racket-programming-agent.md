### context >>>
model = "urn:llm:openai:gpt-5"

[contracts.variables]
code = { type = "string", scope = "loop", description = "The current Racket code being developed." }
feedback = { type = "string", scope = "loop", description = "Code review feedback and suggestions for improvement." }
tests = { type = "string", scope = "loop", description = "Test cases to verify code correctness." }
requirements = { type = "string", scope = "shared", description = "Current programming requirements or task specification." }

[contracts.agents.programmer]
description = "A Racket programming expert that writes idiomatic, well-structured code"
requires = ["requirements", "feedback"]
provides = ["code", "tests"]

[contracts.agents.reviewer]
description = "Code reviewer that analyzes Racket code for correctness, style, and best practices"
requires = ["code", "tests"]
provides = ["feedback"]

[contracts.protocols]
max-iterations = 2

### @programmer !>> @reviewer

Please implement a function that calculates the factorial of a number using proper Racket idiom



### @programmer >>>

{{@code =
#lang racket

(require racket/contract)

(provide
  (contract-out
    [factorial (-> exact-nonnegative-integer? exact-integer?)]))

;; factorial : exact-nonnegative-integer? -> exact-integer?
;; Tail-iterative via for/fold; uses bignums automatically.
(define (factorial n)
  (for/fold ([acc 1])
            ([i (in-range 2 (add1 n))])
    (* acc i)))
}}

{{@tests =
(require rackunit)

(check-equal? (factorial 0) 1)
(check-equal? (factorial 1) 1)
(check-equal? (factorial 5) 120)
(check-equal? (factorial 10) 3628800)

(check-exn exn:fail:contract? (λ () (factorial -1)))
(check-exn exn:fail:contract? (λ () (factorial 3.5)))
}}

### @reviewer >>>

{{@feedback = "I didn’t receive any code in @code or any tests in @tests, so I can’t perform a concrete review yet. Please paste your Racket source into @code and your tests into @tests, and include:
- Racket version (e.g., 8.12)
- Any external packages (with versions)
- The intended behavior and constraints
- Known edge cases you want covered

Meanwhile, here’s a concise Racket review checklist you can use before resubmitting.

Correctness and API
- Start with a #lang line (#lang racket or #lang typed/racket).
- Prefer contracts (provide/contract or contract-out) for public functions, or use Typed Racket with explicit types.
- Validate inputs at the boundary (contracts or guards); fail fast with informative messages.
- Use equal? for structural equality, = for numbers, string=? for strings; avoid eq? unless identity is intended.
- Handle edge cases: empty lists, zero/negative sizes, Unicode strings, large inputs, and error paths.
- For recursion, ensure tail position where appropriate; prefer for/fold, for/list over manual recursion when clearer.

Style and idioms
- Use hyphen-case names (process-items, max-value).
- Prefer immutable data; use set! and mutable structs only when justified.
- Use struct with #:transparent for data types you’ll inspect or test; add predicates automatically.
- Prefer cond over nested if; use match for branching on data shapes.
- Keep functions small and single-purpose; extract helpers rather than long let blocks.
- Keep provide lists minimal and ordered; group private helpers below or in a submodule.

Performance and safety
- Avoid building lists with repeated append in loops; use cons + reverse or for/fold.
- Avoid string-append in large loops; prefer string-join or write to a string port.
- Don’t call length in a loop to control iteration; iterate directly over the sequence.
- Use vectors/bytes when you need O(1) indexing; hashes for maps; consider immutable versions by default.

Testing
- Use rackunit; organize tests in a separate file or a module+ test submodule.
- Cover happy path, edge cases, error cases (check-exn with a predicate).
- If performance matters, add “large input” tests and property/pseudorandom tests (e.g., rackcheck if available).

Example scaffolds you can adapt

1) Single file with test submodule:
#lang racket
(provide
  (contract-out
    [greet (-> string? string?)]))

(define (greet name)
  (string-append \"Hello, \" name))

(module+ test
  (require rackunit)
  (define tests
    (test-suite
      \"greet\"
      (check-equal? (greet \"World\") \"Hello, World\")
      (check-true (string-prefix? (greet \"A\") \"Hello,\"))))
  (run-tests tests))

2) Separate tests (put in @tests), importing @code module:
#lang racket
(require rackunit \"main.rkt\")
(define tests
  (test-suite
    \"main\"
    (check-equal? (greet \"World\") \"Hello, World\")
    (check-exn exn:fail? (λ () (greet #f)))))
(run-tests tests)

When you provide your code and tests, I’ll give specific line-by-line feedback on correctness, style, contracts/types, edge cases, and test coverage."}}

### @programmer >>>

{{@code =
(require racket/contract)

(define/contract (factorial n)
  (-> exact-nonnegative-integer? exact-nonnegative-integer?)
  (let loop ([k n] [acc 1])
    (if (zero? k)
        acc
        (loop (sub1 k) (* acc k)))))
}}

{{@tests =
(require rackunit)

(check-equal? (factorial 0) 1)
(check-equal? (factorial 1) 1)
(check-equal? (factorial 5) 120)
(check-equal? (factorial 10) 3628800)
(check-exn exn:fail:contract? (lambda () (factorial -1)))
}}

### @reviewer >>>

{{@feedback = "I don’t see any code or tests to review (@code and @tests are empty). Please paste your Racket source and any tests so I can give a targeted review.

To get the most useful feedback, include:
- The complete module (start with `#lang racket` or `#lang typed/racket`)
- Public API (what should be provided/exported) and intended behavior
- Representative tests (normal cases, edge cases, error cases)
- Any performance/complexity constraints or data sizes

Helpful structure:
- Source:
  #lang racket
  (provide ... or provide/contract ...)
  ; brief module overview comment
  ; implementation
- Tests (prefer a test submodule inside the same file):
  (module+ test
    (require rackunit)
    (check-equal? ... ...)
    (check-exn ... ...))

Racket review checklist I’ll use:
- Correctness
  - Clear invariants; handles edge cases (empty lists, negatives, large inputs, Unicode, NaN/inf if numeric)
  - Proper equality predicate (equal? vs eqv? vs eq?) for your data
  - Avoid partial functions (e.g., car/cdr on empty). Use contracts or checks.
  - Robust error signaling (raise-argument-error, raise-user-error) with useful messages
- API and Contracts
  - provide/contract for untyped modules or Typed Racket boundaries
  - Predicate names end with ?, mutators with !
  - Clear, minimal public surface
- Idiomatic style
  - Use hyphen-separated lower-case names (e.g., sum-list)
  - Prefer cond over nested if; andmap/ormap over manual loops where apt
  - Favor pure functions; avoid global state and set! unless necessary
  - Prefer immutable data; use vectors/hash tables only when needed
- Performance
  - Avoid using append in a tight recursive loop; build with cons and reverse at the end
  - Use tail recursion or for/fold for accumulations
  - Choose appropriate sequence APIs (for/list, for/fold, in-hash, in-vector)
  - Beware O(n^2) patterns (string concatenation in loops; repeated list traversal)
- Data structures
  - Use struct with #:transparent when printing/eq? semantics matter; add predicates and accessors
  - For maps/sets, use hash, immutable by default; consider hash-update, for/hash
- Testing
  - rackunit: check-equal?, check-true, check-exn with regexp
  - Organize tests in (module+ test ...) so `raco test` runs them
  - Include edge cases and property-like checks (e.g., reverse reverse = id); consider rackcheck for property tests
- Typed Racket (if applicable)
  - Add explicit types for exports; keep boundaries clear
  - Use : annotations, define-type/struct types; avoid opaque Any unless necessary
  - Beware contracts at typed/untyped boundaries for performance

When you share the code, please also note:
- Racket version (e.g., 8.12) and any packages used
- Input/output format expectations
- Any known tricky cases you want scrutinized

Paste your code and tests and I’ll provide specific comments, suggest refactorings, and propose improved tests."}}