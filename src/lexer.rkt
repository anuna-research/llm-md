#lang racket

;; @file lexer.rkt
;; @brief Defines the LLM-MD lexer that converts input text into a stream of tokens for the parser.

(require parser-tools/lex
         (prefix-in : parser-tools/lex-sre)
         racket/contract
         racket/string
         racket/port)

(provide
 (contract-out
  [llm-md-lexer (-> input-port? position-token?)])
 syntax-tokens
 value-tokens)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tokens
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Define empty syntax tokens (tokens without associated values).

(define-empty-tokens syntax-tokens
  (NEWLINE AGENT-SEPARATOR FAN-OUT-SEPARATOR BALANCED-TARGET-SEPARATOR
           LINK-START LINK-END IMAGE-START COMMAND-START COMMAND-END FORCE-MODIFIER
           LEFT-PAREN RIGHT-PAREN COMMENT-START ESCAPED-TEXT-START ESCAPED-TEXT-END
           VARIABLE MESSAGE-TERMINATOR
           DOLLAR EOF))

;; Define value tokens (tokens associated with values).

(define-tokens value-tokens
  (DATUM))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Lexer Definition
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-lex-abbrevs
  [upper-case-letter (:/ #\A #\Z)]
  [lower-case-letter (:/ #\a #\z)]
  [letter (:or upper-case-letter lower-case-letter)]
  [digit (:/ #\0 #\9)]
  [word-char (:or letter digit #\_)]
  [space-char #\space]
  [tab-char #\tab]
  [newline-char (:or #\newline #\return)]
  [escape-seq (:seq "\\" any-char)]
  [string-char (:~ (:or "\"" "\\"))]
  [text-char (:~ newline-char)]
  [variable-name (:seq (:or letter digit))])


;; @brief Creates a lexer function that reads from the input port and returns tokens.
;; @param [input-port input-port?] The input port to read from.
;; @return [lexer?] A lexer function compatible with parser-tools.

(define llm-md-lexer
  (lexer
   ;;end of file
   [(eof) (token-EOF)]
   ;; Newlines.
   [#\newline (token-NEWLINE)]
   ;; Agent separators.
   [">>>" (token-AGENT-SEPARATOR)]
   [">>=" (token-FAN-OUT-SEPARATOR)]
   ["=>>" (token-BALANCED-TARGET-SEPARATOR)]
   ;; Punctuation and symbols.
   ["(" (token-LEFT-PAREN)]
   [")" (token-RIGHT-PAREN)]
   ["[" (token-LINK-START)]
   ["](" (token-LINK-END)]
   ["![" (token-IMAGE-START)]
   ["{{" (token-COMMAND-START)]
   ["}}" (token-COMMAND-END)]
   ["!!" (token-FORCE-MODIFIER)]
   [";;" (token-COMMENT-START)]
   ["```" (token-ESCAPED-TEXT-START)]
   ["```" (token-ESCAPED-TEXT-END)]
   ["$" (token-DOLLAR)]
   ["_" (token-MESSAGE-TERMINATOR)]
   [(:seq (char-set "@") variable-name) (token-VARIABLE lexeme)]
   ;; Identifiers.
  ;; [(:+ word-char) (token-DATUM lexeme)]
   ;; Text.
   [(:+ text-char) (token-DATUM lexeme)]
   ))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit
           rackunit/text-ui)

  (define (lex-string str)
    (let* ([ip (open-input-string str)]
           [lexer (llm-md-lexer ip)])
      (let loop ([tok (lexer)] [acc '()])
        (if (eof-object? tok)
            (reverse acc)
            (loop (lexer) (cons tok acc))))))

  (define (token-names tokens)
    (map (lambda (tok) (token-name tok)) tokens))

  (define (token-values tokens)
    (map (lambda (tok) 
           (if (token? tok)
               (token-value tok)
               #f))
         tokens))

  (test-case
   "Basic tokens"
   (check-equal? (token-names (lex-string ">>> >>= =>>"))
                 '(AGENT-SEPARATOR FAN-OUT-SEPARATOR BALANCED-TARGET-SEPARATOR)))

  (test-case
   "Newlines"
   (check-equal? (token-names (lex-string "line1\nline2\r\nline3"))
                 '(DATUM NEWLINE DATUM NEWLINE DATUM)))

  (test-case
   "Punctuation and symbols"
   (check-equal? (token-names (lex-string "( ) [ ]( ![ {{ }} !! ;; ``` ``` $ _"))
                 '(LEFT-PAREN RIGHT-PAREN LINK-START LINK-END IMAGE-START 
                   COMMAND-START COMMAND-END FORCE-MODIFIER COMMENT-START 
                   ESCAPED-TEXT-START ESCAPED-TEXT-END DOLLAR MESSAGE-TERMINATOR)))

  (test-case
   "Variables"
   (check-equal? (token-names (lex-string "@var1 @VAR2 @var_3"))
                 '(VARIABLE VARIABLE VARIABLE))
   (check-equal? (token-values (lex-string "@var1 @VAR2 @var_3"))
                 '("@var1" "@VAR2" "@var_3")))

  (test-case
   "Identifiers and text"
   (check-equal? (token-names (lex-string "hello world123 Hello, World!"))
                 '(DATUM DATUM DATUM))
   (check-equal? (token-values (lex-string "hello world123 Hello, World!"))
                 '("hello" "world123" "Hello, World!")))

  (test-case
   "Mixed content"
   (check-equal? 
    (token-names 
     (lex-string "User >>> Assistant\nHello, @name! [Click here](https://example.com)"))
    '(DATUM AGENT-SEPARATOR DATUM NEWLINE DATUM VARIABLE DATUM LINK-START DATUM LINK-END DATUM))
   (check-equal? 
    (token-values 
     (lex-string "User >>> Assistant\nHello, @name! [Click here](https://example.com)"))
    '("User" #f "Assistant" #f "Hello, " "@name" "! " #f "Click here" #f "https://example.com")))

  (test-case
   "Whitespace handling"
   (check-equal? (token-names (lex-string "  word1  \t  word2  "))
                 '(DATUM DATUM)))

  (test-case
   "Empty input"
   (check-equal? (lex-string "") '()))

  (test-case
   "Complex example"
   (check-equal? 
    (token-names 
     (lex-string 
      "User >>> Assistant
Hello! I have a question about {{math}}.
What is the value of $pi$?

Assistant >>> User
The value of $pi$ (π) is approximately 3.14159.

Here's a brief explanation:
1. π is the ratio of a circle's circumference to its diameter.
2. It's an irrational number, meaning it has an infinite number of decimal places without repeating.

For most calculations, using 3.14 or 22/7 is sufficient.

User >>> Assistant
Thank you! Can you show me how to calculate the area of a circle with radius 5?

Assistant >>> User
Certainly! I'd be happy to show you how to calculate the area of a circle with a radius of 5.

The formula for the area of a circle is:

```
A = π * r^2
```

Where:
- A is the area
- π (pi) is approximately 3.14159
- r is the radius

Let's calculate:

1. We know r = 5
2. Substituting into the formula:
   A = π * 5^2
3. Simplify:
   A = π * 25
4. Using π ≈ 3.14159:
   A ≈ 3.14159 * 25
   A ≈ 78.53975 square units

Therefore, the area of a circle with radius 5 is approximately 78.54 square units.

User >>> Assistant
That's very helpful, thank you!

Assistant >>> User
You're welcome! I'm glad I could help. If you have any more questions about math or any other topic, feel free to ask. Good luck with your studies!

_"))
    '(DATUM AGENT-SEPARATOR DATUM NEWLINE DATUM DATUM DATUM COMMAND-START DATUM COMMAND-END 
      DATUM NEWLINE DATUM DATUM DATUM DOLLAR DATUM DOLLAR DATUM NEWLINE NEWLINE DATUM 
      AGENT-SEPARATOR DATUM NEWLINE DATUM DATUM DATUM DOLLAR DATUM DOLLAR DATUM DATUM 
      DATUM DATUM NEWLINE NEWLINE DATUM DATUM DATUM NEWLINE DATUM DATUM DATUM DATUM 
      DATUM DATUM DATUM DATUM DATUM NEWLINE DATUM DATUM DATUM DATUM DATUM DATUM DATUM 
      NEWLINE NEWLINE DATUM DATUM DATUM DATUM DATUM DATUM DATUM NEWLINE NEWLINE DATUM 
      AGENT-SEPARATOR DATUM NEWLINE DATUM DATUM DATUM DATUM DATUM DATUM DATUM DATUM 
      DATUM DATUM DATUM NEWLINE NEWLINE DATUM AGENT-SEPARATOR DATUM NEWLINE DATUM 
      DATUM DATUM DATUM DATUM DATUM DATUM DATUM DATUM DATUM DATUM DATUM NEWLINE NEWLINE 
      DATUM DATUM DATUM DATUM DATUM DATUM DATUM NEWLINE NEWLINE ESCAPED-TEXT-START 
      NEWLINE DATUM DATUM DATUM DATUM DATUM NEWLINE ESCAPED-TEXT-END NEWLINE NEWLINE 
      DATUM NEWLINE DATUM DATUM DATUM DATUM NEWLINE DATUM DATUM DATUM DATUM DATUM 
      NEWLINE NEWLINE DATUM DATUM NEWLINE DATUM DATUM DATUM DATUM NEWLINE DATUM DATUM 
      DATUM DATUM DATUM NEWLINE DATUM DATUM DATUM DATUM NEWLINE DATUM DATUM DATUM 
      DATUM DATUM DATUM NEWLINE DATUM DATUM DATUM DATUM DATUM DATUM NEWLINE DATUM 
      DATUM DATUM DATUM DATUM NEWLINE NEWLINE DATUM DATUM DATUM DATUM DATUM DATUM 
      DATUM DATUM DATUM DATUM DATUM DATUM NEWLINE NEWLINE DATUM AGENT-SEPARATOR 
      DATUM NEWLINE DATUM DATUM DATUM DATUM NEWLINE NEWLINE DATUM AGENT-SEPARATOR 
      DATUM NEWLINE DATUM DATUM DATUM DATUM DATUM DATUM DATUM DATUM DATUM DATUM 
      DATUM DATUM DATUM DATUM DATUM DATUM DATUM DATUM DATUM DATUM DATUM NEWLINE 
      NEWLINE MESSAGE-TERMINATOR)))

  (run-tests))
