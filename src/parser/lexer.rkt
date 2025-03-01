#lang racket

(require parser-tools/lex
         (prefix-in : parser-tools/lex-sre)
         racket/contract
         racket/pretty
         racket/string
         racket/port)

(provide
 (contract-out
  [llm-md-lexer (-> (-> input-port? position-token?))]
  [un-lex (-> (list/c position-token?) string?)]
  [in-agent-message? (-> boolean?)]
  [in-user-message? (-> boolean?)]
  [in-context-message? (-> boolean?)])
 syntax-tokens
 value-tokens)

;; Track current message type with a simple variable
(define current-message-type 'unknown)

;; Start in agent chain mode when a message begins
(define in-agent-chain-mode? #t)  

;; Functions to check current state
(define (in-user-message?)
  (eq? current-message-type 'user))

(define (in-agent-message?)
  (eq? current-message-type 'agent))

(define (in-context-message?)
  (eq? current-message-type 'context))

(define-empty-tokens syntax-tokens
  (NEWLINE DOUBLE-NEWLINE
           CONTEXT-START
           MESSAGE-DELIMITER 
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
           EQUALS
           CONTEXT
           EOF))

(define-tokens value-tokens
  (TEXT URI VARIABLE-NAME))

(define-lex-abbrevs
  [newline-char (:or #\newline #\return)]
  [digit (:/ "0" "9")]
  [identifier-char (union lower-case upper-case digit (:or #\_ #\-))]
  [command-start "{{"]
  [command-end "}}"]
  [force-modifier "!!"]
  [pending-response "??"]
  [comment-start ";;"]
  [escaped-text-delim "```"]
  [special-char (:or #\! #\( #\) #\[ #\] #\{ #\} #\; #\` #\@ #\$ #\_ #\+ #\* #\/ #\= #\" #\. #\# #\\ #\>)]
  [non-special-char (~ special-char)]
  [non-whitespace-char (~ whitespace)]
  [whitespace-char (:or #\space #\tab)]  ; Updated to exclude newlines
  [any-whitespace-char (:or whitespace-char newline-char)]
  [special-sequence (:or "{{" "}}" "!!" "??" ";;" "```")]
  [text-char (:~ (:or special-char newline-char))]
  [safe-text (:+ (:& text-char (complement (:: (:* text-char) (:or special-sequence "!!") (:* text-char)))))]

  
  [uri-unreserved (:or (:/ "a" "z") (:/ "A" "Z") (:/ "0" "9") #\- #\. #\_ #\~)]
  [uri-sub-delims (:or #\! #\$ #\& #\' #\( #\* #\+ #\, #\; #\=)]
  [uri-gen-delims (:or #\: #\/ #\? #\# #\[ #\] #\@)]
  [uri-reserved (:or uri-gen-delims uri-sub-delims)]
  [uri-pchar (:or uri-unreserved uri-sub-delims #\: #\@)]  ; Simplified

  [uri-scheme (:: (:/ "a" "z") (:* (:or (:/ "a" "z") (:/ "0" "9") #\+ #\- #\.)))]
  [uri-userinfo (:* (:or uri-unreserved (:+ any-char) uri-sub-delims #\:))]
  [uri-host (:or (:seq "[" (:* (complement (:: "]"))) "]")
                 (:+ (:or uri-unreserved (:+ any-char) uri-sub-delims)))]
  [uri-port (:* (:/ "0" "9"))]
  [uri-authority (:: (:? (:: uri-userinfo "@")) uri-host (:? (:: ":" uri-port)))]

  [uri-path-abempty (:* (:: "/" (:* uri-pchar)))]
  [uri-path-absolute (:: "/" (:? (:: (:+ uri-pchar) (:* (:: "/" (:* uri-pchar))))))]
  [uri-path-rootless (:: (:+ uri-pchar) (:* (:: "/" (:* uri-pchar))))]
  [uri-path-empty ""]

  [uri-query (:* (:or uri-pchar #\/ #\?))]
  [uri-fragment (:* (:or uri-pchar #\/ #\?))]

  [uri (:: uri-scheme ":"
           (:or (:: "//"
                    (:* (:: (:~ #\)) ))  ; Match anything except closing paren
                    (:* uri-pchar))
                uri-path-absolute
                uri-path-rootless
                uri-path-empty))]

  ;; Define beginning-of-line pattern - match nothing or newline before
  [bol (:: (:* (:or #\newline #\return)))]
  )

(define (llm-md-lexer)
  
  ;; Track current message type with a simple variable
  (set! current-message-type 'unknown)

  ;; Start in agent chain mode when a message begins
  (set! in-agent-chain-mode? #t)  

  (lexer-src-pos
   [(eof) (token-EOF)]

   ;; Message delimiter rules - set message type and start in agent chain mode
   [(:: bol "###" (:* whitespace-char) "context" (:* whitespace-char) ">>>")
    (begin
      (set! current-message-type 'context)
      (set! in-agent-chain-mode? #t)
      (printf "Lexer: Found context message\n")
      (token-CONTEXT-START))]

   ;;; Match message delimiter "###" without consuming what follows
   [(:: bol "###" (:+ whitespace-char))
    (begin
      ;; Don't set message type yet - we'll determine that based on what follows
      (set! in-agent-chain-mode? #t)
      (printf "Lexer: Found message delimiter\n")
      (token-MESSAGE-DELIMITER))]

   ;; Match user/User/USER only in agent chain mode
   [(:: (:or "user" "User" "USER") (:* whitespace-char))
    (if in-agent-chain-mode?
        (begin
          (set! current-message-type 'user)
          (printf "Lexer: Found user identifier\n")
          (token-TEXT lexeme))
        (token-TEXT lexeme))]


   ;; Match agent names with optional trailing whitespace in agent chain mode
   [(:: (:& (:+ (:- alphabetic))
            (:~ (:or digit #\. #\- #\* #\+ #\[ #\])))
        (:* whitespace-char))
    (if in-agent-chain-mode?
        (begin
          (set! current-message-type 'agent)
          (printf "Lexer: Found agent identifier\n")
          ;; Extract just the agent name without trailing whitespace
          (token-TEXT lexeme))
        (token-TEXT lexeme))]

   ;; Newline handling - after the first newline in a message, we exit agent chain mode
   [(:: (:* whitespace-char) newline-char (:* whitespace-char))
    (begin
      (when in-agent-chain-mode?
        (set! in-agent-chain-mode? #f)
        (printf "Lexer: Exiting agent chain mode\n"))
      (token-NEWLINE))]
   
   ;; Whitespace
   [(:+ whitespace-char) (return-without-pos ((llm-md-lexer) input-port))]

   ;; Variable references - only tokenize as variables in user messages or agent chain mode
   [(:: "@" (:+ identifier-char)) 
    (if (or in-agent-chain-mode? (in-user-message?))
        (token-VARIABLE-NAME (substring lexeme 1))
        (token-TEXT lexeme))]
   
   ;; Command tokens - only tokenize as commands in user messages or agent chain mode
   [command-start
    (if (or in-agent-chain-mode? (in-user-message?))
        (token-COMMAND-START)
        (token-TEXT lexeme))]
   
   [command-end
    (if (or in-agent-chain-mode? (in-user-message?))
        (token-COMMAND-END)
        (token-TEXT lexeme))]

   [force-modifier
    (if (or in-agent-chain-mode? (in-user-message?))
        (token-FORCE-MODIFIER)
        (token-TEXT lexeme))]
   
   [pending-response
    (if (or in-agent-chain-mode? (in-user-message?))
        (token-PENDING-RESPONSE)
        (token-TEXT lexeme))]
   
   [comment-start
    (if (or in-agent-chain-mode? (in-user-message?))
        (token-COMMENT-START)
        (token-TEXT lexeme))]
   
   [escaped-text-delim
    (if (or in-agent-chain-mode? (in-user-message?))
        (token-ESCAPED-TEXT)
        (token-TEXT lexeme))]

   ;; Special syntax characters - handle based on message type and mode
   ["(" 
    (if (or in-agent-chain-mode? (in-user-message?))
        (token-LEFT-PAREN)
        (token-TEXT lexeme))]
   
   [")" 
    (if (or in-agent-chain-mode? (in-user-message?))
        (token-RIGHT-PAREN)
        (token-TEXT lexeme))]
   
   ["[" 
    (if (or in-agent-chain-mode? (in-user-message?))
        (token-LINK-START)
        (token-TEXT lexeme))]
   
   ["](" 
    (if (or in-agent-chain-mode? (in-user-message?))
        (token-LINK-END)
        (token-TEXT lexeme))]
   
   ["![" 
    (if (or in-agent-chain-mode? (in-user-message?))
        (token-IMAGE-START)
        (token-TEXT lexeme))]
   
   ["\"" 
    (if (or in-agent-chain-mode? (in-user-message?))
        (token-STRING-DELIMITER)
        (token-TEXT lexeme))]
   
   [":" 
    (if (or in-agent-chain-mode? (in-user-message?))
        (token-COLON)
        (token-TEXT lexeme))]
   
   ["=" 
    (if (or in-agent-chain-mode? (in-user-message?))
        (token-EQUALS)
        (token-TEXT lexeme))]
   
   ["_" 
    (if (or in-agent-chain-mode? (in-user-message?))
        (token-TERMINATOR)
        (token-TEXT lexeme))]
   
   ["$" 
    (if (or in-agent-chain-mode? (in-user-message?))
        (token-SHELL-COMMAND-SEPARATOR)
        (token-TEXT lexeme))]
     
   [">>=" 
    (if in-agent-chain-mode?
        (token-FAN-OUT)
        (token-TEXT lexeme))]
     
   [">>>" 
    (if in-agent-chain-mode?
        (token-SEQUENTIAL-FLOW)
        (token-TEXT lexeme))]
     
   ["=>>" 
    (if in-agent-chain-mode?
        (token-FAN-IN)
        (token-TEXT lexeme))]
   
   ;; URIs and other text
   [uri
    (if (or in-agent-chain-mode? (in-user-message?))
        (token-URI lexeme)
        (token-TEXT lexeme))]
   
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
    [(TERMINATOR) "_"]
    [(SHELL-COMMAND-SEPARATOR) "$"]
    [(STRING-DELIMITER) "\""]
    [(COLON) ":"]
    [(EQUALS) "="]
    [(RETURN-KEYWORD) "@return"]
    [(BREAK-KEYWORD) "@break"]
    [(CONTINUE-KEYWORD) "@continue"]
    [(EOF) ""]
    [else (error 'token->text "Unknown token type: ~a" token-type)]))

;; Convert a list of tokens back to the original text
(define (un-lex tokens)
  (string-join
   (for/list ([tok tokens])
     (token->text tok))
   ""))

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
  
  ;; Define lexer test cases without arithmetic expressions
  (define lexer-test-cases
    (list
     (hash 'description "Agent Identifiers (now TEXT)"
           'input "User Assistant AI-Model"
           'expected-types '(TEXT)
           'expected-values '("User Assistant AI-Model"))
     
     (hash 'description "Operations"
           'input ">>> >>= =>>"
           'expected-types '(SEQUENTIAL-FLOW FAN-OUT FAN-IN))
     
     (hash 'description "Agent Chain"
           'input "### User >>> Assistant >>> (Researcher >>> Critic)"
           'expected-types
           '(MESSAGE-DELIMITER TEXT SEQUENTIAL-FLOW TEXT SEQUENTIAL-FLOW LEFT-PAREN
                  TEXT SEQUENTIAL-FLOW TEXT RIGHT-PAREN))
     
     (hash 'description "Context"
           'input "### context >>>"
           'expected-types
           '(CONTEXT-START))
     
     (hash 'description "Agent Chain with variable"
           'input "### User >>> @file"
           'expected-types
           '(MESSAGE-DELIMITER TEXT SEQUENTIAL-FLOW VARIABLE-NAME)
           'expected-values '(#f "User " #f "file"))
     
     (hash 'description "Image link"
           'input "![something](https://www.anuna.io/)"
           'expected-types
           '(IMAGE-START TEXT LINK-END URI RIGHT-PAREN)
           'expected-values '(#f "something" #f "https://www.anuna.io/" #f))
     
     (hash 'description "Link and image"
           'input "Check out this [link](https://example.com) and ![image](https://example.com/image.jpg)"
           'expected-types
           '(TEXT LINK-START TEXT LINK-END URI RIGHT-PAREN TEXT IMAGE-START TEXT LINK-END URI RIGHT-PAREN)
           'expected-values '("Check out this "
                              #f "link" #f "https://example.com" #f " and " #f "image" #f "https://example.com/image.jpg" #f))
     
     (hash 'description "Link with query params"
           'input "[link](https://example.com?q=1)"
           'expected-types
           '(LINK-START TEXT LINK-END URI RIGHT-PAREN)
           'expected-values '(#f "link" #f "https://example.com?q=1" #f))
     
     (hash 'description "Link with fragment"
           'input "[link](http://www.example.org/foo.html#bar)"
           'expected-types
           '(LINK-START TEXT LINK-END URI RIGHT-PAREN)
           'expected-values '(#f "link" #f "http://www.example.org/foo.html#bar" #f))
     
     (hash 'description "Message Content"
           'input "Hello, @name! [Click here](https://example.com)"
           'expected-types '(TEXT VARIABLE-NAME TEXT LINK-START TEXT LINK-END URI RIGHT-PAREN)
           'expected-values '("Hello, " "name" "!" #f "Click here" #f "https://example.com" #f))
     
     (hash 'description "Commands and Variables"
           'input "{{!! @shell $ ls}} @variable_name"
           'expected-types '(COMMAND-START FORCE-MODIFIER VARIABLE-NAME SHELL-COMMAND-SEPARATOR TEXT
                                           COMMAND-END VARIABLE-NAME)
           'expected-values '(#f #f "shell" #f " ls" #f "variable_name"))
     
     (hash 'description "Comments and Escaped Text"
           'input "### user >>> Assistant \n ;; This is a comment\n```escaped text```"
           'expected-types '(MESSAGE-DELIMITER TEXT SEQUENTIAL-FLOW TEXT NEWLINE
                                               COMMENT-START TEXT NEWLINE ESCAPED-TEXT TEXT ESCAPED-TEXT)
           'expected-values '(#f "user " #f " Assistant " #f #f " This is a comment" #f #f "escaped text" #f))

     (hash 'description "Lex agent message content as text"
           'input "### Assistant >>> User \n ;; This is a comment\n```escaped text```"
           'expected-types '(MESSAGE-DELIMITER
                             TEXT
                             SEQUENTIAL-FLOW
                             TEXT
                             NEWLINE
                             TEXT
                             TEXT
                             NEWLINE
                             TEXT
                             TEXT
                             TEXT)
           'expected-values '(#f "Assistant " #f " User " #f ";;" " This is a comment" #f "```" "escaped text" "```"))
     
     (hash 'description "Mixed Content"
           'input "### User >>> Assistant\nHello, how are you?\n{{@name = \"Alice\"}}\n"
           'expected-types '(MESSAGE-DELIMITER TEXT SEQUENTIAL-FLOW TEXT NEWLINE TEXT NEWLINE
                                  COMMAND-START VARIABLE-NAME EQUALS
                                  STRING-DELIMITER TEXT STRING-DELIMITER COMMAND-END NEWLINE)
           'expected-values '(#f "User " #f " Assistant" #f "Hello, how are you?" #f
                                      #f "name" #f #f "Alice" #f #f #f))))
  
  (define (make-lexer-test-case test-case-data)
    (test-case
     (hash-ref test-case-data 'description)
     (let* ([input (hash-ref test-case-data 'input)]
            [expected-types (hash-ref test-case-data 'expected-types #f)]
            [expected-values (hash-ref test-case-data 'expected-values #f)]
            [tokens (lex-string input)])
       
       (printf "lexer ~a tokens ~a \n\n\n"  (hash-ref test-case-data 'description) (pretty-print tokens))
       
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
  
  (define un-lex-tests
    (test-suite
     "Un-lex tests"
     (test-case
      "basic unlexing"
      (define input "### context >>>\ntitle =\"TOML Example\" \n###user >>> aa\n\nHello dave!")
      (define tokens (lex-string input))
      (define reconstructed (un-lex tokens))
      (check-equal? input reconstructed))))
  
  (run-tests lexer-tests)
  ; (run-tests un-lex-tests)
  )
