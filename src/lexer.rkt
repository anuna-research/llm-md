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
           RETURN-KEYWORD BREAK-KEYWORD CONTINUE-KEYWORD
           EOF))

(define-tokens value-tokens
  (AGENT-IDENTIFIER TEXT URI VARIABLE-NAME SHELL-NAME
                    STRING-VALUE NUMBER-VALUE BOOLEAN-VALUE CONTEXT-SECTION ARITHMETIC-OPERATOR ASSIGNMENT-OPERATOR))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Lexer Definition
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-lex-abbrevs
  [newline-char (:or #\newline #\return)]
  [digit (:/ "0" "9")]
  [identifier-char (union lower-case upper-case digit (:or #\_ #\-))]
  [special-char (:or
                 #\(
                 #\)
                 #\[
                 #\]
                 #\{
                 #\}
                 #\;
                 #\`
                 #\@
                 #\!
                 #\$
                 #\_
                 #\+
                 #\-
                 #\*
                 #\/
                 #\=
                 #\"
                 #\.
                 #\#
                 #\\
                 #\>)]
  [non-special-char (~ special-char)]
  [non-whitespace-char (~ whitespace)]
  [whitespace-char whitespace]
  [newline (:or #\newline (:: #\return #\newline))]
  [any-whitespace-char (union whitespace-char newline-char)])

(define (llm-md-lexer)
  (lexer-src-pos
   [(eof) (token-EOF)]
  
   ;; Significant newlines
   [(:: (:* whitespace-char) newline-char (:* whitespace-char) newline-char (:* whitespace-char))
    (token-DOUBLE-NEWLINE)]
   [(:: (:* whitespace-char) newline-char (:* whitespace-char))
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

   ;; Links and Images
   ["![" (token-IMAGE-START)]
   ["[" (token-LINK-START)]
   ["](" (token-LINK-END)]

   ;; Commands
   ["{{" (token-COMMAND-START)]
   ["}}" (token-COMMAND-END)]
   ["!!" (token-FORCE-MODIFIER)]

   ;; Variables and Pending Response
   [(:: "@" (:+ identifier-char)) (token-VARIABLE-NAME (substring lexeme 1))]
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
   [":" (token-COLON)]

   ;; Assignment operators
   [(:or "=" "+=" "-=" "*=" "/=") (token-ASSIGNMENT-OPERATOR lexeme)]

   ;; Arithmetic operators
   [(:or "+" "-" "*" "/") (token-ARITHMETIC-OPERATOR lexeme)]

   ;; Control keywords
   ["@return" (token-RETURN-KEYWORD)]
   ["@break" (token-BREAK-KEYWORD)]
   ["@continue" (token-CONTINUE-KEYWORD)]

   ;; Boolean Values
   [(:or "true" "false") (token-BOOLEAN-VALUE (string->boolean lexeme))]

   ;; Number Values
   [(:: (:+ digit) "." (:+ digit)) (token-NUMBER-VALUE (string->number lexeme))]
   [(:+ digit) (token-NUMBER-VALUE (string->number lexeme))]

   ;; Agent Identifier (needs to come after keywords like "true"/"false")
   [(:+ identifier-char) (token-AGENT-IDENTIFIER lexeme)]

   ;; URI (match strings starting with http:// or https://)
   [(:: (:or "http://" "https://") (:+ (:~ whitespace))) (token-URI lexeme)]

   ;; Any other non-whitespace, non-special character sequences
   [(:+ (:~ (union whitespace-char special-char newline-char))) (token-TEXT lexeme)]

   ;; Single special characters as TEXT tokens
   [special-char (token-TEXT lexeme)]
   
   ;; Catch any remaining characters (including special chars)
   [any-char (token-TEXT lexeme)]
   
   ))

;; Helper function to convert string to boolean
(define (string->boolean s)
  (cond
    [(string=? s "true") #t]
    [(string=? s "false") #f]
    [else (error "Invalid boolean string")]))

;; Functions to check for EOF tokens
(define (token-EOF? tok)
  (and (position-token? tok)
       (eq? (token-name (position-token-token tok)) 'EOF)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(module+ test
  (require
    rackunit
    rackunit/text-ui)

  ;; Helper functions for lexing and extracting token types/values
  (define (lex-string str)
    (let* ([ip (open-input-string str)]
           [lexer (llm-md-lexer)])
      (let loop ([tok (lexer ip)] [acc '()] [count 0])
        (cond
          [(token-EOF? tok) (reverse acc)]
          [(> count 1000)
           (error 'lex-string "Possible infinite loop detected. Processed 1000 tokens without reaching EOF.")]
          [else
           (printf "Lexed token: ~a\n" (position-token-token tok))  ; Debug print
           (loop (lexer ip) (cons tok acc) (add1 count))]))))

  (define (get-token-type tok)
    (token-name (position-token-token tok)))

  (define (get-token-value tok)
    (token-value (position-token-token tok)))

  ;; Define test cases as data
  (define lexer-test-cases
    (list
     (hash 'description "Agent Identifiers"
           'input "User Assistant AI-Model"
           'expected-types '(AGENT-IDENTIFIER AGENT-IDENTIFIER AGENT-IDENTIFIER)
           'expected-values '("User" "Assistant" "AI-Model"))

     (hash 'description "Operations"
           'input ">>> >>= =>>"
           'expected-types '(SEQUENTIAL-FLOW FAN-OUT FAN-IN))

     (hash 'description "Agent Chain"
           'input "User >>> Assistant >>> (Researcher >>> Critic)"
           'expected-types
           '(AGENT-IDENTIFIER SEQUENTIAL-FLOW AGENT-IDENTIFIER SEQUENTIAL-FLOW LEFT-PAREN
                              AGENT-IDENTIFIER SEQUENTIAL-FLOW AGENT-IDENTIFIER RIGHT-PAREN))

     (hash 'description "Message Content"
           'input "Hello, @name! [Click here](https://example.com)"
           'expected-types '(TEXT VARIABLE-START VARIABLE-NAME TEXT LINK-START TEXT LINK-END URI)
           'expected-values '("Hello, " #f "name" "!" #f "Click here" #f "https://example.com"))

     (hash 'description "Commands and Variables"
           'input "{{!!shell $ls}} @variable_name"
           'expected-types '(COMMAND-START FORCE-MODIFIER TEXT SHELL-COMMAND-SEPARATOR TEXT
                                           COMMAND-END VARIABLE-START VARIABLE-NAME)
           'expected-values '(#f #f "shell" #f "ls" #f #f "variable_name"))

     (hash 'description "Comments and Escaped Text"
           'input ";; This is a comment\n```escaped text```"
           'expected-types '(COMMENT-START TEXT NEWLINE ESCAPED-TEXT-START TEXT ESCAPED-TEXT-END)
           'expected-values '(#f "This is a comment" #f #f "escaped text" #f))

     (hash 'description "Boolean and Number Values"
           'input "true false 123 3.14"
           'expected-types '(BOOLEAN-VALUE BOOLEAN-VALUE NUMBER-VALUE NUMBER-VALUE)
           'expected-values '(#t #f 123 3.14))

     (hash 'description "Mixed Content"
           'input "User >>> Assistant\nHello, how are you?\n{{@name = \"Alice\"}}\n"
           'expected-types '(AGENT-IDENTIFIER SEQUENTIAL-FLOW AGENT-IDENTIFIER NEWLINE TEXT NEWLINE
                                              COMMAND-START VARIABLE-START VARIABLE-NAME ASSIGNMENT-OPERATOR
                                              STRING-DELIMITER TEXT STRING-DELIMITER COMMAND-END NEWLINE)
           'expected-values '("User" #f "Assistant" #f "Hello, how are you?" #f
                                     #f #f "name" "=" #f "Alice" #f #f #f))))

  ;; Function to create a test case for each lexer test
  (define (make-lexer-test-case test-case-data)
    (test-case
     (hash-ref test-case-data 'description)
     (let* ([input (hash-ref test-case-data 'input)]
            [expected-types (hash-ref test-case-data 'expected-types #f)]
            [expected-values (hash-ref test-case-data 'expected-values #f)]
            [tokens (lex-string input)])
       (when expected-types
         (check-equal?
          (map get-token-type tokens)
          expected-types))
       (when expected-values
         (check-equal?
          (map get-token-value tokens)
          expected-values)))))

  ;; Create and run the test suite
  (define lexer-tests
    (test-suite
     "Lexer Tests"
     (map make-lexer-test-case lexer-test-cases)))

  (run-tests lexer-tests))
