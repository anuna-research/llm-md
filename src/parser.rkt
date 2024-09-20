#lang racket

(require parser-tools/yacc
         parser-tools/lex
         racket/contract
         racket/port
         (prefix-in : parser-tools/lex-sre)
         "lexer.rkt"
         "ast.rkt")

(provide
 (contract-out
  [parse-llm-md (-> input-port? (values llm-md-file? exact-nonnegative-integer? exact-nonnegative-integer?))]))

;; Struct definitions for position and token information
(struct position (offset line col) #:transparent)
(struct token-info (token start-pos end-pos) #:transparent)

;; @brief Debug logging function
;; @param message The message format string
;; @param args The arguments to be formatted into the message
(define (debug-log message . args)
  (printf "DEBUG: ~a~n" (apply format message args)))

;; Define the LLM-MD parser
(define llm-md-parser
  (parser
   (start llm-md-file)
   (end EOF)
   (tokens value-tokens syntax-tokens)
   (yacc-output "parser-conflicts.txt")
   (error
    (lambda (#:stack [stack #f] . args)
      (define (get-arg index default)
        (if (> (length args) index)
            (list-ref args index)
            default))

      (define tok-ok? (get-arg 0 #f))
      (define tok-name (get-arg 1 'unknown))
      (define tok-value (get-arg 2 #f))
      (define start-pos (get-arg 3 #f))
      (define end-pos (get-arg 4 #f))

      (define position-str
        (if (and start-pos (position? start-pos))
            (format " at line ~a, column ~a"
                    (position-line start-pos)
                    (position-col start-pos))
            ""))

      (error 'llm-md-parser
             "Parse error near ~a (token type: ~a)~a~a"
             tok-value
             tok-name
             position-str
             (if stack
                 (format "\nParser stack: ~a" stack)
                 ""))))
   (grammar
    (llm-md-file
    [(context-section agent-section) (llm-md-file (list $1 $2))])
    
    (context-section
     [(CONTEXT-SEPARATOR optional-newlines toml-document optional-newlines)
      (context-message $3)])

    (agent-section
     [(agent-messages) $1])

    (agent-messages
     [(agent-message) (list $1)]
     [(agent-message optional-newlines agent-messages) (cons $1 $3)])
   
    (context-message
     [(CONTEXT-SEPARATOR NEWLINE toml-document optional-newlines agent-message)
      (context-message $3)])

    (toml-document
     [(toml-expressions) (toml-content $1)]
     [(toml-expressions table-header toml-expressions)
      (toml-content (append $1 (list $2) $3))])

    (toml-expressions
     [() '()]
     [(toml-expression) (list $1)]
     [(toml-expression NEWLINE toml-expressions) (cons $1 $3)]
     [(toml-expression NEWLINE) (list $1)])

    (toml-expression
     [(toml-key-value) $1]
     [(table-header) $1]
     [(array-table-header) $1]
     [(COMMENT) (void)])

    (toml-table
     [(table-header optional-newlines toml-table-contents)
      (toml-table $1 $3)])

    (toml-array-of-tables
     [(array-table-header optional-newlines toml-table-contents)
      (toml-array-table $1 $3)])

    (table-header
     [(LEFT-BRACKET optional-whitespace toml-key optional-whitespace RIGHT-BRACKET NEWLINE)
      (toml-table $3 '())])

    (toml-table-contents
     [() '()]
     [(toml-key-value NEWLINE toml-table-contents) (cons $1 $3)]
     [(toml-table toml-table-contents) (cons $1 $2)]
     [(toml-array-of-tables toml-table-contents) (cons $1 $2)])

    (array-table-header
     [(LEFT-BRACKET LEFT-BRACKET optional-whitespace toml-key optional-whitespace RIGHT-BRACKET RIGHT-BRACKET NEWLINE)
      $4])

    (toml-key-value
     [(toml-key optional-whitespace EQUALS optional-whitespace toml-value)
      (toml-key-value $1 $5)])

    (toml-key
     [(TEXT) $1]
     [(QUOTED-TEXT) $1]
     [(TEXT DOT toml-key) (string-append $1 "." $3)])

    (toml-value
     [(TEXT) (toml-string $1)]
     [(QUOTED-TEXT) (toml-string $1)]
     [(MULTI_LINE_STRING) (toml-string $1)]
     [(NUMBER) (if (integer? $1) (toml-integer $1) (toml-float $1))]
     [(BOOLEAN) (toml-boolean $1)]
     [(toml-array) $1]
     [(toml-inline-table) $1])

    (toml-array
     [(LEFT-BRACKET optional-whitespace RIGHT-BRACKET) (toml-array '())]
     [(LEFT-BRACKET optional-whitespace toml-array-items optional-whitespace RIGHT-BRACKET) (toml-array $3)])

    (toml-array-items
     [(toml-value) (list $1)]
     [(toml-value optional-whitespace COMMA optional-whitespace toml-array-items) (cons $1 $5)]
     [(toml-value optional-whitespace) (list $1)])

    (toml-inline-table
     [(LEFT-BRACE optional-whitespace RIGHT-BRACE) (toml-table #f '())]
     [(LEFT-BRACE optional-whitespace toml-inline-table-items optional-whitespace RIGHT-BRACE) (toml-table #f $3)])

    (toml-inline-table-items
     [(toml-key-value) (list $1)]
     [(toml-key-value optional-whitespace COMMA optional-whitespace toml-inline-table-items) (cons $1 $5)]
     [(toml-key-value optional-whitespace) (list $1)])

    (agent-message
     [(agent-chain NEWLINE optional-message-content)
      (agent-message $1 $3)])

    (optional-message-content
     [() '()]
     [(message-content) $1])

    (agent-chain
     [(sequential-chain NEWLINE) $1]
     [(fan-out-chain NEWLINE) $1])

    (fan-out-chain
     [(agent-identifier FAN-OUT-SEPARATOR agent-list AGENT-SEPARATOR agent-identifier)
      (fan-out-chain $1 $3 $5)]
     [(agent-identifier FAN-OUT-SEPARATOR agent-list BALANCED-TARGET-SEPARATOR balanced-target-list)
      (fan-out-chain $1 $3 $5)])

    (sequential-chain
     [(agent-identifier optional-whitespace AGENT-SEPARATOR optional-whitespace agent-identifier)
      (sequential-chain (list $1 $5))]
     [(agent-identifier optional-whitespace AGENT-SEPARATOR optional-whitespace sequential-chain)
      (sequential-chain (cons $1 (sequential-chain-agents $5)))])

    (agent-list
     [(agent-identifier agent-identifier)
      (agent-list (list $1 $2))])

    (balanced-target-list
     [(target target)
      (balanced-target-list (list $1 $2))])

    (target
     [(agent-identifier) $1]
     [(parallel-chain) $1]
     [(MESSAGE-TERMINATOR) (message-terminator)])

    (parallel-chain
     [(agent-identifier) (parallel-chain $1 '())]
     [(agent-identifier LEFT-PAREN sequential-chain RIGHT-PAREN)
      (parallel-chain $1 (list $3))]
     [(agent-identifier LEFT-PAREN sequential-chain RIGHT-PAREN parallel-chain)
      (parallel-chain $1 (cons $3 (parallel-chain-sub-chains $5)))])

    (agent-identifier
     [(TEXT) (agent-identifier $1)]
     [(VARIABLE-OP TEXT) (agent-identifier $2)]
     [() (agent-identifier "")])

    (message-content
     [(message-content-items) $1])

    (message-content-items
     [(message-content-item) (list $1)]
     [(message-content-item WHITESPACE message-content-items) (cons $1 $3)]
     [(message-content-item NEWLINE message-content-items) (cons $1 $3)]
     [(message-content-item NEWLINE) (list $1)])  ; Allow content to end with a newline

    (message-content-item
     [(TEXT) $1]
     [(link) $1]
     [(image) $1]
     [(llm-md-command) $1]
     [(comment) $1]
     [(escaped-text) $1])

    (link
     [(LINK-START TEXT LINK-END TEXT)
      (link $2 $4 #f)]
     [(LINK-START TEXT LINK-END TEXT TEXT)
      (link $2 $4 $5)])

    (image
     [(IMAGE-START TEXT LINK-END TEXT)
      (image $2 $4 #f)]
     [(IMAGE-START TEXT LINK-END TEXT TEXT)
      (image $2 $4 $5)])

    (llm-md-command
     [(COMMAND-START command-content COMMAND-END)
      (llm-md-command #f $2)]
     [(COMMAND-START FORCE-MODIFIER command-content COMMAND-END)
      (llm-md-command #t $3)])

    (command-content
     [(shell-command) $1]
     [(variable-operation) $1]
     [(PENDING-RESPONSE) (pending-response)])

    (shell-command
     [(TEXT TEXT) (shell-command $1 $2)]
     [(TEXT) (shell-command #f $1)])

    (variable-operation
     [(VARIABLE-OP TEXT) (variable-operation $2 #f)]
     [(VARIABLE-OP TEXT TEXT) (variable-operation $2 $3)]
     [(VARIABLE-OP TEXT NUMBER) (variable-operation $2 $3)]
     [(VARIABLE-OP TEXT BOOLEAN) (variable-operation $2 $3)])

    (comment
     [(COMMENT-START TEXT) (comment $2)])

    (escaped-text
     [(ESCAPED-TEXT-START TEXT ESCAPED-TEXT-END)
      (escaped-text $2)])

    (optional-whitespace
     [() (void)]
     [(WHITESPACE) (void)])

    (optional-newlines
     [() (void)]
     [(NEWLINE optional-newlines) (void)]))))

;; @brief Extracts the actual token from a token-info structure
;; @param tok A token-info structure or a raw token
;; @return The actual token
(define (extract-token tok)
  (if (token-info? tok)
      (token-info-token tok)
      tok))

;; @brief Creates a lexer function that wraps tokens in token-info structures
;; @param input-port The input port to read from
;; @return A function that returns token-info structures
(define (create-wrapped-lexer input-port)
  (lambda ()
    (define token-start (file-position input-port))
    (define token (llm-md-lexer input-port))
    (define token-end (file-position input-port))
    (define-values (line col pos) (port-next-location input-port))
    (token-info token
                (position token-start line col)
                (position token-end line (+ col (- token-end token-start))))))

;; @brief Parses an LLM-MD file from the given input port
;; @param input-port An input port containing the LLM-MD content
;; @return A tuple containing:
;;         1. An llm-md-file struct representing the parsed content
;;         2. The starting position of the parsed content
;;         3. The ending position of the parsed content
;; @note This function may raise an error if parsing fails
(define/contract (parse-llm-md input-port)
  (-> input-port? (values llm-md-file? exact-nonnegative-integer? exact-nonnegative-integer?))
  (port-count-lines! input-port)
  (define start-pos (file-position input-port))
  (define wrapped-lexer (create-wrapped-lexer input-port))
  (define parse-result
    (llm-md-parser (lambda ()
                     (define token-info (wrapped-lexer))
                     (define token (extract-token (token-info-token token-info)))
                     (debug-log "Token: ~a" token)
                     token)))
  (define end-pos (file-position input-port))

  (if (llm-md-file? parse-result)
      (values parse-result start-pos end-pos)
      (error 'parse-llm-md "Parser did not return an llm-md-file struct")))
