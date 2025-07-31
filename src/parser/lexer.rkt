#lang racket

(require parser-tools/lex
         (prefix-in : parser-tools/lex-sre)
         racket/contract
         racket/pretty
         racket/string
         racket/port)

(provide (contract-out [llm-md-lexer (-> (-> input-port? position-token?))]
                       [un-lex (-> (list/c position-token?) string?)])
         syntax-tokens
         value-tokens)

(define-empty-tokens syntax-tokens
                     (NEWLINE DOUBLE-NEWLINE
                              CONTEXT-START
                              MESSAGE-DELIMITER
                              FAN-OUT
                              FAN-IN
                              SEQUENTIAL-FLOW
                              AGENT-LOOP
                              LEFT-PAREN
                              RIGHT-PAREN
                              LINK-START
                              LINK-END
                              IMAGE-START
                              COMMAND-START
                              COMMAND-END
                              FORCE-MODIFIER
                              PENDING-RESPONSE
                              COMMENT-START
                              ESCAPED-TEXT
                              TERMINATOR
                              SHELL-COMMAND-SEPARATOR
                              COLON
                              STRING-DELIMITER
                              RETURN-KEYWORD
                              BREAK-KEYWORD
                              CONTINUE-KEYWORD
                              INPUT-KEYWORD
                              EVAL-KEYWORD
                              EQUALS
                              CONTEXT
                              SPECIAL-TOKEN
                              ;; Tools System Tokens
                              PIPE-OP
                              SOFT-PIPE-OP
                              PLACEHOLDER
                              SCOPED-ASSIGNMENT
                              ASSIGNMENT
                              TOOL-COMMAND
                              VERSIONED-TOOL-COMMAND
                              VARIABLE-REF
                              VAR-SUBST
                              DOLLAR
                              TIMEOUT-FLAG
                              MEMORY-FLAG
                              ERROR-MODE-FLAG
                              FLAG
                              SCOPE-KEYWORD
                              EOF))

(define-tokens value-tokens (TEXT URI PATH VARIABLE-NAME))

