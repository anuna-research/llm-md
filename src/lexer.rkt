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

(define-empty-tokens syntax-tokens
  (NEWLINE DOUBLE-NEWLINE
           FAN-OUT FAN-IN SEQUENTIAL-FLOW
           LEFT-PAREN RIGHT-PAREN
           LINK-START LINK-END IMAGE-START
           COMMAND-START COMMAND-END FORCE-MODIFIER
           PENDING-RESPONSE
           COMMENT-START ESCAPED-TEXT
           TERMINATOR SHELL-COMMAND-SEPARATOR
           COLON
           STRING-DELIMITER
           RETURN-KEYWORD BREAK-KEYWORD CONTINUE-KEYWORD
           EOF))

(define-tokens value-tokens
  (TEXT URI VARIABLE-NAME SHELL-NAME
        STRING-VALUE NUMBER-VALUE BOOLEAN-VALUE CONTEXT-SECTION ARITHMETIC-OPERATOR ASSIGNMENT-OPERATOR))

(define-lex-abbrevs
  [newline-char (:or #\newline #\return)]
  [digit (:/ "0" "9")]
  [identifier-char (union lower-case upper-case digit (:or #\_ #\-))]
  [special-char (:or #\( #\) #\[ #\] #\{ #\} #\; #\` #\@ #\! #\$ #\_ #\+ #\- #\* #\/ #\= #\" #\. #\# #\\ #\>)]
  [non-special-char (~ special-char)]
  [non-whitespace-char (~ whitespace)]
  [whitespace-char whitespace]
  [newline (:or #\newline (:: #\return #\newline))]
  [any-whitespace-char (union whitespace-char newline-char)]
  [uri-unreserved (:or (:/ "a" "z") (:/ "A" "Z") (:/ "0" "9") #\- #\. #\_ #\~)]
  [uri-sub-delims (:or #\! #\$ #\& #\' #\( #\) #\* #\+ #\, #\; #\=)]
  [uri-gen-delims (:or #\: #\/ #\? #\# #\[ #\] #\@)]
  [uri-reserved (:or uri-gen-delims uri-sub-delims)]
  [uri-pchar (:or uri-unreserved (:+ uri-reserved) #\: #\@)]

  [uri-scheme (:: (:/ "a" "z") (:* (:or (:/ "a" "z") (:/ "0" "9") #\+ #\- #\.)))]
  [uri-userinfo (:* (:or uri-unreserved (:+ any-char) uri-sub-delims #\:))]
  [uri-host (:or (:seq "[" (:* (complement (:: "]"))) "]") ; Simplified IP-literal
                 (:+ (:or uri-unreserved (:+ any-char) uri-sub-delims)))] ; Simplified reg-name
  [uri-port (:* (:/ "0" "9"))]
  [uri-authority (:: (:? (:: uri-userinfo "@")) uri-host (:? (:: ":" uri-port)))]

  [uri-path-abempty (:* (:: "/" (:* uri-pchar)))]
  [uri-path-absolute (:: "/" (:? (:: (:+ uri-pchar) (:* (:: "/" (:* uri-pchar))))))]
  [uri-path-rootless (:: (:+ uri-pchar) (:* (:: "/" (:* uri-pchar))))]
  [uri-path-empty ""]

  [uri-query (:* (:or uri-pchar #\/ #\?))]
  [uri-fragment (:* (:or uri-pchar #\/ #\?))]

  [uri (:: uri-scheme ":"
           (:or (:: "//" uri-authority uri-path-abempty)
                uri-path-absolute
                uri-path-rootless
                uri-path-empty)
           (:? (:: "?" uri-query))
           (:? (:: "#" uri-fragment)))]
  )

(define (llm-md-lexer)
  (lexer-src-pos
   [(eof) (token-EOF)]
   
   [(:: (:* whitespace-char) newline-char (:* whitespace-char) newline-char (:* whitespace-char))
    (token-DOUBLE-NEWLINE)]
   [(:: (:* whitespace-char) newline-char (:* whitespace-char))
    (token-NEWLINE)]
   
   [(:+ whitespace) (return-without-pos ((llm-md-lexer) input-port))]

   [">>=" (token-FAN-OUT)]
   [">>>" (token-SEQUENTIAL-FLOW)]
   ["=>>" (token-FAN-IN)]

   ["(" (token-LEFT-PAREN)]
   [")" (token-RIGHT-PAREN)]

   ["![" (token-IMAGE-START)]
   ["[" (token-LINK-START)]
   ["](" (token-LINK-END)]

   ["{{" (token-COMMAND-START)]
   ["}}" (token-COMMAND-END)]
   ["!!" (token-FORCE-MODIFIER)]

   [(:: "@" (:+ identifier-char)) (token-VARIABLE-NAME (substring lexeme 1))]
   ["??" (token-PENDING-RESPONSE)]

   [";;" (token-COMMENT-START)]
   ["```" (token-ESCAPED-TEXT)]

   ["_" (token-TERMINATOR)]
   ["$" (token-SHELL-COMMAND-SEPARATOR)]

   ["\"" (token-STRING-DELIMITER)]
   [":" (token-COLON)]

   [(:or "=" "+=" "-=" "*=" "/=") (token-ASSIGNMENT-OPERATOR lexeme)]

   [(:or "+" "-" "*" "/") (token-ARITHMETIC-OPERATOR lexeme)]

   ["@return" (token-RETURN-KEYWORD)]
   ["@break" (token-BREAK-KEYWORD)]
   ["@continue" (token-CONTINUE-KEYWORD)]

   [(:or "true" "false") (token-BOOLEAN-VALUE (string->boolean lexeme))]

   [(:: (:+ digit) "." (:+ digit)) (token-NUMBER-VALUE (string->number lexeme))]
   [(:+ digit) (token-NUMBER-VALUE (string->number lexeme))]

   [uri (token-URI lexeme)]

   [(:+ (:~ (:or special-char newline-char))) (token-TEXT lexeme)]

   [special-char (token-TEXT lexeme)]
   
   [any-char (token-TEXT lexeme)]
   ))

(define (string->boolean s)
  (cond
    [(string=? s "true") #t]
    [(string=? s "false") #f]
    [else (error "Invalid boolean string")]))

(define (token-EOF? tok)
  (and (position-token? tok)
       (eq? (token-name (position-token-token tok)) 'EOF)))

(module+ test
  (require rackunit rackunit/text-ui)

  (define (lex-string str)
    (let* ([ip (open-input-string str)]
           [lexer (llm-md-lexer)])
      (let loop ([tok (lexer ip)] [acc '()] [count 0])
        (cond
          [(token-EOF? tok) (reverse acc)]
          [(> count 1000)
           (error 'lex-string "Possible infinite loop detected. Processed 1000 tokens without reaching EOF.")]
          [else
           (loop (lexer ip) (cons tok acc) (add1 count))]))))

  (define (get-token-type tok)
    (token-name (position-token-token tok)))

  (define (get-token-value tok)
    (token-value (position-token-token tok)))

  (define lexer-test-cases
    (list
     (hash 'description "Agent Identifiers (now TEXT)"
           'input "User Assistant AI-Model"
           'expected-types '(TEXT TEXT TEXT)
           'expected-values '("User" "Assistant" "AI-Model"))

     (hash 'description "Operations"
           'input ">>> >>= =>>"
           'expected-types '(SEQUENTIAL-FLOW FAN-OUT FAN-IN))

     (hash 'description "Agent Chain"
           'input "User >>> Assistant >>> (Researcher >>> Critic)"
           'expected-types
           '(TEXT SEQUENTIAL-FLOW TEXT SEQUENTIAL-FLOW LEFT-PAREN
                  TEXT SEQUENTIAL-FLOW TEXT RIGHT-PAREN))

     (hash 'description "Message Content"
           'input "Hello, @name! [Click here](https://example.com)"
           'expected-types '(TEXT VARIABLE-NAME TEXT LINK-START TEXT LINK-END URI)
           'expected-values '("Hello, " "name" "!" #f "Click here" #f "https://example.com)"))

     (hash 'description "Commands and Variables"
           'input "{{!!shell $ls}} @variable_name"
           'expected-types '(COMMAND-START FORCE-MODIFIER TEXT SHELL-COMMAND-SEPARATOR TEXT
                                           COMMAND-END VARIABLE-NAME)
           'expected-values '(#f #f "shell " #f "ls" #f "variable_name"))

     (hash 'description "Comments and Escaped Text"
           'input ";; This is a comment\n```escaped text```"
           'expected-types '(COMMENT-START TEXT NEWLINE ESCAPED-TEXT TEXT ESCAPED-TEXT)
           'expected-values '(#f " This is a comment" #f #f "escaped text" #f))

     (hash 'description "Boolean and Number Values"
           'input "true false 123 3.14"
           'expected-types '(BOOLEAN-VALUE BOOLEAN-VALUE NUMBER-VALUE NUMBER-VALUE)
           'expected-values '(#t #f 123 3.14))

     (hash 'description "Mixed Content"
           'input "User >>> Assistant\nHello, how are you?\n{{@name = \"Alice\"}}\n"
           'expected-types '(TEXT SEQUENTIAL-FLOW TEXT NEWLINE TEXT NEWLINE
                                  COMMAND-START VARIABLE-NAME ASSIGNMENT-OPERATOR
                                  STRING-DELIMITER TEXT STRING-DELIMITER COMMAND-END NEWLINE)
           'expected-values '("User " #f " Assistant" #f "Hello, how are you?" #f
                                     #f "name" "=" #f "Alice" #f #f #f))))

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

  (define lexer-tests
    (test-suite
     "Lexer Tests"
     (map make-lexer-test-case lexer-test-cases)))

  (run-tests lexer-tests))
