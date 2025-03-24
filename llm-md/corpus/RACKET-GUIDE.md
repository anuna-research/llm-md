# Racket Style Guide
(Anuna Research, CC-BY-SA-4.0)

## 1. File Structure and Organization

### 1.1 Module Declaration
- Begin each file with a clear module declaration
- Place `require` and `provide` statements at the top of the file
- Group related imports together
- Use submodules appropriately for testing or implementation details

```racket
#lang racket

(require racket/contract
         racket/match
         racket/format)

(provide (contract-out
          [function-name (-> input-type output-type)]))

;; Rest of code follows...
```

### 1.2 File Layout
1. Module declaration
2. Require statements
3. Provide statements with contracts
4. Module documentation
5. Implementation
6. Test submodule

## 2. Documentation

### 2.1 Module Documentation
- Document each module with Scribble comments
- Include the purpose, author, and creation date

```racket
#|
 @title{Module Name}
 @author{Author Name}
 @date{YYYY-MM-DD}
 
 This module provides functionality for...
|#
```

### 2.2 Function Documentation
- Document every public function with Scribble-style comments
- Include:
  - Brief description
  - Parameter descriptions with types
  - Return value description with type
  - Examples
  - Any caveats or edge cases

```racket
;; @function{function-name}
;; @description{Does something useful}
;; @param[name]{type?} Description of parameter
;; @returns{type?} Description of return value
;; @example{(function-name "input")}
;; @note{Important caveats or edge cases}
(define (function-name param)
  ...)
```

## 3. Naming Conventions

### 3.1 General Naming
- Use descriptive, meaningful names
- Use kebab-case for function and variable names: `calculate-total`
- Use predicate functions with a `?` suffix: `valid?`, `exists?`
- Use conversion functions with `->` in the name: `string->number`, `data->json`
- Use destructive functions with `!` suffix: `set-field!`, `sort!`

### 3.2 Constants and Parameters
- Use ALL_CAPS with underscores for true constants: `MAX_RETRY_COUNT`
- Use *starred* names for parameters: `*verbose*`

## 4. Code Formatting

### 4.1 Indentation and Line Length
- Use 2 spaces for indentation (not tabs)
- Limit line length to 80-100 characters
- For function calls that span multiple lines, align arguments with the open parenthesis:

```racket
(long-function-name argument1
                    argument2
                    argument3)
```

### 4.2 Spacing
- Use spaces around infix operators: `(+ a b)` not `(+a b)`
- Use a space after commas in lists: `(list 1, 2, 3)`
- Use a space after semicolons for comments: `; Comment` not `;Comment`

### 4.3 Parentheses
- Align closing parentheses vertically for better readability:

```racket
(let ([x 10]
      [y 20])
  (+ x y))
```

## 5. Function Parameters

### 5.1 Named Parameters
- Use keyword arguments for functions with more than 2 parameters:

```racket
; Preferred
(define (create-user #:name name 
                     #:email email 
                     #:role [role 'user])
  ...)

; Usage
(create-user #:name "Alice" 
             #:email "alice@example.com" 
             #:role 'admin)
```

- Consider using structs for parameter groups that are commonly used together

### 5.2 Optional Parameters
- Use optional parameters with default values when appropriate:

```racket
(define (connect-to-server host 
                          [port 8080]
                          [timeout 30])
  ...)
```

## 6. Data Structures

### 6.1 Choosing Data Structures
- Lists: For small sequential collections with frequent prepending
- Vectors: For random access and fixed-size collections
- Hash tables: For key-value mappings with more than ~10 items
- Structs: For domain objects with fixed, named fields

```racket
; Use lists for small collections processed sequentially
(define items (list 1 2 3 4))

; Use vectors for random access needs
(define lookup-table (vector "a" "b" "c"))

; Use hash tables for key-value mappings
(define settings 
  (hash 'debug #t 
        'timeout 30 
        'retries 3))

; Use structs for domain objects
(struct user (id name email) #:transparent)
```

## 7. Idiomatic Racket

### 7.1 Functional Style
- Prefer pure functions without side effects
- Use `let` and `let*` for local bindings
- Use recursion with appropriate tail calls
- Avoid mutation when possible

### 7.2 Pattern Matching
- Use `match` for complex destructuring:

```racket
(match data
  [(list x y z) (+ x y z)]
  [(vector a b) (* a b)]
  [_ (error "Invalid data")])
```

## 8. Error Handling

### 8.1 Input Validation
- Validate function inputs early
- Use contracts to specify expected input and output types
- Use assertions for critical invariants

### 8.2 Error Handling Strategies
- Use `maybe/c` return values for functions that might fail
- Use `with-handlers` for catching and handling exceptions
- Return structured errors using `(values #f error-msg)` or similar patterns

```racket
(define/contract (safe-divide x y)
  (-> number? number? (maybe/c number?))
  (if (zero? y)
      (nothing)
      (just (/ x y))))
```

## 9. Contracts

### 9.1 Contract Usage
- Define contracts for all public functions
- Use the contract system to document and enforce invariants

```racket
(provide
 (contract-out
  [calculate-total (-> (listof number?) number?)]
  [find-user (-> string? (maybe/c user?))]
  [valid-config? (-> any/c boolean?)]))
```

## 10. Testing

### 10.1 Test Organization
- Use a test submodule at the end of your file:

```racket
(module+ test
  (require rackunit)
  
  (test-case "Test description"
    (check-equal? (my-function "input") "expected output")))
```

### 10.2 Test Coverage
- Write tests for normal cases, edge cases, and error cases
- Test both public and critical private functions

## 11. Comments

### 11.1 Code Comments
- Use `;;` for full-line comments
- Use `;` for end-of-line comments
- Comment complex algorithms or non-obvious implementation details

### 11.2 TODOs and FIXMEs
- Mark incomplete code with `TODO: description`
- Mark problematic code with `FIXME: description`

## 12. SXML Formatting

### 12.1 Attributes
- Always use `@` at the beginning of a list representing attributes:

```racket
;; Correct:
(div (@ (class "my-class") (id "my-id")) "Content")

;; Incorrect:
(div ((class "my-class") (id "my-id")) "Content")
```

## 13. Performance Considerations

- Optimize for clarity and correctness first
- Profile before optimizing performance
- Use memoization for expensive calculations
- Consider using `for/fold` instead of recursion for better performance

## 14. Example Usage

- Include usage examples in documentation
- Provide runnable examples that show common use cases

## 15. Modularity

- Break complex functions into smaller, focused functions
- Group related functionality into separate modules
- Design reusable components with clear interfaces
- Consider creating data structures (structs) to organize related data

## 16. Misc

-  define is not allowed in an expression context, use let declarations instead.