(define-lex-abbrevs
 [newline-char (:or #\newline #\return)]
 [digit (:/ "0" "9")]
 [identifier-char (union lower-case upper-case digit (:or #\_ #\- #\.))]
 [command-start "{{"]
 [command-end "}}"]
 [force-modifier "!!"]
 [pending-response (:+ whitespace-char "??")]
 [comment-start ";;"]
 [escaped-text-delim "```"]
 [special-char
  (:or #\! #\( #\) #\[ #\] #\{ #\} #\; #\` #\@ #\$ #\_ #\+ #\* #\/ #\= #\" #\. #\# #\\ #\>)]
 [non-special-char (~ special-char)]
 [non-whitespace-char (~ whitespace)]
 [whitespace-char (:or #\space #\tab)] ; Updated to exclude newlines
 [any-whitespace-char (:or whitespace-char newline-char)]
 [special-sequence (:or "{{" "}}" "!!" "??" ";;" "```")]
 [text-char (:~ (:or special-char newline-char))]
 [safe-text
  (:+ (:& text-char (complement (:: (:* text-char) (:or special-sequence "!!") (:* text-char)))))]
 [uri-unreserved (:or (:/ "a" "z") (:/ "A" "Z") (:/ "0" "9") #\- #\. #\_ #\~)]
 [uri-sub-delims (:or #\! #\$ #\& #\' #\( #\* #\+ #\, #\; #\=)]
 [uri-gen-delims (:or #\: #\/ #\? #\# #\[ #\] #\@)]
 [uri-reserved (:or uri-gen-delims uri-sub-delims)]
 [uri-pchar (:or uri-unreserved uri-sub-delims #\: #\@)] ; Simplified
 [uri-scheme (:: (:/ "a" "z") (:* (:or (:/ "a" "z") (:/ "0" "9") #\+ #\- #\.)))]
 [uri-userinfo (:* (:or uri-unreserved (:+ any-char) uri-sub-delims #\:))]
 [uri-host
  (:or (:seq "[" (:* (complement (:: "]"))) "]")
       (:+ (:or uri-unreserved (:+ any-char) uri-sub-delims)))]
 [uri-port (:* (:/ "0" "9"))]
 [uri-authority (:: (:? (:: uri-userinfo "@")) uri-host (:? (:: ":" uri-port)))]
 [uri-path-abempty (:* (:: "/" (:* uri-pchar)))]
 [uri-path-absolute (:: "/" (:? (:: (:+ uri-pchar) (:* (:: "/" (:* uri-pchar))))))]
 [uri-path-rootless (:: (:+ uri-pchar) (:* (:: "/" (:* uri-pchar))))]
 [uri-path-empty ""]
 [uri-query (:* (:or uri-pchar #\/ #\?))]
 [uri-fragment (:* (:or uri-pchar #\/ #\?))]
 [uri
  (:: uri-scheme
      ":"
      (:or (:: "//" (:* (:: (:~ (:or #\) #\newline #\return #\` #\space #\tab)))) (:* uri-pchar))
           uri-path-absolute
           uri-path-rootless
           uri-path-empty))]
 ;; Define beginning-of-line pattern - match nothing or newline before
 [bol (:: (:* (:or #\newline #\return)))]
 [filename-char (:or (:/ "a" "z") (:/ "A" "Z") (:/ "0" "9") #\- #\_ #\. #\+)]
 [path-segment (:: (:+ filename-char) (:* (:: "/" (:+ filename-char))))]
 [relative-path-with-prefix (:: (:or "./" "../") (:* filename-char) (:* (:: "/" (:* filename-char))))]
 [absolute-path (:: "/" (:* filename-char) (:* (:: "/" (:* filename-char))))]
 [simple-path-with-slash (:: (:+ filename-char) (:+ (:: "/" (:+ filename-char))))])

(define (llm-md-lexer)
  (lexer-src-pos [(eof) (token-EOF)]
                 ;; --- Whitespace and Headers ---
                 [(:+ whitespace-char) (return-without-pos ((llm-md-lexer) input-port))]
                 [(:: bol "###" (:* whitespace-char)) (token-MESSAGE-DELIMITER)]
                 ;; --- Keywords ---
                 ["@return" (token-RETURN-KEYWORD)]
                 ["@break" (token-BREAK-KEYWORD)]
                 ["@continue" (token-CONTINUE-KEYWORD)]
                 ["@input" (token-INPUT-KEYWORD)]
                 ["eval!" (token-EVAL-KEYWORD)]
                 ;; --- Scope Keywords ---
                 ["global" (token-SCOPE-KEYWORD "global")]
                 ["session" (token-SCOPE-KEYWORD "session")]
                 ["agent" (token-SCOPE-KEYWORD "agent")]
                 ["local" (token-SCOPE-KEYWORD "local")]
                 ;; --- Operators and Delimiters (HIGH PRECEDENCE) ---
                 [">>=" (token-FAN-OUT)]
                 [">>>" (token-SEQUENTIAL-FLOW)]
                 ["=>>" (token-FAN-IN)]
                 ["!>>" (token-AGENT-LOOP)] ; Explicitly match the loop operator
                 ;; --- Pipe Operators ---
                 ["||>" (token-SOFT-PIPE-OP)] ; Must come before |>
                 ["|>" (token-PIPE-OP)]
                 [command-start (token-COMMAND-START)]
                 [command-end (token-COMMAND-END)]
                 [force-modifier (token-FORCE-MODIFIER)]
                 [pending-response (token-PENDING-RESPONSE)]
                 [comment-start (token-COMMENT-START)]
                 [escaped-text-delim (token-ESCAPED-TEXT)]
                 ["(" (token-LEFT-PAREN)]
                 [")" (token-RIGHT-PAREN)]
                 ["[" (token-LINK-START)]
                 ["](" (token-LINK-END)]
                 ["![" (token-IMAGE-START)]
                 ["\"" (token-STRING-DELIMITER)]
                 [":" (token-COLON)]
                 ["=" (token-EQUALS)]
                 ["_" (token-PLACEHOLDER)] ; Change from TERMINATOR to PLACEHOLDER for tools
                 ["$" (token-DOLLAR)] ; Change from SHELL-COMMAND-SEPARATOR to DOLLAR for tools
                 ;; --- Tool Command Patterns (BEFORE Variable Names) ---
                 ;; Tool command: @tool:operation (use TEXT token)
                 [(:: "@" (:+ identifier-char) ":" (:+ identifier-char)) (token-TEXT lexeme)]
                 ;; Variable substitution: @{variable} (use TEXT token)
                 [(:: "@{" (:+ identifier-char) "}") (token-TEXT lexeme)]
                 ;; Regular flags: --key=value or --flag
                 [(:: "--" (:+ identifier-char) (:? (:: "=" (:* (:~ whitespace-char)))))
                 (token-TEXT lexeme)]
                 ;; --- Value Tokens ---
                 ;; Variable name (must come AFTER tool command pattern)
                  [(:: "@" (:+ identifier-char)) (token-VARIABLE-NAME (substring lexeme 1))]
                 [uri (token-URI lexeme)]
                 [relative-path-with-prefix (token-PATH lexeme)]
                 [absolute-path (token-PATH lexeme)]
                 [simple-path-with-slash (token-PATH lexeme)]
                 ;; --- Fallback for Text (LOWER PRECEDENCE) ---
                 [(:+ (:- identifier-char)) (token-TEXT lexeme)]
                 [safe-text (token-TEXT lexeme)]
                 [any-char (token-TEXT lexeme)]))

;; Map tokens back to their original text representation
(define (token->text tok)
  (define token-val (position-token-token tok))
  (define token-type (token-name token-val))
  (define token-data (token-value token-val))

  (case token-type
    [(TEXT) token-data]
    [(URI) token-data]
    [(VARIABLE-NAME) (string-append "@" token-data)]
    [(CONTEXT-START) "### context >>>"]
    [(MESSAGE-DELIMITER) "###"]
    [(NEWLINE) "\n"]
    [(DOUBLE-NEWLINE) "\n\n"]
    [(FAN-OUT) ">>="]
    [(FAN-IN) "=>>"]
    [(SEQUENTIAL-FLOW) ">>>"]
    [(AGENT-LOOP) "!>>"]
    [(LEFT-PAREN) "("]
    [(RIGHT-PAREN) ")"]
    [(LINK-START) "["]
    [(LINK-END) "]("]
    [(IMAGE-START) "!["]
    [(COMMAND-START) "{{"]
    [(COMMAND-END) "}}"]
    [(FORCE-MODIFIER) "!!"]
    [(PENDING-RESPONSE) "??"]
    [(COMMENT-START) ";;"]
    [(ESCAPED-TEXT) "```"]
    [(PLACEHOLDER) "_"]
    [(DOLLAR) "$"]
    [(PIPE-OP) "|>"]
    [(SOFT-PIPE-OP) "||>"]
    [(TOOL-COMMAND) (format "@~a:~a" (car token-data) (cdr token-data))]
    [(VERSIONED-TOOL-COMMAND)
     (format "@~a:~a@~a" (first token-data) (second token-data) (third token-data))]
    [(VARIABLE-REF) (format "@~a" token-data)]
    [(VAR-SUBST) (format "@{~a}" token-data)]
    [(FLAG) token-data]
    [(SCOPE-KEYWORD) token-data]
    [(STRING-DELIMITER) "\""]
    [(COLON) ":"]
    [(EQUALS) "="]
    [(RETURN-KEYWORD) "@return"]
    [(BREAK-KEYWORD) "@break"]
    [(CONTINUE-KEYWORD) "@continue"]
    [(INPUT-KEYWORD) "@input"]
    [(EVAL-KEYWORD) "eval!"]
    [(EOF) ""]
    [else (error 'token->text "Unknown token type: ~a" token-type)]))

;; Convert a list of tokens back to the original text
(define (un-lex tokens)
  (string-join (for/list ([tok tokens])
                 (token->text tok))
               ""))

(define (token-EOF? tok)
  (and (position-token? tok) (eq? (token-name (position-token-token tok)) 'EOF)))

(module+ test
  (require rackunit
           rackunit/text-ui)

  (define (lex-string str)
    (let* ([ip (open-input-string str)]
           [lexer (llm-md-lexer)])
      (let loop ([tok (lexer ip)]
                 [acc '()]
                 [count 0])
        (cond
          [(token-EOF? tok) (reverse acc)]
          [(> count 1000)
           (error 'lex-string
                  "Possible infinite loop detected. Processed 1000 tokens without reaching EOF.")]
          [else (loop (lexer ip) (cons tok acc) (add1 count))]))))

  (define (get-token-type tok)
    (token-name (position-token-token tok)))

  (define (get-token-value tok)
    (token-value (position-token-token tok)))

  (define lexer-test-cases
    (list
     (hash 'description
           "Agent Identifiers (now TEXT)"
           'input
           "User Assistant AI-Model"
           'expected-types
           '(TEXT)
           'expected-values
           '("User Assistant AI-Model"))
     (hash 'description
           "Operations"
           'input
           ">>> >>= =>>"
           'expected-types
           '(SEQUENTIAL-FLOW FAN-OUT FAN-IN))
     (hash 'description
           "Agent Chain"
           'input
           "### User >>> Assistant >>> (Researcher >>> Critic)"
           'expected-types
           '(MESSAGE-DELIMITER TEXT
                               SEQUENTIAL-FLOW
                               TEXT
                               SEQUENTIAL-FLOW
                               LEFT-PAREN
                               TEXT
                               SEQUENTIAL-FLOW
                               TEXT
                               RIGHT-PAREN))
     (hash 'description
           "Context"
           'input
           "### context >>>"
           'expected-types
           '(MESSAGE-DELIMITER TEXT SEQUENTIAL-FLOW)
           'expected-values
           '(#f "context " #f))
     (hash 'description
           "Agent Chain with variable"
           'input
           "### User >>> @file"
           'expected-types
           '(MESSAGE-DELIMITER TEXT SEQUENTIAL-FLOW VARIABLE-NAME)
           'expected-values
           '(#f "User " #f "file"))
     (hash 'description
           "Image link"
           'input
           "![something](https://www.anuna.io/)"
           'expected-types
           '(IMAGE-START TEXT LINK-END URI RIGHT-PAREN)
           'expected-values
           '(#f "something" #f "https://www.anuna.io/" #f))
     (hash
      'description
      "Link and image"
      'input
      "Check out this [link](https://example.com) and ![image](https://example.com/image.jpg)"
      'expected-types
      '(TEXT LINK-START TEXT LINK-END URI RIGHT-PAREN TEXT IMAGE-START TEXT LINK-END URI RIGHT-PAREN)
      'expected-values
      '("Check out this " #f
                          "link"
                          #f
                          "https://example.com"
                          #f
                          " and "
                          #f
                          "image"
                          #f
                          "https://example.com/image.jpg"
                          #f))
     (hash 'description
           "Link with query params"
           'input
           "[link](https://example.com?q=1)"
           'expected-types
           '(LINK-START TEXT LINK-END URI RIGHT-PAREN)
           'expected-values
           '(#f "link" #f "https://example.com?q=1" #f))
     (hash 'description
           "Link with fragment"
           'input
           "[link](http://www.example.org/foo.html#bar)"
           'expected-types
           '(LINK-START TEXT LINK-END URI RIGHT-PAREN)
           'expected-values
           '(#f "link" #f "http://www.example.org/foo.html#bar" #f))
     (hash 'description
           "Message Content"
           'input
           "Hello, @name! [Click here](https://example.com)"
           'expected-types
           '(TEXT VARIABLE-NAME TEXT LINK-START TEXT LINK-END URI RIGHT-PAREN)
           'expected-values
           '("Hello, " "name" "!" #f "Click here" #f "https://example.com" #f))
     (hash 'description
           "Commands and Variables"
           'input
           "{{!! @shell $ ls}} @variable_name"
           'expected-types
           '(COMMAND-START FORCE-MODIFIER VARIABLE-NAME DOLLAR TEXT COMMAND-END VARIABLE-NAME)
           'expected-values
           '(#f #f "shell" #f " ls" #f "variable_name"))
     (hash 'description
           "Comments and Escaped Text"
           'input
           "### user >>> Assistant \n ;; This is a comment\n```escaped text```"
           'expected-types
           '(MESSAGE-DELIMITER TEXT
                               SEQUENTIAL-FLOW
                               TEXT
                               TEXT
                               COMMENT-START
                               TEXT
                               TEXT
                               ESCAPED-TEXT
                               TEXT
                               ESCAPED-TEXT)
           'expected-values
           '(#f "user " #f " Assistant " "\n" #f " This is a comment" "\n" #f "escaped text" #f))
     (hash 'description
           "Lex agent message content as text"
           'input
           "### Assistant >>> User \n ;; This is a comment\n```escaped text```"
           'expected-types
           '(MESSAGE-DELIMITER TEXT
                               SEQUENTIAL-FLOW
                               TEXT
                               TEXT
                               COMMENT-START
                               TEXT
                               TEXT
                               ESCAPED-TEXT
                               TEXT
                               ESCAPED-TEXT)
           'expected-values
           '(#f "Assistant " #f " User " "\n" #f " This is a comment" "\n" #f "escaped text" #f))
     (hash 'description
           "Mixed Content"
           'input
           "### User >>> Assistant\nHello, how are you?\n{{@name = \"Alice\"}}\n"
           'expected-types
           '(MESSAGE-DELIMITER TEXT
                               SEQUENTIAL-FLOW
                               TEXT
                               TEXT
                               TEXT
                               TEXT
                               COMMAND-START
                               VARIABLE-NAME
                               EQUALS
                               STRING-DELIMITER
                               TEXT
                               STRING-DELIMITER
                               COMMAND-END
                               TEXT)
           'expected-values
           '(#f "User "
                #f
                " Assistant"
                "\n"
                "Hello, how are you?"
                "\n"
                #f
                "name"
                #f
                #f
                "Alice"
                #f
                #f
                "\n"))))

  (define (make-lexer-test-case test-case-data)
    (test-case (hash-ref test-case-data 'description)
      (let* ([input (hash-ref test-case-data 'input)]
             [expected-types (hash-ref test-case-data 'expected-types #f)]
             [expected-values (hash-ref test-case-data 'expected-values #f)]
             [tokens (lex-string input)])

        (printf "lexer ~a tokens ~a \n\n\n"
                (hash-ref test-case-data 'description)
                (pretty-print tokens))

        (when expected-types
          (check-equal? (map get-token-type tokens) expected-types))
        (when expected-values
          (check-equal? (map get-token-value tokens) expected-values)))))

  (define lexer-tests
    (test-suite "Lexer Tests"
      (map make-lexer-test-case lexer-test-cases)))

  (define un-lex-tests
    (test-suite "Un-lex tests"
      (test-case "basic unlexing"
        (define input "### context >>>\ntitle =\"TOML Example\" \n###user >>> aa\n\nHello dave!")
        (define tokens (lex-string input))
        (define reconstructed (un-lex tokens))
        (check-equal? input reconstructed))))

  (run-tests lexer-tests)
  ; (run-tests un-lex-tests)
  )
