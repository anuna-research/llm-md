#lang racket

(require parser-tools/lex
         (prefix-in : parser-tools/lex-sre)
         racket/contract
         racket/string
         racket/port)

(provide
 (contract-out
  [llm-md-lexer (-> (-> input-port? position-token?))])
 syntax-tokens
 value-tokens)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tokens
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-empty-tokens syntax-tokens
  (NEWLINE DOUBLE-NEWLINE
   FAN-OUT FAN-IN SEQUENTIAL-FLOW
   LEFT-PAREN RIGHT-PAREN
   LINK-START LINK-END IMAGE-START
   COMMAND-START COMMAND-END FORCE-MODIFIER
   VARIABLE-START PENDING-RESPONSE
   COMMENT-START ESCAPED-TEXT-START ESCAPED-TEXT-END
   TERMINATOR SHELL-COMMAND-SEPARATOR
   COLON
   STRING-DELIMITER
   ASSIGNMENT-OPERATOR
   RETURN-KEYWORD BREAK-KEYWORD CONTINUE-KEYWORD
   EOF))

(define-tokens value-tokens
  (AGENT-IDENTIFIER TEXT URI VARIABLE-NAME SHELL-NAME
                    STRING-VALUE NUMBER-VALUE BOOLEAN-VALUE CONTEXT-SECTION ARITHMETIC-OPERATOR))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Lexer Definition
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-lex-abbrevs
  [identifier-char   (:& any-char          ; Include all Unicode characters]
                         (:~ (:or iso-control    ; Exclude control characters
                                  whitespace       ; Exclude whitespace
                                  #\< #\> #\= #\: #\@ ; Exclude operation symbols
                                  #\( #\)           ; Exclude parentheses
                                  #\_               ; Exclude terminator symbol
                                  #\{ #\} #\[ #\]   ; Exclude other special symbols
                                  #\$ #\# #\%       ; Exclude more special symbols as needed
                                  ))
                         )]       
  [newline (:or #\newline (:: #\return #\newline))]
  [whitespace (:or #\space #\tab #\vtab)]
  [any-whitespace (:or newline whitespace)]
  [digit (:/ "0" "9")])

(define (llm-md-lexer)
  (lexer-src-pos
   [(eof) (token-EOF)]

   ;; Significant newlines
   [(:: (:* any-whitespace) newline (:* any-whitespace) newline (:* any-whitespace))
    (token-DOUBLE-NEWLINE)]
   [(:: (:* any-whitespace) newline (:* any-whitespace))
    (token-NEWLINE)]

   ;; Ignore other whitespace
   [(:+ whitespace) (return-without-pos ((llm-md-lexer) input-port))]
   
   ;; Operations
   [">>=" (token-FAN-OUT)]
   [">>>" (token-SEQUENTIAL-FLOW)]
   ["=>>" (token-FAN-IN)]

   ;; Parentheses
   ["(" (token-LEFT-PAREN)]
   [")" (token-RIGHT-PAREN)]

   ;; Colon (for agent labels)
   [":" (token-COLON)]
   
   ;; Links and Images
   ["[" (token-LINK-START)]
   ["](" (token-LINK-END)]
   ["![" (token-IMAGE-START)]
   
   ;; Commands
   ["{{" (token-COMMAND-START)]
   ["}}" (token-COMMAND-END)]
   ["!!" (token-FORCE-MODIFIER)]
   
   ;; Variables and Pending Response
   ["@" (token-VARIABLE-START)]
   ["??" (token-PENDING-RESPONSE)]
   
   ;; Comments and Escaped Text
   [";;" (token-COMMENT-START)]
   ["```" (token-ESCAPED-TEXT-START)]
   ["```" (token-ESCAPED-TEXT-END)]
   
   ;; Terminator and Shell Command Separator
   ["_" (token-TERMINATOR)]
   ["$" (token-SHELL-COMMAND-SEPARATOR)]

   ;; String Delimiter
   ["\"" (token-STRING-DELIMITER)]

   ;; Agent Identifier followed by colon (Agent Label)
   [(:+ identifier-char
        ":")
    (token-AGENT-IDENTIFIER lexeme)]

   ;; Agent Identifier (stop before operation symbols)
   [(:: (:+ (:~ #\> #\= #\< #\space #\newline #\return #\tab)))
    (token-AGENT-IDENTIFIER lexeme)]
   
   ;; Variable Name and Shell Name
   [(:: "@" (:+ identifier-char)) (token-VARIABLE-NAME (substring lexeme 1))]
   
   ;; Boolean Values
   [(:or "true" "false") (token-BOOLEAN-VALUE (string->boolean lexeme))]

   ;; Number Values
   [(:or (:+ digit) (:: (:+ digit) "." (:+ digit)))
    (token-NUMBER-VALUE (string->number lexeme))]

   ;; URI (simplified, should be refined to match RFC 3986)
   [(:: (:+ (:~ whitespace ")" "\"")) (:* (:or "." "/" ":" (:~ whitespace ")" "\""))))
    (token-URI lexeme)]

   [(:or "true" "false")
    (token-BOOLEAN-VALUE (string=? lexeme "true"))]

   [(:+ (:~ #\newline #\return #\space #\tab #\{ #\} #\[ #\] #\, #\= #\"))
    (token-TEXT lexeme)]

    ;; Assignment operators
   [(:or "=" "+=" "-=" "*=" "/=") (token-ASSIGNMENT-OPERATOR lexeme)]

   ;; Arithmetic operators
   [(:or "+" "-" "*" "/") (token-ARITHMETIC-OPERATOR lexeme)]

   ;; Control keywords
   ["@return" (token-RETURN-KEYWORD)]
   ["@break" (token-BREAK-KEYWORD)]
   ["@continue" (token-CONTINUE-KEYWORD)]

   ))

;; Helper function to convert string to boolean
(define (string->boolean s)
  (cond
    [(string=? s "true") #t]
    [(string=? s "false") #f]
    [else (error "Invalid boolean string")]))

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
                 '(SEQUENTIAL-FLOW FAN-OUT FAN-IN)))

  (test-case
   "Agent chain"
   (check-equal? (token-names (lex-string "User >>> Assistant >>> (Researcher >>> Critic)"))
                 '(AGENT-IDENTIFIER SEQUENTIAL-FLOW AGENT-IDENTIFIER SEQUENTIAL-FLOW 
                   LEFT-PAREN AGENT-IDENTIFIER SEQUENTIAL-FLOW AGENT-IDENTIFIER RIGHT-PAREN)))

  (test-case
   "Message content"
   (check-equal? (token-names (lex-string "Hello, @name! [Click here](https://example.com)"))
                 '(TEXT VARIABLE-START VARIABLE-NAME TEXT LINK-START TEXT LINK-END URI)))

  (test-case
   "Commands and variables"
   (check-equal? (token-names (lex-string "{{!!shell $ls}} @variable_name"))
                 '(COMMAND-START FORCE-MODIFIER TEXT SHELL-COMMAND-SEPARATOR TEXT COMMAND-END 
                   NEWLINE VARIABLE-START VARIABLE-NAME)))

  (test-case
   "Comments and escaped text"
   (check-equal? (token-names (lex-string ";; This is a comment\n```escaped text```"))
                 '(COMMENT-START TEXT NEWLINE ESCAPED-TEXT-START TEXT ESCAPED-TEXT-END)))

  (test-case
   "Boolean and number values"
   (check-equal? (token-values (lex-string "true false 123 3.14"))
                 (list #t #f 123 3.14)))

  (test-case
   "Complex example"
   (check-equal? 
    (token-names 
     (lex-string 
      "User >>> Assistant

Hello! I have a question about math.
What is the value of pi?

Assistant >>> User

The value of pi (π) is approximately 3.14159.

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
    '(AGENT-IDENTIFIER SEQUENTIAL-FLOW AGENT-IDENTIFIER DOUBLE-NEWLINE
      TEXT COMMAND-START TEXT COMMAND-END TEXT DOUBLE-NEWLINE
      AGENT-IDENTIFIER SEQUENTIAL-FLOW AGENT-IDENTIFIER DOUBLE-NEWLINE
      TEXT DOUBLE-NEWLINE TEXT DOUBLE-NEWLINE TEXT DOUBLE-NEWLINE
      AGENT-IDENTIFIER SEQUENTIAL-FLOW AGENT-IDENTIFIER DOUBLE-NEWLINE
      TEXT DOUBLE-NEWLINE AGENT-IDENTIFIER SEQUENTIAL-FLOW AGENT-IDENTIFIER DOUBLE-NEWLINE
      TEXT DOUBLE-NEWLINE TEXT DOUBLE-NEWLINE
      ESCAPED-TEXT-START TEXT ESCAPED-TEXT-END DOUBLE-NEWLINE
      TEXT DOUBLE-NEWLINE TEXT DOUBLE-NEWLINE
      AGENT-IDENTIFIER SEQUENTIAL-FLOW AGENT-IDENTIFIER DOUBLE-NEWLINE
      TEXT DOUBLE-NEWLINE AGENT-IDENTIFIER SEQUENTIAL-FLOW AGENT-IDENTIFIER DOUBLE-NEWLINE
      TEXT DOUBLE-NEWLINE TERMINATOR)))

  (run-tests))
