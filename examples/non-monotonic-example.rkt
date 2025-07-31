#lang racket

#|
 @title{Non-Monotonic Logic Example}
 @author{LLM-MD Development Team}
 @date{2025-01-31}

 This example demonstrates McCarthy's circumscription using the classic "flying birds" scenario
 to show how non-monotonic reasoning works with default assumptions and exceptions.
|#

(require "../src/tools/non-monotonic.rkt")

;; Example: Birds typically fly, but penguins are an exception
;; We want to minimize the "flies" predicate to handle this reasoning

(define (birds-example)
  (displayln "=== Non-Monotonic Logic: Flying Birds Example ===\n")

  ;; Create basic propositions
  (define tweety-bird (proposition 'bird '(tweety)))
  (define opus-bird (proposition 'bird '(opus)))
  (define penguin-penguin (proposition 'penguin '(pingu)))
  (define penguin-bird (proposition 'bird '(pingu))) ; penguins are birds

  ;; Create the theory
  (define bird-theory (theory (list tweety-bird opus-bird penguin-penguin penguin-bird)))

  (displayln "Original Theory:")
  (displayln (format "  - ~a" tweety-bird))
  (displayln (format "  - ~a" opus-bird))
  (displayln (format "  - ~a" penguin-penguin))
  (displayln (format "  - ~a" penguin-bird))
  (displayln "")

  ;; Define predicates to minimize
  (define flies-predicate (predicate 'flies 1))

  ;; Apply circumscription
  (define circumscribed-theory (circumscribe bird-theory (list flies-predicate)))

  (displayln "Circumscribed Theory (minimizing 'flies' predicate):")
  (for ([prop (theory-propositions circumscribed-theory)])
    (displayln (format "  - ~a" prop)))
  (displayln "")

  ;; Test different interpretations
  (define normal-interpretation
    '((satisfies bird (tweety)) (satisfies bird (opus))
                                (satisfies bird (pingu))
                                (satisfies penguin (pingu))
                                (satisfies flies (tweety))
                                (satisfies flies (opus))
                                (holds flies)))

  (define minimal-interpretation
    '((satisfies bird (tweety)) (satisfies bird (opus))
                                (satisfies bird (pingu))
                                (satisfies penguin (pingu))
                                (holds flies)))

  (displayln "Testing interpretations:")
  (displayln (format "Normal interpretation satisfies theory: ~a"
                     (evaluate-theory bird-theory normal-interpretation)))
  (displayln (format "Minimal interpretation satisfies theory: ~a"
                     (evaluate-theory bird-theory minimal-interpretation)))
  (displayln "")

  ;; Find minimal models
  (define models (minimal-models bird-theory (list flies-predicate)))
  (displayln "Minimal models:")
  (for ([model models])
    (displayln (format "  Model: ~a" model)))
  (displayln ""))

(define (default-reasoning-example)
  (displayln "=== Default Reasoning with Exceptions ===\n")

  ;; Create propositions for default reasoning
  (define student-prop (proposition 'student '(alice)))
  (define studies-prop (proposition 'studies '(alice)))
  (define exception-prop (proposition 'sick '(alice)))

  ;; Create theory
  (define student-theory (theory (list student-prop studies-prop exception-prop)))

  (displayln "Student Theory:")
  (for ([prop (theory-propositions student-theory)])
    (displayln (format "  - ~a" prop)))
  (displayln "")

  ;; Minimize the "studies" predicate (students normally study unless exceptions)
  (define studies-predicate (predicate 'studies 1))
  (define circ-student-theory (circumscribe student-theory (list studies-predicate)))

  (displayln "Circumscribed Student Theory:")
  (for ([prop (theory-propositions circ-student-theory)])
    (displayln (format "  - ~a" prop)))
  (displayln ""))

;; Run examples
(birds-example)
(default-reasoning-example)
