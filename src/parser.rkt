#lang racket

(require parser-tools/yacc
         parser-tools/lex
         racket/contract
         racket/exn
         toml
         (prefix-in : parser-tools/lex-sre)
         "lexer.rkt"
         "ast.rkt"
         "tokens.rkt")

(provide
 (contract-out
  [parse-llm-md (-> input-port? (values llm-md-file? exact-nonnegative-integer? exact-nonnegative-integer?))])
 exn:fail:llm-md
 exn:fail:llm-md?)

;; Define the custom exception structure
;; Define the custom exception structure
(define-struct (exn:fail:llm-md exn:fail:syntax) 
  ([token]
   [start-pos]
   [end-pos])
  #:transparent)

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
   (src-pos)
   (precs
    (left AGENT-SEPARATOR)
    (left FAN-OUT-SEPARATOR BALANCED-TARGET-SEPARATOR)
    (left LEFT-PAREN RIGHT-PAREN))
   ;;   (yacc-output "parser-conflicts.txt")
   ;; Error handling
   (error
    (lambda (position-token)
      ;; Extract token and position information from position-token
      (define tok (position-token-token position-token))
      (define start-pos (position-token-start-pos position-token))
      (define end-pos (position-token-end-pos position-token))

      ;; Get the token name and value
      (define tok-name (if (token? tok) (token-name tok) 'unknown))
      (define tok-value (if (token? tok) (token-value tok) ""))

      ;; Create the position string
      (define position-str
        (if (and start-pos (position? start-pos))
            (format " at line ~a, column ~a"
                    (position-line start-pos)
                    (position-col start-pos))
            ""))

      ;; Create the error message
      (define error-msg
        (format "Parse error near '~a' (token type: ~a)~a"
                tok-value
                tok-name
                position-str))

      ;; Raise the custom exception
      (raise
       (make-exn:fail:llm-md
        error-msg
        (current-continuation-marks)
        '()
        tok-value
        start-pos
        end-pos))))

   (grammar

    (llm-md-file
     [(optional-newlines sections optional-newlines) (llm-md-file $2)])

    (sections
     [(section) (list $1)]
     [(sections optional-newlines section) (append $1 (list $3))])

    (section
     [(context-section) $1]
     [(agent-message) $1])


    (context-section
     [(CONTEXT-SEPARATOR TOML_CONTENT)
      (context-message (parse-toml-string $2))]
     ;; Optional rules
     [(CONTEXT-SEPARATOR NEWLINE TOML_CONTENT NEWLINE)
      (context-message (parse-toml-string $3))]
     ;; Accessing position information
     [(CONTEXT-SEPARATOR TOML_CONTENT)
      (context-message (parse-toml-string $2))]
     )

    ;; Agent Messages
    (agent-message
     [(agent-chain NEWLINE optional-message-content)
      (agent-message $1 $3)]
     [(agent-chain optional-message-content)
      (agent-message $1 $2)])

    (optional-message-content
     [() '()]
     [(message-content) $1])

    (message-content
     [(message-content-item) (list $1)]
     [(message-content-item message-content) (cons $1 $2)])

    ;; Agent Chain
    (agent-chain
     [(agent-identifier AGENT-SEPARATOR agent-identifier)
      (sequential-chain (list $1 $3))]
     [(agent-identifier AGENT-SEPARATOR agent-chain)
      (sequential-chain (cons $1 (sequential-chain-agents $3)))]
     [(agent-identifier FAN-OUT-SEPARATOR agent-list fan-out-chain-end)
      (fan-out-chain $1 $3 $4)])

    ;; Fan-Out Chain End
    (fan-out-chain-end
     [(AGENT-SEPARATOR agent-identifier)
      $2]
     [(BALANCED-TARGET-SEPARATOR balanced-target-list)
      $2])

    ;; Agent List
    (agent-list
     [(agent-identifier) (list $1)]
     [(agent-identifier WHITESPACE agent-list)
      (cons $1 $3)]
     [(agent-identifier agent-list)
      (cons $1 $2)])

    ;; Balanced Target List
    (balanced-target-list
     [(target) (list $1)]
     [(target WHITESPACE balanced-target-list)
      (cons $1 $3)]
     [(target balanced-target-list)
      (cons $1 $2)])

    ;; Target
    (target
     [(agent-identifier) $1]
     [(parallel-chain) $1]
     [(MESSAGE-TERMINATOR) (message-terminator)])

    ;; Parallel Chain
    (parallel-chain
     [(agent-identifier LEFT-PAREN sequential-chain RIGHT-PAREN)
      (parallel-chain $1 (list $3))]
     [(agent-identifier LEFT-PAREN sequential-chain RIGHT-PAREN parallel-chain)
      (parallel-chain $1 (cons $3 (parallel-chain-sub-chains $5)))]
     [(agent-identifier) (parallel-chain $1 '())])

    ;; Sequential Chain within Parallel Chain
    (sequential-chain
     [(agent-identifier AGENT-SEPARATOR agent-identifier)
      (sequential-chain (list $1 $3))]
     [(agent-identifier AGENT-SEPARATOR sequential-chain)
      (sequential-chain (cons $1 (sequential-chain-agents $3)))])

    ;; Agent Identifier
    (agent-identifier
     [(TEXT) (agent-identifier $1)]
     [(VARIABLE-OP TEXT) (agent-identifier $2)]
     [(VARIABLE-OP) (agent-identifier "")]
     [() (agent-identifier "")])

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
     [(LINK-START TEXT LINK-END TEXT RIGHT-PAREN)
      (link $2 $4 #f)]
     [(LINK-START TEXT LINK-END TEXT TEXT RIGHT-PAREN)
      (link $2 $4 $5)])

    (image
     [(IMAGE-START TEXT LINK-END TEXT RIGHT-PAREN)
      (image $2 $4 #f)]
     [(IMAGE-START TEXT LINK-END TEXT TEXT RIGHT-PAREN)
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

;; Utility function to parse TOML content
(define (parse-toml-string toml-str)
  (printf "Parsing TOML content:\n~a\n" toml-str)
  (define toml-data (parse-toml toml-str))
  (toml-content toml-data))

;; Parses an LLM-MD file from the given input port
(define/contract (parse-llm-md input-port)
  (-> input-port? (values llm-md-file? exact-nonnegative-integer? exact-nonnegative-integer?))
  (port-count-lines! input-port)
  (define lexer (llm-md-lexer input-port))  ;; Use the lexer directly
    (define parse-result
      (llm-md-parser lexer))
    (define end-pos (file-position input-port))
    (if (llm-md-file? parse-result)
        (values parse-result 0 0)  ;; Adjust start and end positions as needed
        (error 'parse-llm-md "Parser did not return an llm-md-file struct")))

;; Helper functions


;; TODO - remove token-info references - use position-token provided by parser-tools/lex

;; Create the wrapped lexer function
(define (extract-token tok)
  (cond
    [(token-info? tok) (token-info-token tok)]
    [else tok]))

(define (get-error-line input-port pos)
  (parameterize ([port-next-location input-port])
    (file-position input-port pos)
    (define line (read-line input-port))
    (file-position input-port pos) ; Reset the position
    line))

(define (create-wrapped-lexer input-port)
  (let ([lexer (llm-md-lexer input-port)])
    (lambda ()
      (define tok (lexer))
      (if (token-info? tok)
          ;; Token already includes position info; return as is
          tok
          ;; Wrap token with position info
          (let ()
            ;; Capture start position before reading the token
            (define-values (start-line start-col start-pos) (port-next-location input-port))
            ;; Since we've already read the token, we need to get the end position
            (define token-end (file-position input-port))
            (define-values (end-line end-col end-pos) (port-next-location input-port))
            (token-info tok
                        (make-position start-pos start-line start-col)
                        (make-position end-pos end-line end-col)))))))
