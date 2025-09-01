#lang racket

(require parser-tools/lex
         parser-tools/yacc
         racket/port
         racket/string
         racket/list
         racket/pretty
         racket/contract
         "ast.rkt"
         "lexer.rkt"
         "../logging.rkt"
         "../interpreter/types.rkt"
         toml)

;; Local raise-context-error function to avoid circular dependencies
(define (raise-context-error fmt . args)
  (define msg (apply format fmt args))
  (log-error "~a" msg)
  (raise (exn:fail:context msg (current-continuation-marks))))

(provide (contract-out
          [parse-llm-md
           (-> input-port?
               (values llm-md-file? exact-nonnegative-integer? exact-nonnegative-integer?))]
          [parse-patches-from-file
           (->* (input-port?) ((or/c string? #f)) (listof hash?))]
          [extract-patches-from-content
           (->* (string?) ((or/c string? #f)) (listof hash?))])
         exn:fail:llm-md
         exn:fail:llm-md?)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Exception Definitions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(struct exn:fail:llm-md exn:fail:syntax (token start-pos end-pos)
  #:transparent
  #:constructor-name make-exn:fail:llm-md)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Main Parser
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Main entry point for parsing LLM-MD files
(define (parse-llm-md input-port)
  ;; Ensure line counting is enabled
  (port-count-lines! input-port)
  (define start-pos (file-position input-port))

  (log-debug "Starting parse-llm-md")

  (with-handlers ([exn:fail:llm-md? (λ (e)
                                      (log-error "LLM-MD parse error: ~a" (exn-message e))
                                      (raise e))]
                  [exn:fail? (λ (e)
                               (log-error "General parse error: ~a" (exn-message e))
                               (raise e))])

    ;; Split input into messages
    (define messages (split-into-messages input-port))
    (log-debug "Split into ~a messages" (length messages))

    ;; Parse each message according to its type
    (define parsed-messages
      (for/list ([msg (in-list messages)]
                 [msg-index (in-naturals 1)])
        (define header (car msg))
        (define content (cdr msg))
        (define msg-type (classify-message-type header))

        (log-debug "Parsing message ~a of type ~a" msg-index msg-type)

        (with-handlers ([exn:fail?
                         (λ (e)
                           (log-error "Error parsing message ~a (type: ~a): ~a"
                                      msg-index
                                      msg-type
                                      (exn-message e))
                           (log-error "Message header: ~s" header)
                           (log-error "Message content (first 200 chars): ~s"
                                      (substring content 0 (min 200 (string-length content))))
                           (raise e))])

          (case msg-type
            [(context) (parse-context-message content)]
            [(user)
             (define agent-chain (parse-agent-chain header))
             (agent-message agent-chain (parse-user-message-content content))]
            [(agent)
             (define agent-chain (parse-agent-chain header))
             (agent-message agent-chain (parse-user-message-content content))]
            [else
            (log-warning "Unknown message type, treating as agent message: ~a" msg-type)
            (agent-message (agent-chain (list (agent-element (agent (agent-id "assistant")) #f #f)))
            (parse-user-message-content content))]))))

    (define end-pos (file-position input-port))
    (log-debug "Successfully parsed LLM-MD file")
    (values (llm-md-file parsed-messages) start-pos end-pos)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Message Splitter
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Split the input into individual messages
(define (split-into-messages input-port)
  ;; Read the entire file content
  (define content (port->string input-port))
  (log-debug "Read file content, length: ~a characters" (string-length content))

  ;; Reset port position to the beginning if possible
  (when (file-position input-port)
    (file-position input-port 0))

  ;; Helper function to check if a position is inside triple backticks
  (define (position-in-backticks? pos content)
    (define before-pos (substring content 0 pos))
    (define backtick-matches (regexp-match-positions* #rx"```" before-pos))
    ;; If odd number of ``` before this position, we're inside backticks
    (odd? (length backtick-matches)))

  ;; Define the pattern to match message headers with correct flag syntax
  (define header-pattern #rx"###[^\n]*(>>>|>>=|=>>|!>>)[^\n]*\n")

  ;; Find all positions of headers, excluding those inside backticks
  (define header-positions
    (filter (lambda (pos) (not (position-in-backticks? (car pos) content)))
            (for/list ([m (in-list (regexp-match-positions* header-pattern content))])
              (cons (car m) (cdr m)))))

  ;; Also match "### context >>>" headers, excluding those inside backticks
  (define context-pattern #px"### (?:context|Context|CONTEXT)(>>>)[^\n]*\n")

  (define context-positions
    (filter (lambda (pos) (not (position-in-backticks? (car pos) content)))
            (for/list ([m (in-list (regexp-match-positions* context-pattern content))])
              (cons (car m) (cdr m)))))

  ;; Combine and sort all header positions
  (define all-positions (sort (append header-positions context-positions) < #:key car))
  (log-debug "Found ~a message headers" (length all-positions))

  ;; If no headers found, return entire content as a single message
  (if (null? all-positions)
      (begin
        (log-debug "No message headers found, treating as single message")
        (list (cons "" content)))

      ;; Extract header and message pairs
      (let loop ([positions all-positions]
                 [start 0]
                 [result '()])
        (if (null? positions)
            ;; Get any content after the last header
            (let ([last-content (substring content start)])
              (if (string=? last-content "")
                  (reverse result)
                  (reverse (cons (cons "" last-content) result))))

            ;; Extract the current header and message
            (let* ([pos (car positions)]
                   [header-start (car pos)]
                   [header-end (cdr pos)]
                   [header (substring content header-start header-end)]
                   [before-content (if (= start 0)
                                       ""
                                       (substring content start header-start))])

              ;; If there's content before the current header, add it
              (define new-result
                (if (string=? before-content "")
                    result
                    (cons (cons "" before-content) result)))

              ;; Find the message content for this header
              (if (null? (cdr positions))
                  ;; Last header - content goes to the end
                  (reverse (cons (cons header (substring content header-end)) new-result))
                  ;; More headers - content goes to the next header
                  (let ([next-header-start (caar (cdr positions))])
                    (loop (cdr positions)
                          next-header-start
                          (cons (cons header (substring content header-end next-header-start))
                                new-result)))))))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Message Type Classification
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Classify message type from header
(define (classify-message-type header)
  (cond
    ;; Context message
    [(regexp-match? #rx"### context >>>" header) 'context]

    ;; User message (with specific user identifier)
    [(regexp-match? #rx"### (user|User|USER)" header) 'user]

    ;; Agent message (any other header)
    [(regexp-match? #rx"###" header) 'agent]

    ;; Default case (no header or unrecognized)
    [else 'unknown]))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Context Message Parser
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Parse a context message (TOML parser)
(define (parse-context-message content)
  (log-debug "parse-context-message: Received content (first 200 chars): ~s"
             (substring content 0 (min 200 (string-length content))))

  (with-handlers ([exn:fail? (λ (e)
                               (raise-context-error "TOML parse error in context message: ~a"
                                                    (exn-message e)))])

    ;; The MAIN FIX: Call parse-toml directly with the raw string content.
    (define parsed-toml (parse-toml content))

    (log-debug "parse-context-message: Successfully parsed TOML. Result keys: ~s"
               (hash-keys parsed-toml))

    (context-message parsed-toml)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (format-stack stack)
  (string-join (map (λ (item)
                      (format "~a"
                              (if (symbol? item)
                                  item
                                  (format "~a:~a" (car item) (cdr item)))))
                    stack)
               " "))

;; Helper function to parse session or shell commands
;; This handles syntax like: @session:name $ command or @shell:operation $ args
(define (parse-session-or-shell prefix command-text)
  (log-debug "parse-session-or-shell: prefix=~s, command-text=~s" prefix command-text)
  (cond
    ;; @session-<name> - extract session name and create session command (dash syntax)
    [(and prefix (regexp-match #rx"^session-([a-zA-Z0-9_-]+)$" prefix))
     =>
     (lambda (matches)
       (define session-name (cadr matches))
       (log-debug "Matched session command: name=~s, cmd=~s" session-name command-text)
       (session-command session-name command-text))]
    ;; @session:<name> - extract session name and create session command (colon syntax, if reconstructed)
    [(and prefix (regexp-match #rx"^@session:([a-zA-Z0-9_-]+)$" prefix))
     =>
     (lambda (matches)
       (define session-name (cadr matches))
       (log-debug "Matched session command: name=~s, cmd=~s" session-name command-text)
       (session-command session-name command-text))]
    ;; @shell-<operation> - create shell session command (dash syntax)
    [(and prefix (regexp-match #rx"^shell-(.*)$" prefix))
     =>
     (lambda (matches)
       (define operation (cadr matches))
       (log-debug "Matched shell operation: op=~s" operation)
       (session-command #f
                        (if (string=? (string-trim command-text) "")
                            operation
                            (string-append operation " " command-text))))]
    ;; @shell:<operation> - create shell session command (colon syntax, if reconstructed)
    [(and prefix (regexp-match #rx"^@shell:(.*)$" prefix))
     =>
     (lambda (matches)
       (define operation (cadr matches))
       (log-debug "Matched shell operation: op=~s" operation)
       (session-command #f
                        (if (string=? (string-trim command-text) "")
                            operation
                            (string-append operation " " command-text))))]
    ;; Default case - treat as regular shell command with specified shell
    [else
     (log-debug "Defaulting to shell command with shell=~s" prefix)
     (shell-command prefix command-text)]))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Agent Chain Parser
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Helper function to extract the agent from an agent-chain or agent-element
(define (agent-chain-agent chain)
  (cond
    [(agent-chain? chain) (first (flatten (agent-chain-elements chain)))]
    [(agent-element? chain) (agent-element-agent chain)]
    [else (error 'agent-chain-agent "Invalid agent chain")]))

(define (extract-agents text)
  (define agent-regex #rx"[a-zA-Z][a-zA-Z0-9_-]*")
  (if (regexp-match? #rx":" text)
      (let* ([parts (string-split text ":")]
             [label (string-trim (first parts))]
             [agent-name (string-trim (second parts))])
        (list (cons agent-name label))) ; Swap: agent-name first, label second
      (map (lambda (a) (cons a #f)) ; Agent name first, no label
           (regexp-match* agent-regex (string-trim text)))))

(define (parse-agent-chain header)
  (log-debug "Parsing agent chain from header: ~s" header)

  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Error parsing agent chain from header: ~s" header)
                               (log-error "Agent chain parse error: ~a" (exn-message e))
                               (raise e))])

    ;; Now parse the chain part
    (define chain-part
      (if (regexp-match? #rx"###" header)
          (let ([matches (regexp-match #rx"###\\s*(.*?)\\s*$" header)])
            (if (and matches (>= (length matches) 2))
                (string-trim (cadr matches))
                ""))
          header))

    (log-debug "Extracted chain part: ~s" chain-part)

    (define input-port (open-input-string chain-part))
    (port-count-lines! input-port)
    (define start-pos (file-position input-port))

    ;; Store the input string for error reporting
    (define input-string chain-part)

    (define (lex)
      ((llm-md-lexer) input-port))

    (define parse-result ((agent-chain-parser input-string) lex))

    (if (agent-chain? parse-result)
        (begin
          (log-debug "Successfully parsed agent chain with ~a elements"
                     (length (agent-chain-elements parse-result)))
          parse-result)
        (begin
          (log-error "Parser did not return an agent-chain struct")
          (error 'parse-agent-chain "Parser did not return an agent-chain struct")))))

(define (agent-chain-parser input-string)
  (parser
   (start agent-chain)
   (end EOF)
   (tokens value-tokens syntax-tokens)
   ;; Define operator precedence and associativity
   (precs (nonassoc EOF)
          (nonassoc MESSAGE-DELIMITER) ; Give MESSAGE-DELIMITER lowest precedence
          (left NEWLINE)
          (left TEXT URI VARIABLE-NAME EQUALS) ; Group these together with left associativity
          (left COMMAND-END)
          (right FAN-IN)
          (right SEQUENTIAL-FLOW)
          (right FAN-OUT)
          (right AGENT-LOOP)) ;; Highest precedence
   (src-pos)
   (error (λ (tok-ok? tok-name tok-value start-pos end-pos #:stack stack)
            (define line-number (position-line start-pos))
            (define column-number (position-col start-pos))

            ;; Log the error through our logging system
            (log-error "Agent chain parse error at line ~a, column ~a: Unexpected ~a '~a'"
                       line-number
                       column-number
                       tok-name
                       tok-value)

            ;; Extract and display the error line
            (define lines (string-split input-string "\n"))
            (when (and (> line-number 0) (<= line-number (length lines)))
              (define error-line (list-ref lines (- line-number 1)))
              (log-error "Error line: ~s" error-line)
              (when (> column-number 0)
                (log-error "~a^" (make-string (- column-number 1) #\space))))

            ;; Add suggestion based on token type
            (log-info "Suggestion: ~a"
                      (case tok-name
                        [(EOF) "Check for unclosed delimiters or missing content"]
                        [(RIGHT-PAREN LEFT-PAREN) "Check for mismatched parentheses"]
                        [(AGENT-LOOP)
                         "The loop operator '!>>' must connect two agents, like 'agent1 !>> agent2'."]
                        [(COMMAND-START COMMAND-END) "Check for mismatched {{ }} delimiters"]
                        [(LINK-END) "Check for incomplete link format [text](url)"]
                        [else "Verify syntax near this position"]))

            ;; Create the standard syntax error
            (define stx
              (datum->syntax #f
                             tok-value
                             (list 'llm-md
                                   line-number
                                   column-number
                                   (position-offset start-pos)
                                   (- (position-offset end-pos) (position-offset start-pos)))))

            (raise (make-exn:fail:llm-md
                    (format "Agent chain parse error at line ~a, column ~a: Unexpected ~a"
                            line-number
                            column-number
                            tok-name)
                    (current-continuation-marks)
                    (list stx)
                    tok-value
                    start-pos
                    end-pos))))
   ;; Grammar rules.
   (grammar
    (agent-chain [(chain-elements) (agent-chain $1)]
                 [() (agent-chain (list (agent-element (agent (agent-id "")) #f #f)))])
    (chain-elements [(agent-element-list) $1]
                    [(chain-elements flow-operation optional-agent-element-list)
                    (let ([target-list (if (null? $3)
                    (list (agent-element (agent (agent-id "assistant")) #f #f))
                    $3)])
                       (append $1
                               (map (lambda (elem) (struct-copy agent-element elem [operation $2]))
                                    target-list)))]
                    ;; Rule for loop WITH an explicit body
                    [(agent-element-list AGENT-LOOP agent-element-list)
                     (prec AGENT-LOOP)
                     (list (agent-element (agent-loop-chain (car $1) $3 (hash)) #f #f))]
                    ;; Rule for implicit self-loop
                    [(agent-element-list AGENT-LOOP)
                     (prec EOF)
                     (list (agent-element (agent-loop-chain (car $1) $1 (hash)) #f #f))])
    (optional-agent-element-list [() '()] [(agent-element-list) $1])
    (agent-element-list [(agent-element) $1]
                        [(LEFT-PAREN agent-chain RIGHT-PAREN) (list (agent-element $2 #f #f))])
    (agent-element [(VARIABLE-NAME) (list (agent-element (node-reference (agent-id $1)) #f #f))]
                   [(EVAL-KEYWORD) (list (agent-element (eval-agent) #f #f))]
                   [(TEXT)
                    (map (lambda (a)
                           (agent-element (agent (agent-id (car a)))
                                          #f
                                          (if (cdr a)
                                              (agent-label (cdr a))
                                              #f)))
                         (extract-agents $1))])
    (flow-operation [(SEQUENTIAL-FLOW) (operation 'sequential)]
                    [(FAN-OUT) (operation 'fan-out)]
                    [(FAN-IN) (operation 'fan-in)]))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; User Message Content Parser
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (token->text-content tok)
  (define token-str
    (case tok
      [(LEFT-PAREN) "("]
      [(RIGHT-PAREN) ")"]
      [(LEFT-BRACE) "{"]
      [(RIGHT-BRACE) "}"]
      [(LINK-START) "["]
      [(LINK-END) "]("]
      [(IMAGE-START) "!["]
      [(COLON) ":"]
      [(EQUALS) "="]
      [(MESSAGE-DELIMITER) "###"]
      [(FAN-OUT) ">>="]
      [(FAN-IN) "=>>"]
      [(SEQUENTIAL-FLOW) ">>>"]
      [(COMMAND-START) "{{"]
      [(COMMAND-END) "}}"]
      [(FORCE-MODIFIER) "!!"]
      [(PENDING-RESPONSE) "??"]
      [(COMMENT-START) ";;"]
      [(TERMINATOR) "_"]
      [(DOLLAR) "$"]
      [else (format "~a" tok)]))
  (text-content token-str))

(define (parse-user-message-content content)
  (log-debug "Parsing user message content (length: ~a)" (string-length content))

  (with-handlers ([exn:fail:llm-md? (λ (e)
                                      (log-error "LLM-MD user content parse error: ~a"
                                                 (exn-message e))
                                      (raise e))]
                  [exn:fail? (λ (e)
                               (log-error "General user content parse error: ~a" (exn-message e))
                               (log-error "Problematic content (first 500 chars): ~s"
                                          (substring content 0 (min 500 (string-length content))))
                               (raise e))])

    ;; Ensure that line counting is enabled on the input port.
    (define input-port (open-input-string content))
    (port-count-lines! input-port)
    (define start-pos (file-position input-port))

    ;; Create a lexer function that closes over the input-port
    (define (lex)
      ((llm-md-lexer) input-port))

    ;; Parse the input using the LLM-MD parser.
    (define parse-result ((llm-md-parser content) lex))

    (log-debug "Successfully parsed user message content with ~a items" (length parse-result))
    parse-result))

(define (llm-md-parser input-string)
  (parser
   (start user-message-content)
   (end EOF)
   (tokens value-tokens syntax-tokens)
   ;; Precedence declarations to resolve conflicts
   (precs (nonassoc EOF) ;; Lowest precedence
          (nonassoc NEWLINE)
          (left TEXT URI VARIABLE-NAME PATH) ;; Basic content tokens
          (left STRING-DELIMITER)
          (left COMMENT-START) ;; Comments
          (left LINK-START IMAGE-START) ;; Start of structured elements
          (left LINK-END) ;; End of link text
          (left LEFT-PAREN RIGHT-PAREN) ;; Parentheses
          (left ESCAPED-TEXT) ;; Escaped text blocks
          (left COMMAND-START) ;; Commands
          (left FORCE-MODIFIER) ;; Force modifier
          (left COMMAND-END) ;; End commands
          (left PENDING-RESPONSE) ;; Pending responses
          (left TERMINATOR) ;; Terminators
          (left COLON) ;; Colons
          (right EQUALS) ;; Assignment has higher precedence and right associativity
          (left PIPE-OP SOFT-PIPE-OP) ;; Pipe operators
          (right DOLLAR) ;; Shell commands and tools - right associative
          (left MESSAGE-DELIMITER
                FAN-OUT
                FAN-IN
                SEQUENTIAL-FLOW
                AGENT-LOOP)) ;; Message and flow operators - highest
   (src-pos)
   (error
    (λ (tok-ok? tok-name tok-value start-pos end-pos #:stack stack)
      (define line-number (position-line start-pos))
      (define column-number (position-col start-pos))

      ;; Log the error immediately
      (log-error "User message parse error at line ~a, column ~a: Unexpected token '~a' (type: ~a)"
                 line-number
                 column-number
                 tok-value
                 tok-name)

      ;; Extract and display the error line
      (define lines (string-split input-string "\n"))

      (when (and (> line-number 0) (<= line-number (length lines)))
        (define error-line (list-ref lines (- line-number 1)))
        (log-error "Error line: ~s" error-line)
        (when (> column-number 0)
          (log-error "~a^" (make-string (- column-number 1) #\space))))

      ;; Log additional context
      (log-error "Parse stack: ~a" (format-stack stack))

      ;; Add helpful suggestions based on token type
      (log-info "Parse suggestion: ~a"
                (case tok-name
                  [(EOF) "Unexpected end of input - check for unclosed brackets, commands, or quotes"]
                  [(RIGHT-PAREN LEFT-PAREN) "Check for mismatched parentheses in links or commands"]
                  [(COMMAND-START COMMAND-END) "Check for mismatched {{ }} command delimiters"]
                  [(LINK-START LINK-END) "Check for incomplete link format: [text](url)"]
                  [(IMAGE-START) "Check for incomplete image format: ![alt](url)"]
                  [(STRING-DELIMITER) "Check for unclosed quotes"]
                  [(ESCAPED-TEXT) "Check for unclosed ``` escaped text blocks"]
                  [else "Verify syntax near this position"]))

      (define error-msg
        (format "User message parse error at line ~a, column ~a: Unexpected token '~a' (type: ~a)"
                line-number
                column-number
                tok-value
                tok-name))

      (define stx
        (datum->syntax #f
                       tok-value
                       (list 'llm-md
                             line-number
                             column-number
                             (position-offset start-pos)
                             (- (position-offset end-pos) (position-offset start-pos)))))

      (raise (make-exn:fail:llm-md error-msg
                                   (current-continuation-marks)
                                   (list stx)
                                   tok-value
                                   start-pos
                                   end-pos))))
   ;; Grammar rules.
   (grammar
    (user-message-content [(content-items) $1])
    (content-items [() '()] [(content-item content-items) (cons $1 $2)])
    ;; Structured syntax - order matters for precedence
    (content-item [(comment) $1]
                  [(link) $1]
                  [(image) $1]
                  [(llm-md-command) $1]
                  [(ESCAPED-TEXT escaped-content ESCAPED-TEXT) (escaped-text $2)]
                  ;; Simple text content
                  [(TEXT) (text-content $1)]
                  [(PATH) (text-content $1)]
                  [(STRING-DELIMITER TEXT STRING-DELIMITER) (string-text $2)]
                   [(STRING-DELIMITER STRING-DELIMITER) (string-text "")]
                  [(NEWLINE) (newline-content)]
                  [(URI) (text-content $1)]
                  [(VARIABLE-NAME) (text-content (string-append "@" $1))]
                  ;; Fallback for special tokens using a separate non-terminal
                  [(token-text) $1])
    (token-text [(LEFT-PAREN) (token->text-content 'LEFT-PAREN)]
    [(RIGHT-PAREN) (token->text-content 'RIGHT-PAREN)]
                 [(LEFT-BRACE) (token->text-content 'LEFT-BRACE)]
                 [(RIGHT-BRACE) (token->text-content 'RIGHT-BRACE)]
                [(COLON) (token->text-content 'COLON)]
                [(EQUALS) (token->text-content 'EQUALS)]
                [(MESSAGE-DELIMITER) (token->text-content 'MESSAGE-DELIMITER)]
                [(FAN-OUT) (token->text-content 'FAN-OUT)]
                [(FAN-IN) (token->text-content 'FAN-IN)]
                [(SEQUENTIAL-FLOW) (token->text-content 'SEQUENTIAL-FLOW)]
                [(AGENT-LOOP) (token->text-content 'AGENT-LOOP)]
                [(EVAL-KEYWORD) (token->text-content 'EVAL-KEYWORD)]
                [(COMMAND-END) (token->text-content 'COMMAND-END)]
                [(FORCE-MODIFIER) (token->text-content 'FORCE-MODIFIER)]
                [(PENDING-RESPONSE) (token->text-content 'PENDING-RESPONSE)]
                [(TERMINATOR) (token->text-content 'TERMINATOR)]
                [(DOLLAR) (token->text-content 'DOLLAR)])
    (escaped-content [(escaped-lines) (string-join $1 "\n")])
    (escaped-lines [(escaped-line) (list $1)]
                   [(escaped-lines NEWLINE escaped-line) (append $1 (list $3))])
    (escaped-line [(escaped-tokens) (string-join $1 "")])
    (escaped-tokens [(escaped-text-token) (list $1)]
                    [(escaped-tokens escaped-text-token) (append $1 (list $2))])
    (value [(TEXT) $1] [(STRING-DELIMITER TEXT STRING-DELIMITER) $2] [(STRING-DELIMITER STRING-DELIMITER) ""] [(VARIABLE-NAME) $1])
    (link [(LINK-START TEXT LINK-END URI RIGHT-PAREN)
           (link $2
                 $4
                 #f)]
          [(LINK-START TEXT LINK-END URI TEXT RIGHT-PAREN)
           (link $2
                 $4
                 $5)]
          [(LINK-START TEXT LINK-END URI STRING-DELIMITER TEXT STRING-DELIMITER RIGHT-PAREN)
           (link $2
                 $4
                 $6)]
          [(LINK-START LINK-END URI RIGHT-PAREN)
           (link ""
                 $3
                 #f)])
    (image
     [(IMAGE-START TEXT LINK-END image-source RIGHT-PAREN) (image $2 $4 #f)]
     [(IMAGE-START TEXT LINK-END image-source TEXT RIGHT-PAREN) (image $2 $4 $5)]
     [(IMAGE-START TEXT LINK-END image-source STRING-DELIMITER TEXT STRING-DELIMITER RIGHT-PAREN)
      (image $2 $4 $6)]
     [(IMAGE-START LINK-END image-source RIGHT-PAREN) (image "" $3 #f)])
    (image-source [(URI) $1] [(PATH) $1] [(VARIABLE-NAME) (variable $1)] [(llm-md-command) $1])
    (llm-md-command [(COMMAND-START force-modifier? command-content COMMAND-END)
                     (llm-md-command $2 $3)])
    (force-modifier? [(FORCE-MODIFIER) #t] [() #f])
    (control-statement [(RETURN-KEYWORD expression) (return-statement $2)]
                       [(BREAK-KEYWORD) (break-statement)]
                       [(CONTINUE-KEYWORD) (continue-statement)]
                       [(INPUT-KEYWORD) (input-statement)])
    (command-content [(control-statement) $1]
                     [(assignment) $1]
                     [(variable-operation) $1]
                     [(shell-command) $1]
                     [(eval-command) $1]
                     [(PENDING-RESPONSE) (pending-response)]
                     [(comment) $1]
                     [(VARIABLE-NAME) (variable $1)]
                     [(TEXT) (text-content $1)])
    (assignment [(VARIABLE-NAME EQUALS expression) (assignment (variable $1) '= $3)]
                 [(VARIABLE-NAME EQUALS LEFT-PAREN remaining-text) (assignment (variable $1) '= (text-content (string-append "(" $4)))]
                 [(VARIABLE-NAME EQUALS LEFT-PAREN TEXT RIGHT-PAREN) (assignment (variable $1) '= (text-content (string-append "(" $4 ")")))]
                 [(VARIABLE-NAME EQUALS NEWLINE remaining-text) (assignment (variable $1) '= (text-content $4))])
    (variable-operation [(VARIABLE-NAME expression) (variable-operation $1 $2)])
    (eval-command [(EVAL-KEYWORD expression) (eval-command $2)]
                   [(EVAL-KEYWORD VARIABLE-NAME EQUALS tool-call) (eval-command (assignment (variable $2) '= $4))]
                   [(EVAL-KEYWORD VARIABLE-NAME EQUALS expression) (eval-command (assignment (variable $2) '= $4))])
    (tool-call [(TEXT DOLLAR remaining-text) (parse-tool-or-shell $1 $3)]
    [(TEXT DOLLAR) (parse-tool-or-shell $1 "")])
    (expression [(PENDING-RESPONSE) (pending-response)]
    [(TEXT) (text-content $1)]
    [(STRING-DELIMITER TEXT STRING-DELIMITER) (string-text $2)]
    [(STRING-DELIMITER STRING-DELIMITER) (string-text "")]
                 [(VARIABLE-NAME) (variable $1)]
                 [(llm-md-command) $1]
                 [(tool-call) $1])
    (shell-command [(DOLLAR remaining-text) (shell-command #f $2)]
                   [(DOLLAR) (shell-command #f "")]
                   [(VARIABLE-NAME DOLLAR remaining-text) (parse-session-or-shell $1 $3)]
                   [(VARIABLE-NAME DOLLAR) (parse-session-or-shell $1 "")]
                   [(VARIABLE-NAME TEXT DOLLAR remaining-text)
                    (parse-session-or-shell (string-append "@" $1 $2) $4)]
                   [(VARIABLE-NAME TEXT DOLLAR) (parse-session-or-shell (string-append "@" $1 $2) "")]
                   [(TEXT DOLLAR remaining-text) (parse-tool-or-shell $1 $3)]
                   [(TEXT DOLLAR) (parse-tool-or-shell $1 "")])
    (remaining-text [(escaped-text-token) $1]
    [(remaining-text escaped-text-token) (string-append $1 $2)])
    (escaped-text-token [(TEXT) $1]
                        [(NEWLINE) "\n"]
                        ;; Within escaped text, treat all tokens as literal text
                        [(PATH) (format "~a" $1)]
                        [(URI) (format "~a" $1)]
                        [(VARIABLE-NAME) (format "@~a" $1)]
                        [(EQUALS) "="]
                        [(STRING-DELIMITER) "\""]
                        [(LEFT-PAREN) "("]
                        [(RIGHT-PAREN) ")"]
                        [(LEFT-BRACE) "{"]
                        [(RIGHT-BRACE) "}"]
                        [(LINK-START) "["]
                        [(LINK-END) "]("]
                        [(IMAGE-START) "!["]
                        [(COLON) ":"]
                        [(INPUT-KEYWORD) "@input"]
                        [(RETURN-KEYWORD) "@return"]
                        [(BREAK-KEYWORD) "@break"]
                        [(CONTINUE-KEYWORD) "@continue"]
                        [(EVAL-KEYWORD) "eval!"]
                        [(MESSAGE-DELIMITER) "###"]
                        [(SEQUENTIAL-FLOW) ">>>"]
                        [(FAN-OUT) ">>="]
                        [(FAN-IN) "=>>"]
                        [(AGENT-LOOP) "!>>"]
                        [(COMMAND-START) "{{"]
                        [(FORCE-MODIFIER) "!!"]
                        [(PENDING-RESPONSE) "??"]
                        [(COMMENT-START) ";;"]
                        [(TERMINATOR) "_"]
                        [(DOLLAR) "$"])
    (comment [(COMMENT-START TEXT) (comment $2)] [(COMMENT-START) (comment "")]))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Enhanced Tool Command Parsing Helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{parse-enhanced-tool-command}
;; @description{Parse enhanced tool commands with assignment}
;; @param[left-text]{string?} Left side text (may be assignment)
;; @param[tool-text]{string?} Tool specification text
;; @param[args-text]{string?} Arguments text
;; @returns{(or/c tool-command? pipe-expression? variable-reference?)} Parsed command
(define (parse-enhanced-tool-command left-text tool-text args-text)
  ;; Check for scoped assignment: "global var" = @tool:op
  (define scoped-match
    (regexp-match #rx"^(global|session|agent|local)\\s+([a-zA-Z][a-zA-Z0-9_.-]*)$" left-text))
  ;; Check for simple assignment: "var" = @tool:op
  (define simple-match (regexp-match #rx"^([a-zA-Z][a-zA-Z0-9_.-]*)$" left-text))

  (cond
    [scoped-match
     (let ([scope (string->symbol (second scoped-match))]
           [var-name (third scoped-match)])
       (define cmd (parse-single-enhanced-tool-command tool-text args-text))
       (set-tool-command-assignment! cmd var-name scope))]
    [simple-match
     (let ([var-name (second simple-match)])
       (define cmd (parse-single-enhanced-tool-command tool-text args-text))
       (set-tool-command-assignment! cmd var-name 'local))]
    [else (error 'parse-enhanced-tool-command "Invalid assignment syntax: ~a" left-text)]))

;; @function{parse-tool-or-pipe}
;; @description{Parse tool command or pipe expression}
;; @param[tool-text]{string?} Tool specification or pipe expression
;; @param[args-text]{string?} Arguments text
;; @returns{(or/c tool-command? pipe-expression? variable-reference?)} Parsed command
(define (parse-tool-or-pipe tool-text args-text)
  (cond
    ;; Check for variable reference: @{variable}
    [(regexp-match #rx"^@\\{([a-zA-Z][a-zA-Z0-9_.-]+)\\}$" tool-text)
     =>
     (lambda (match) (variable-reference (second match) 'local))]

    ;; Check for pipe expression: contains |> or ||>
    [(or (string-contains? tool-text "|>") (string-contains? tool-text "||>"))
     (parse-pipe-expression-text (string-append tool-text " " args-text))]

    ;; Regular tool command
    [else (parse-single-enhanced-tool-command tool-text args-text)]))

;; @function{parse-single-enhanced-tool-command}
;; @description{Parse a single tool command with enhanced features}
;; @param[tool-text]{string?} Tool specification text
;; @param[args-text]{string?} Arguments text
;; @returns{tool-command?} Parsed tool command
(define (parse-single-enhanced-tool-command tool-text args-text)
  ;; Check for versioned tool: @tool:operation@1.2.3
  (define versioned-match
    (regexp-match
     #rx"^@([a-zA-Z][a-zA-Z0-9_-]*):([a-zA-Z][a-zA-Z0-9_-]*)@([0-9]+\\.[0-9]+\\.[0-9]+(?:-[a-zA-Z0-9-]+)?)$"
     tool-text))
  ;; Check for regular tool: @tool:operation
  (define tool-match
    (regexp-match #rx"^@([a-zA-Z][a-zA-Z0-9_-]*):([a-zA-Z][a-zA-Z0-9_-]*)$" tool-text))

  (cond
    [versioned-match
     (let ([tool-name (second versioned-match)]
           [operation (third versioned-match)]
           [version (fourth versioned-match)])
       (define parsed-args (parse-enhanced-args args-text))
       (tool-command tool-name
                     operation
                     (first parsed-args)
                     (hash-set (second parsed-args) 'version version)
                     #f
                     #f
                     #f))]
    [tool-match
     (let ([tool-name (second tool-match)]
           [operation (third tool-match)])
       (define parsed-args (parse-enhanced-args args-text))
       (tool-command tool-name operation (first parsed-args) (second parsed-args) #f #f #f))]
    [else (error 'parse-single-enhanced-tool-command "Invalid tool specification: ~a" tool-text)]))

;; @function{parse-enhanced-args}
;; @description{Parse arguments with enhanced variable substitution}
;; @param[args-text]{string?} Arguments text string
;; @returns{(list list? hash?)} List containing args and flags
(define (parse-enhanced-args args-text)
  (if (string=? args-text "")
      (list '() (hash))
      (let ([tokens (string-split args-text)]) (separate-enhanced-args-and-flags tokens))))

;; @function{separate-enhanced-args-and-flags}
;; @description{Separate arguments and flags with variable substitution support}
;; @param[tokens]{list?} List of token strings
;; @returns{(list list? hash?)} List containing args and flags
(define (separate-enhanced-args-and-flags tokens)
  (define args '())
  (define flags (make-hash))

  (for ([token tokens])
    (cond
      [(string-starts-with? token "--")
       (define flag-match (regexp-match #rx"^--([^=]+)(?:=(.+))?$" token))
       (if flag-match
           (let ([key (string->symbol (second flag-match))]
                 [value (or (third flag-match) #t)])
             ;; Process variable substitution in flag values
             (define processed-value
               (if (string? value)
                   (process-variable-substitution value)
                   value))
             (hash-set! flags key processed-value))
           (hash-set! flags 'unknown token))]
      [else
       ;; Process variable substitution in arguments
       (define processed-arg (process-variable-substitution token))
       (set! args (append args (list processed-arg)))]))

  (list args flags))

;; @function{process-variable-substitution}
;; @description{Process @{variable} substitution markers}
;; @param[text]{string?} Text that may contain variable substitutions
;; @returns{string?} Text with substitution markers
(define (process-variable-substitution text)
  ;; Mark @{variable} patterns for later substitution by the interpreter
  (regexp-replace* #rx"@\\{([a-zA-Z][a-zA-Z0-9_.-]+)\\}" text "VAR_SUBST:\\1"))

;; @function{parse-pipe-expression-text}
;; @description{Parse pipe expression from text}
;; @param[pipe-text]{string?} Full pipe expression text
;; @returns{pipe-expression?} Parsed pipe expression
(define (parse-pipe-expression-text pipe-text)
  ;; Split on pipe operators, preserving operator type
  (define pipe-parts (split-pipe-expression pipe-text))
  (define commands (map parse-pipe-part pipe-parts))
  (pipe-expression commands #f #f))

;; @function{split-pipe-expression}
;; @description{Split pipe expression text into components}
;; @param[text]{string?} Pipe expression text
;; @returns{list?} List of pipe components
(define (split-pipe-expression text)
  ;; For now, simple split on |> (can be enhanced for ||> later)
  (string-split text "|>"))

;; @function{parse-pipe-part}
;; @description{Parse individual part of pipe expression}
;; @param[part-text]{string?} Individual pipe part text
;; @returns{tool-command?} Parsed tool command
(define (parse-pipe-part part-text)
  (define trimmed (string-trim part-text))
  ;; Split on $ to separate tool from args
  (define dollar-match (regexp-match-positions #rx"\\$" trimmed))
  (if dollar-match
      (let* ([dollar-pos (caar dollar-match)]
             [tool-part (string-trim (substring trimmed 0 dollar-pos))]
             [args-part (string-trim (substring trimmed (+ dollar-pos 1)))])
        (parse-single-enhanced-tool-command tool-part args-part))
      (parse-single-enhanced-tool-command trimmed "")))

;; @function{set-tool-command-assignment!}
;; @description{Set assignment information on a tool command}
;; @param[cmd]{tool-command?} Tool command to modify
;; @param[var-name]{string?} Variable name
;; @param[scope]{symbol?} Variable scope
;; @returns{tool-command?} Modified tool command
(define (set-tool-command-assignment! cmd var-name scope)
  (tool-command (tool-command-tool-name cmd)
                (tool-command-operation cmd)
                (tool-command-arguments cmd)
                (tool-command-flags cmd)
                var-name
                scope
                (tool-command-pipe-input-type cmd)))

;; Helper function to check if string contains substring
(define (string-contains? str substr)
  (and (regexp-match (regexp-quote substr) str) #t))

;; @function{is-tool-command?}
;; @description{Check if text looks like a tool command}
;; @param[text]{string?} Text to check
;; @returns{boolean?} True if it matches tool command pattern
(define (is-tool-command? text)
  (regexp-match #rx"^@[a-zA-Z][a-zA-Z0-9_-]*:[a-zA-Z][a-zA-Z0-9_-]*(?:@[0-9]+\\.[0-9]+\\.[0-9]+)?$"
                text))

;; @function{is-variable-name?}
;; @description{Check if text looks like a variable name}
;; @param[text]{string?} Text to check
;; @returns{boolean?} True if it matches variable name pattern
(define (is-variable-name? text)
  (regexp-match #rx"^[a-zA-Z][a-zA-Z0-9_.-]*$" text))

;; @function{parse-enhanced-tool-or-shell}
;; @description{Parse enhanced tool command or fall back to shell parsing}
;; @param[text]{string?} The command text
;; @param[args-text]{string?} Arguments text
;; @returns{(or/c tool-command? pipe-expression? variable-reference? shell-command?)} Parsed command
(define (parse-enhanced-tool-or-shell text args-text)
  (cond
    ;; Check for tool assignment: "var = @tool:op"
    [(regexp-match
      #rx"^([a-zA-Z][a-zA-Z0-9_.-]*)\\s*=\\s*(@[a-zA-Z][a-zA-Z0-9_-]*:[a-zA-Z][a-zA-Z0-9_-]*(?:@[0-9]+\\.[0-9]+\\.[0-9]+)?)$"
      text)
     =>
     (lambda (match)
       (define var-name (second match))
       (define tool-text (third match))
       (define cmd (parse-single-enhanced-tool-command tool-text args-text))
       (set-tool-command-assignment! cmd var-name 'local))]

    ;; Check for scoped assignment: "scope var = @tool:op"
    [(regexp-match
      #rx"^(global|session|agent|local)\\s+([a-zA-Z][a-zA-Z0-9_.-]*)\\s*=\\s*(@[a-zA-Z][a-zA-Z0-9_-]*:[a-zA-Z][a-zA-Z0-9_-]*(?:@[0-9]+\\.[0-9]+\\.[0-9]+)?)$"
      text)
     =>
     (lambda (match)
       (define scope (string->symbol (second match)))
       (define var-name (third match))
       (define tool-text (fourth match))
       (define cmd (parse-single-enhanced-tool-command tool-text args-text))
       (set-tool-command-assignment! cmd var-name scope))]

    ;; Check for tool command or pipe
    [(is-tool-command? text) (parse-tool-or-pipe text args-text)]

    ;; Fall back to shell command
    [else (shell-command #f (string-append text " " args-text))]))

;; @function{parse-tool-command-from-tokens}
;; @description{Parse a tool command from lexer tokens}
;; @param[tool-call-token]{string?} The TOOL-CALL token content
;; @param[args]{list?} List of argument tokens
;; @returns{tool-command?} Parsed tool command
(define (parse-tool-command-from-tokens tool-call-token args)
  (define match
    (regexp-match #rx"^@([a-zA-Z][a-zA-Z0-9_-]*):([a-zA-Z][a-zA-Z0-9_-]*)$" tool-call-token))
  (if match
      (let ([tool-name (second match)]
            [operation (third match)])
        (define parsed-args (separate-args-and-flags args))
        (tool-command tool-name operation (first parsed-args) (second parsed-args) #f #f #f))
      (error 'parse-tool-command-from-tokens "Invalid tool call: ~a" tool-call-token)))

;; @function{parse-versioned-tool-command-from-tokens}
;; @description{Parse a versioned tool command from lexer tokens}
;; @param[versioned-tool-token]{string?} The VERSIONED-TOOL-CALL token content
;; @param[args]{list?} List of argument tokens
;; @returns{tool-command?} Parsed versioned tool command
(define (parse-versioned-tool-command-from-tokens versioned-tool-token args)
  (define match
    (regexp-match
     #rx"^@([a-zA-Z][a-zA-Z0-9_-]*):([a-zA-Z][a-zA-Z0-9_-]*)@([0-9]+\\.[0-9]+\\.[0-9]+(?:-[a-zA-Z0-9-]+)?)$"
     versioned-tool-token))
  (if match
      (let ([tool-name (second match)]
            [operation (third match)]
            [version (fourth match)])
        (define parsed-args (separate-args-and-flags args))
        (tool-command tool-name
                      operation
                      (first parsed-args)
                      (hash-set (second parsed-args) 'version version)
                      #f
                      #f
                      #f))
      (error 'parse-versioned-tool-command-from-tokens
             "Invalid versioned tool call: ~a"
             versioned-tool-token)))

;; @function{parse-simple-assignment-from-tokens}
;; @description{Parse simple variable assignment from tokens}
;; @param[assignment-token]{string?} The SIMPLE-ASSIGNMENT token
;; @param[tool-call-token]{string?} The TOOL-CALL token
;; @param[args]{list?} List of argument tokens
;; @returns{tool-command?} Tool command with assignment
(define (parse-simple-assignment-from-tokens assignment-token tool-call-token args)
  (define assign-match (regexp-match #rx"^([a-zA-Z][a-zA-Z0-9_.-]*)\\s*=\\s*@$" assignment-token))
  (define tool-match
    (regexp-match #rx"^@([a-zA-Z][a-zA-Z0-9_-]*):([a-zA-Z][a-zA-Z0-9_-]*)$" tool-call-token))
  (if (and assign-match tool-match)
      (let ([var-name (second assign-match)]
            [tool-name (second tool-match)]
            [operation (third tool-match)])
        (define parsed-args (separate-args-and-flags args))
        (tool-command tool-name
                      operation
                      (first parsed-args)
                      (second parsed-args)
                      var-name
                      'local
                      #f))
      (error 'parse-simple-assignment-from-tokens
             "Invalid assignment: ~a ~a"
             assignment-token
             tool-call-token)))

;; @function{parse-scoped-assignment-from-tokens}
;; @description{Parse scoped variable assignment from tokens}
;; @param[scoped-assignment-token]{string?} The SCOPED-ASSIGNMENT token
;; @param[tool-call-token]{string?} The TOOL-CALL token
;; @param[args]{list?} List of argument tokens
;; @returns{tool-command?} Tool command with scoped assignment
(define (parse-scoped-assignment-from-tokens scoped-assignment-token tool-call-token args)
  (define assign-match
    (regexp-match #rx"^(global|session|agent|local)\\s+([a-zA-Z][a-zA-Z0-9_.-]*)\\s*=\\s*@$"
                  scoped-assignment-token))
  (define tool-match
    (regexp-match #rx"^@([a-zA-Z][a-zA-Z0-9_-]*):([a-zA-Z][a-zA-Z0-9_-]*)$" tool-call-token))
  (if (and assign-match tool-match)
      (let ([scope (string->symbol (second assign-match))]
            [var-name (third assign-match)]
            [tool-name (second tool-match)]
            [operation (third tool-match)])
        (define parsed-args (separate-args-and-flags args))
        (tool-command tool-name operation (first parsed-args) (second parsed-args) var-name scope #f))
      (error 'parse-scoped-assignment-from-tokens
             "Invalid scoped assignment: ~a ~a"
             scoped-assignment-token
             tool-call-token)))

;; @function{parse-variable-reference-from-token}
;; @description{Parse variable reference from token}
;; @param[var-subst-token]{string?} The VAR-SUBSTITUTION token
;; @returns{variable-reference?} Parsed variable reference
(define (parse-variable-reference-from-token var-subst-token)
  (define match (regexp-match #rx"^@\\{([a-zA-Z][a-zA-Z0-9_.-]+)\\}$" var-subst-token))
  (if match
      (variable-reference (second match) 'local)
      (error 'parse-variable-reference-from-token "Invalid variable reference: ~a" var-subst-token)))

;; @function{parse-pipe-expression-from-tokens}
;; @description{Parse pipe expression from tokens}
;; @param[left-cmd]{tool-command?} Left side tool command
;; @param[pipe-op]{symbol?} Pipe operator type (regular or soft)
;; @param[right-cmd]{tool-command?} Right side tool command
;; @returns{pipe-expression?} Parsed pipe expression
(define (parse-pipe-expression-from-tokens left-cmd pipe-op right-cmd)
  (pipe-expression (list left-cmd right-cmd) #f #f))

;; @function{parse-extended-pipe-expression}
;; @description{Parse extended pipe expression (chaining)}{pipe-expr}{pipe-expression?} Existing pipe expression
;; @param[pipe-op]{symbol?} Pipe operator type
;; @param[right-cmd]{tool-command?} Right side tool command to add
;; @returns{pipe-expression?} Extended pipe expression
(define (parse-extended-pipe-expression pipe-expr pipe-op right-cmd)
  (define existing-commands (pipe-expression-commands pipe-expr))
  (pipe-expression (append existing-commands (list right-cmd)) #f #f))

;; @function{separate-args-and-flags}
;; @description{Separate arguments and flags from token list}
;; @param[tokens]{list?} List of argument/flag tokens
;; @returns{(list list? hash?)} List containing args list and flags hash
(define (separate-args-and-flags tokens)
  (define args '())
  (define flags (make-hash))

  (for ([token tokens])
    (cond
      [(string-starts-with? token "--")
       (define flag-match (regexp-match #rx"^--([^=]+)(?:=(.+))?$" token))
       (if flag-match
           (let ([key (string->symbol (second flag-match))]
                 [value (or (third flag-match) #t)])
             (hash-set! flags key value))
           (hash-set! flags 'unknown token))]
      [else (set! args (append args (list token)))]))

  (list args flags))

;; Helper functions for versioned assignments (similar patterns)
(define (parse-simple-assignment-versioned-from-tokens assignment-token versioned-tool-token args)
  (define assign-match (regexp-match #rx"^([a-zA-Z][a-zA-Z0-9_.-]*)\\s*=\\s*@$" assignment-token))
  (define tool-match
    (regexp-match
     #rx"^@([a-zA-Z][a-zA-Z0-9_-]*):([a-zA-Z][a-zA-Z0-9_-]*)@([0-9]+\\.[0-9]+\\.[0-9]+(?:-[a-zA-Z0-9-]+)?)$"
     versioned-tool-token))
  (if (and assign-match tool-match)
      (let ([var-name (second assign-match)]
            [tool-name (second tool-match)]
            [operation (third tool-match)]
            [version (fourth tool-match)])
        (define parsed-args (separate-args-and-flags args))
        (tool-command tool-name
                      operation
                      (first parsed-args)
                      (hash-set (second parsed-args) 'version version)
                      var-name
                      'local
                      #f))
      (error 'parse-simple-assignment-versioned-from-tokens
             "Invalid versioned assignment: ~a ~a"
             assignment-token
             versioned-tool-token)))

(define (parse-scoped-assignment-versioned-from-tokens scoped-assignment-token
                                                       versioned-tool-token
                                                       args)
  (define assign-match
    (regexp-match #rx"^(global|session|agent|local)\\s+([a-zA-Z][a-zA-Z0-9_.-]*)\\s*=\\s*@$"
                  scoped-assignment-token))
  (define tool-match
    (regexp-match
     #rx"^@([a-zA-Z][a-zA-Z0-9_-]*):([a-zA-Z][a-zA-Z0-9_-]*)@([0-9]+\\.[0-9]+\\.[0-9]+(?:-[a-zA-Z0-9-]+)?)$"
     versioned-tool-token))
  (if (and assign-match tool-match)
      (let ([scope (string->symbol (second assign-match))]
            [var-name (third assign-match)]
            [tool-name (second tool-match)]
            [operation (third tool-match)]
            [version (fourth tool-match)])
        (define parsed-args (separate-args-and-flags args))
        (tool-command tool-name
                      operation
                      (first parsed-args)
                      (hash-set (second parsed-args) 'version version)
                      var-name
                      scope
                      #f))
      (error 'parse-scoped-assignment-versioned-from-tokens
             "Invalid scoped versioned assignment: ~a ~a"
             scoped-assignment-token
             versioned-tool-token)))

;; Helper function for string prefix checking
(define (string-starts-with? str prefix)
  (and (>= (string-length str) (string-length prefix))
       (string=? (substring str 0 (string-length prefix)) prefix)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Patch Parser
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Patch parsing regexes (copied from tools/patch.rkt)
(define PATCH-HEADER-REGEX #px"##### (Update|Create|Delete): ([^\n]+)")
(define PATCH-CODE-BLOCK-REGEX #px"```+[^\n]*\n([\\s\\S]*?)\n```+")
(define PATCH-ID-REGEX #px"<!-- patch-id: ([a-zA-Z0-9-]+) -->")

;; Parse patches from an LLM-MD file by taking the last message and extracting patches
;; @param input-port The input port containing LLM-MD content
;; @returns (list hash?) List of parsed patch hashes
(define (parse-patches-from-file input-port [conversation-file #f])
  (log-debug "Starting parse-patches-from-file")
  
  ;; Split input into messages using existing message splitter
  (define messages (split-into-messages input-port))
  (log-debug "Split into ~a messages for patch parsing" (length messages))
  
  ;; Take the last message (most recent assistant response)
  (if (null? messages)
      (begin
        (log-warning "No messages found for patch parsing")
        '())
      (let ([last-message (last messages)])
        (define content (cdr last-message))
        (log-debug "Extracting patches from last message (length: ~a chars)" (string-length content))
        
        ;; Extract patches from the message content
        (extract-patches-from-content content conversation-file))))

;; Extract patches from message content
;; @param content The message content to parse for patches
;; @param conversation-file Optional conversation file path for patch ID generation
;; @returns (list hash?) List of parsed patch hashes
(define (extract-patches-from-content content [conversation-file #f])
  (log-debug "Extracting patches from content")
  
  ;; Find all patch headers in the content
  (define patch-positions 
    (regexp-match-positions* PATCH-HEADER-REGEX content))
  
  (log-debug "Found ~a patch headers" (length patch-positions))
  
  (if (null? patch-positions)
      '() ; No patches found
      
      ;; Extract each patch section
      (for/list ([pos (in-list patch-positions)]
                 [patch-index (in-naturals 1)])
        (define header-start-pos (car pos))
        (define end-pos (if (< patch-index (length patch-positions))
                           (car (list-ref patch-positions patch-index))
                           (string-length content)))
        
        ;; Look backwards from header to find patch ID comment or previous patch end
        (define search-start (if (= patch-index 1)
                                0  ; First patch - search from beginning
                                (car (list-ref patch-positions (- patch-index 2)))))  ; Start from end of previous patch
        
        ;; Find patch ID comment before this header, if any
        (define patch-id-match 
          (regexp-match-positions PATCH-ID-REGEX content search-start header-start-pos))
        
        (define start-pos (if patch-id-match 
                             (car (first patch-id-match))  ; Include patch ID comment
                             header-start-pos))             ; Just start from header
        
        (define patch-text (substring content start-pos end-pos))
        (log-debug "Parsing patch ~a: ~a chars (from ~a to ~a)" patch-index (string-length patch-text) start-pos end-pos)
        
        (parse-single-patch patch-text patch-index conversation-file))))

;; Parse a single patch from its text content
;; @param patch-text The patch text content
;; @param patch-index The index of this patch
;; @param conversation-file Optional conversation file path
;; @returns hash? Parsed patch hash
(define (parse-single-patch patch-text patch-index [conversation-file #f])
  (log-debug "Parsing single patch ~a" patch-index)
  
  ;; Extract existing patch ID if present
  (define existing-id (extract-patch-id patch-text))
  (log-debug "Extracted existing ID: ~a" existing-id)
  
  ;; Generate patch ID
  (define patch-id (or existing-id
                       (if conversation-file
                           (generate-patch-id conversation-file patch-index)
                           (format "patch-~a" patch-index))))
  
  ;; Extract header information
  (define header-match (regexp-match PATCH-HEADER-REGEX patch-text))
  (define patch-type (if header-match (second header-match) #f))
  (define filepath (if header-match (string-trim (third header-match)) #f))
  
  ;; Extract patch contents
  (define contents (extract-patch-contents patch-text header-match))
  
  (log-debug "Parsed patch ~a: type=~a, filepath=~a" patch-index patch-type filepath)
  
  (hash 'id patch-id
        'type patch-type  
        'filepath filepath
        'contents contents
        'existing-id? (not (not existing-id))))

;; Extract patch contents from text
;; @param patch-text The full patch text
;; @param header-match The regex match result for the header
;; @returns string? The extracted patch contents
(define (extract-patch-contents patch-text header-match)
  ;; First try to find a code block
  (define code-match (regexp-match PATCH-CODE-BLOCK-REGEX patch-text))
  
  (if code-match
      ;; Found code block - extract contents and fix spacing
      (fix-patch-spacing-issues (second code-match))
      
      ;; No code block - extract everything after header
      (let ([after-header (if header-match
                              (cadr (regexp-split (regexp-quote (first header-match)) patch-text))
                              patch-text)])
        (define cleaned (string-trim after-header))
        
        ;; Handle special cases and language identifiers
        (cond
          [(string=? cleaned "```\n```") ""]  ; Empty code block
          [(string-prefix? cleaned "markdown\n")
           (string-trim (substring cleaned 9))]
          [(string-prefix? cleaned "diff\n") 
           (substring cleaned 5)]
          [(regexp-match #px"^[a-zA-Z][a-zA-Z0-9]*\n" cleaned)
           ;; Generic language identifier
           (let ([lang-match (regexp-match #px"^([a-zA-Z][a-zA-Z0-9]*)\n" cleaned)])
             (if lang-match
                 (string-trim (substring cleaned (+ (string-length (second lang-match)) 1)))
                 cleaned))]
          [else cleaned]))))

;; Extract existing patch ID from patch text
;; @param patch-text The patch text to search
;; @returns (or/c string? #f) The patch ID if found
(define (extract-patch-id patch-text)
  (define id-match (regexp-match PATCH-ID-REGEX patch-text))
  (if id-match (second id-match) #f))

;; Generate a patch ID based on conversation file and index
;; @param conversation-file The conversation file path
;; @param patch-index The patch index  
;; @returns string? Generated patch ID
(define (generate-patch-id conversation-file patch-index)
  (define filename (path->string (file-name-from-path conversation-file)))
  (define base-name (path->string (path-replace-extension filename "")))
  (format "~a-patch-~a" base-name patch-index))

;; Fix spacing issues in patch contents (simplified version)
;; @param contents The patch contents to fix
;; @returns string? Fixed patch contents
(define (fix-patch-spacing-issues contents)
  ;; For now, just return as-is. Could add more sophisticated spacing fixes later
  contents)

;; Helper function to check if string has prefix
(define (string-prefix? str prefix)
  (and (>= (string-length str) (string-length prefix))
       (string=? (substring str 0 (string-length prefix)) prefix)))

;; @function{contains-pipe-operator?}
;; @description{Check if text contains pipe operators}
;; @param[text]{string?} The text to check
;; @returns{boolean?} True if contains pipe operators
(define (contains-pipe-operator? text)
  (or (string-contains? text "|>") (string-contains? text "||>")))

;; @function{parse-pipe-expression}
;; @description{Parse a pipe expression from text}
;; @param[text]{string?} The text containing pipe operators
;; @returns{pipe-expression?} Parsed pipe expression
(define (parse-pipe-expression text)
  (define pipe-parts (split-on-pipe-operators text))
  (define commands (map parse-single-tool-command pipe-parts))
  (pipe-expression commands #f #f))

;; @function{split-on-pipe-operators}
;; @description{Split text on pipe operators, preserving operator type}
;; @param[text]{string?} The text to split
;; @returns{list?} List of command text parts
(define (split-on-pipe-operators text)
  ;; Simple split for now - can be enhanced later
  (define parts (regexp-split #rx"\\s*\\|\\|?>\\s*" text))
  (filter (lambda (p) (not (string=? p ""))) parts))

;; @function{parse-scoped-assignment}
;; @description{Parse scoped variable assignment like 'global var = @tool:op $ args'}
;; @param[text]{string?} The text to parse
;; @returns{(or/c tool-command? pipe-expression? #f)} Parsed command with variable assignment or #f if not an assignment
(define (parse-scoped-assignment text)
  (define assignment-match
    (regexp-match #rx"^(global|session|agent|local)\\s+([a-zA-Z][a-zA-Z0-9_.-]+)\\s*=\\s*(.+)$" text))
  (if assignment-match
      (let ([scope (string->symbol (second assignment-match))]
            [var-name (third assignment-match)]
            [command-text (fourth assignment-match)])
        ;; Parse the command part and add variable assignment info
        (define cmd
          (if (contains-pipe-operator? command-text)
              (parse-pipe-expression command-text)
              (parse-single-tool-command command-text)))
        ;; Update the command with variable assignment info
        (cond
          [(tool-command? cmd)
           (tool-command (tool-command-tool-name cmd)
                         (tool-command-operation cmd)
                         (tool-command-arguments cmd)
                         (tool-command-flags cmd)
                         var-name
                         scope
                         (tool-command-pipe-input-type cmd))]
          [(pipe-expression? cmd) (pipe-expression (pipe-expression-commands cmd) var-name scope)]
          [else cmd]))
      #f))

;; @function{parse-simple-assignment}
;; @description{Parse simple variable assignment like 'var = @tool:op $ args'}
;; @param[text]{string?} The text to parse
;; @returns{(or/c tool-command? pipe-expression? #f)} Parsed command with variable assignment or #f if not an assignment
(define (parse-simple-assignment text)
  (define assignment-match (regexp-match #rx"^([a-zA-Z][a-zA-Z0-9_.-]+)\\s*=\\s*(.+)$" text))
  (if assignment-match
      (let ([var-name (second assignment-match)]
            [command-text (third assignment-match)])
        ;; Parse the command part and add variable assignment info
        (define cmd
          (if (contains-pipe-operator? command-text)
              (parse-pipe-expression command-text)
              (parse-single-tool-command command-text)))
        ;; Update the command with variable assignment info (default to local scope)
        (cond
          [(tool-command? cmd)
           (tool-command (tool-command-tool-name cmd)
                         (tool-command-operation cmd)
                         (tool-command-arguments cmd)
                         (tool-command-flags cmd)
                         var-name
                         'local
                         (tool-command-pipe-input-type cmd))]
          [(pipe-expression? cmd) (pipe-expression (pipe-expression-commands cmd) var-name 'local)]
          [else cmd]))
      #f))

;; @function{parse-single-tool-command}
;; @description{Parse a single tool command from text}
;; @param[text]{string?} The tool command text
;; @returns{tool-command?} Parsed tool command
(define (parse-single-tool-command text)
  (define parts (string-split text))
  (define tool-part (first parts))
  (define args
    (if (> (length parts) 1)
        (rest parts)
        '()))

  ;; Try versioned tool pattern first: @tool:operation@1.2.3
  (define versioned-match
    (regexp-match
     #rx"^@([a-zA-Z][a-zA-Z0-9_-]*):([a-zA-Z][a-zA-Z0-9_-]*)@([0-9]+\\.[0-9]+\\.[0-9]+(?:-[a-zA-Z0-9-]+)?)$"
     tool-part))
  (define tool-match
    (regexp-match #rx"^@([a-zA-Z][a-zA-Z0-9_-]*):([a-zA-Z][a-zA-Z0-9_-]*)$" tool-part))

  (cond
    [versioned-match
     (let ([tool-name (second versioned-match)]
           [operation (third versioned-match)]
           [version (fourth versioned-match)])
       (tool-command tool-name
                     operation
                     (filter (lambda (arg) (not (string-starts-with? arg "--"))) args)
                     (hash-set (parse-tool-flags args) 'version version)
                     #f
                     #f
                     #f))]
    [tool-match
     (let ([tool-name (second tool-match)]
           [operation (third tool-match)])
       (tool-command tool-name
                     operation
                     (filter (lambda (arg) (not (string-starts-with? arg "--"))) args)
                     (parse-tool-flags args)
                     #f
                     #f
                     #f))]
    [else (error 'parse-single-tool-command "Invalid tool command: ~a" text)]))

;; @function{parse-tool-or-shell}
;; @description{Parse either a tool command, pipe expression, or fall back to shell command}
;; @param[text]{string?} The text that might be a tool command
;; @param[remaining]{string?} Remaining arguments
;; @returns{(or/c tool-command? pipe-expression? shell-command?)} Parsed command
(define (parse-tool-or-shell text remaining)
  (define full-text
    (if (string=? remaining "")
        text
        (string-append text " " remaining)))

  ;; Check for scoped assignment first
  (define scoped-assign (parse-scoped-assignment full-text))
  (if scoped-assign
      scoped-assign
      ;; Check for simple assignment
      (let ([simple-assign (parse-simple-assignment full-text)])
        (if simple-assign
            simple-assign
            ;; Check if this is a pipe expression
            (if (contains-pipe-operator? full-text)
                (parse-pipe-expression full-text)
                ;; Not a pipe expression, check for single tool command
                (let ([tool-match
                       (regexp-match #rx"^@([a-zA-Z][a-zA-Z0-9_-]*):([a-zA-Z][a-zA-Z0-9_-]*)$" text)])
                  (if tool-match
                      (let ([tool-name (second tool-match)]
                            [operation (third tool-match)]
                            [args (if (string=? remaining "")
                                      '()
                                      (string-split remaining))])
                        (tool-command tool-name
                                      operation
                                      (filter (lambda (arg) (not (string-starts-with? arg "--")))
                                              args)
                                      (parse-tool-flags args)
                                      #f
                                      #f
                                      #f))
                      ;; Not a tool command, treat as shell command
                      (shell-command #f full-text))))))))

;; @function{parse-tool-arguments}
;; @description{Extract non-flag arguments from tool args list}
;; @param[args]{list?} List of argument strings
;; @returns{list?} List of non-flag arguments
(define (parse-tool-arguments args)
  (filter (lambda (arg) (not (string-starts-with? arg "--"))) args))

;; @function{parse-tool-flags}
;; @description{Extract and parse flag arguments}
;; @param[args]{list?} List of argument strings
;; @returns{hash?} Hash table of parsed flags
(define (parse-tool-flags args)
  (define flag-args (filter (lambda (arg) (string-starts-with? arg "--")) args))
  (for/hash ([flag flag-args])
    (define flag-match (regexp-match #rx"^--([^=]+)(?:=(.+))?$" flag))
    (if flag-match
        (let ([key (string->symbol (second flag-match))]
              [value (or (third flag-match) #t)])
          (values key value))
        (values 'unknown flag))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Test module
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit)

  ;; Test message splitting
  (test-case "Split messages"
    (define input "### user >>> Assistant\nUser content\n### Assistant >>> Critic\nAgent response")
    (define msgs (split-into-messages (open-input-string input)))
    (printf "msgs ~a \n\n" msgs)
    (check-equal? (length msgs) 2))

  ;; Test message classification
  (test-case "Classify messages"
    (check-equal? (classify-message-type "### context >>>\n") 'context)
    (check-equal? (classify-message-type "### user >>> Assistant\n") 'user)
    (check-equal? (classify-message-type "### Assistant >>> Critic\n") 'agent))

  ;; Test agent chain parsing
  (test-case "Parse agent chain"
    (define chain (parse-agent-chain "### user >>> Assistant >>> (Researcher >>> Critic)\n"))
    (check-true (agent-chain? chain))
    (check-equal? (length (agent-chain-elements chain)) 3))

  ;; Test 1: Basic shell command in a command block
  (test-case "Parse shell command in command block"
    (define input "{{$ echo 'hello world'}}")
    (define result (parse-user-message-content input))
    (check-equal? (length result) 1) ; Should be a single command
    (check-true (llm-md-command? (car result)))
    (check-true (shell-command? (llm-md-command-content (car result))))
    (check-equal? (shell-command-shell (llm-md-command-content (car result))) #f)
    (check-equal? (shell-command-command (llm-md-command-content (car result)))
                  " echo 'hello world'"))

  (test-case "Parse comments"
    (define input ";; This is a comment\nThis is normal text")
    (define result (parse-user-message-content input))
    (check-equal? (length result) 4) ; Comment, text, newline, and text
    (check-true (comment? (first result)))
    (check-equal? (comment-text (first result)) "")
    (check-true (text-content? (second result)))
    (check-true (text-content? (fourth result))))

  ;; Test 2: Shell command with variable as shell
  (test-case "Parse shell command with variable"
    (define input "{{@bash $ echo 'testing'}}")
    (define result (parse-user-message-content input))
    (check-equal? (length result) 1)
    (check-true (llm-md-command? (car result)))
    (check-true (shell-command? (llm-md-command-content (car result))))
    (check-equal? (shell-command-shell (llm-md-command-content (car result))) "bash"))

  ;; Test 3: Command within mixed content
  (test-case "Parse mixed content with shell command"
    (define input "Text before\n\n{{$ echo 'dogs are the best'}}\n\nText after")
    (define result (parse-user-message-content input))
    (check-equal? (length result) 7)
    (check-true (llm-md-command? (list-ref result 3)))
    (check-true (shell-command? (llm-md-command-content (list-ref result 3)))))

  ;; Test 4: Multiple commands in one message
  (test-case "Parse multiple commands in one message"
    (define input "{{$ echo 'first'}}\n{{@var = 42}}")
    (define result (parse-user-message-content input))
    (check-equal? (length result) 3) ;; Two commands separated by newline
    (check-true (llm-md-command? (car result)))
    (check-true (llm-md-command? (caddr result)))
    (check-true (shell-command? (llm-md-command-content (car result))))
    (check-true (assignment? (llm-md-command-content (caddr result)))))

  (test-case "Parse PATH token as text content"
    (define input "Please check this file: /usr/local/bin/myapp.app for issues")
    (define result (parse-user-message-content input))
    ;; Check that parsing succeeded
    (check-true (list? result))
    ;; Extract all text content
    (define text-contents (filter text-content? result))
    ;; Join all text content into a single string for checking
    (define full-text (string-join (map text-content-text text-contents) ""))
    ;; Verify the path appears in the parsed text
    (check-true (regexp-match? #rx"/usr/local/bin/myapp.app" full-text)))

  (test-case "Parse a simple agent loop chain"
    (define result-chain (parse-agent-chain "joker !>> critic"))
    (check-pred agent-chain? result-chain "The parser should always return an agent-chain struct")

    (when (agent-chain? result-chain)
      (define elements (agent-chain-elements result-chain))
      (check-equal? (length elements)
                    1
                    "A loop syntax should result in a single element in the chain")

      (define loop-element (car elements))
      (check-pred agent-element? loop-element)

      (define loop-struct (agent-element-agent loop-element))
      (check-pred agent-loop-chain?
                  loop-struct
                  "The agent-element should contain an agent-loop-chain")

      (when (agent-loop-chain? loop-struct)
        (define head (agent-loop-chain-head loop-struct))
        (define body (agent-loop-chain-body loop-struct))

        (check-pred agent-element? head)
        (check-equal? (agent-id-name (agent-identifier (agent-element-agent head))) "joker")

        (check-equal? (length body) 1)
        (check-equal? (agent-id-name (agent-identifier (agent-element-agent (car body)))) "critic"))))

  (test-case "Parse an agent loop with node references"
    (define result-chain (parse-agent-chain "@joker !>> @critic"))
    (check-pred agent-chain? result-chain)

    (when (agent-chain? result-chain)
      (define loop-struct (agent-element-agent (car (agent-chain-elements result-chain))))
      (check-pred agent-loop-chain? loop-struct)

      (when (agent-loop-chain? loop-struct)
        (define head-agent (agent-element-agent (agent-loop-chain-head loop-struct)))
        (check-pred node-reference? head-agent)
        (check-equal? (agent-id-name (node-reference-identifier head-agent)) "joker")

        (define body-agent (agent-element-agent (car (agent-loop-chain-body loop-struct))))
        (check-pred node-reference? body-agent)
        (check-equal? (agent-id-name (node-reference-identifier body-agent)) "critic"))))

  (test-case "Parse an implicit self-loop"
    (define result-chain (parse-agent-chain "@joker !>>"))
    (check-pred agent-chain? result-chain)

    (when (agent-chain? result-chain)
      (define loop-struct (agent-element-agent (car (agent-chain-elements result-chain))))
      (check-pred agent-loop-chain? loop-struct "Should parse as a loop structure")

      (when (agent-loop-chain? loop-struct)
        (define head-agent (agent-element-agent (agent-loop-chain-head loop-struct)))
        (define body-agent (agent-element-agent (car (agent-loop-chain-body loop-struct))))

        (check-pred node-reference? head-agent)
        (check-equal? (agent-id-name (node-reference-identifier head-agent)) "joker")

        ;; Verify that the body is an identical copy of the head
        (check-true (equal? head-agent body-agent) "The body should be an implicit copy of the head")
        (check-equal? (agent-id-name (node-reference-identifier body-agent))
                      "joker"
                      "The body agent should also be '@joker'"))))

  ;; Test for ignoring message delimiters inside triple backticks
  (test-case "Ignore message delimiters inside triple backticks"
    (define input
      "### user >>> Assistant\nSome content before\n```\n### fake >>> delimiter\n```\nContent after\n### real >>> delimiter\nReal message")
    (define msgs (split-into-messages (open-input-string input)))
    (check-equal? (length msgs)
                  2
                  "Should find only 2 real message headers, ignoring the one inside backticks")
    ;; Verify the content includes the backtick section in the first message
    (check-true (regexp-match? #rx"```.*### fake >>> delimiter.*```" (cdr (first msgs)))
                "First message should contain the backtick section"))

  ;; Test multiple backtick sections
  (test-case "Handle multiple backtick sections correctly"
    (define input
      "### user >>> Assistant\nContent\n```\n### fake1 >>> test\n```\nMore content\n```\n### fake2 >>> test\n```\n### real >>> delimiter\nReal content")
    (define msgs (split-into-messages (open-input-string input)))
    (check-equal? (length msgs) 2 "Should find only 2 real message headers"))

  ;; Test for format string safety - issue #39
  (test-case "Handle format strings in user content safely"
    (define input
      "### user >>> assistant\nText with ~a and ~s format specifiers should not cause errors.")
    (define result
      (parse-user-message-content "Text with ~a and ~s format specifiers should not cause errors."))
    (check-true (list? result) "Should parse without format string errors")
    (check-true (> (length result) 0) "Should contain parsed content"))

  ;; Test error handling in parse-llm-md
  (test-case "Handle malformed TOML in context messages"
    (define input "### context >>>\n[invalid toml content\n### user >>> assistant\nHello")
    (check-exn exn:fail? (lambda () (parse-llm-md (open-input-string input)))))

  ;; Test patch parsing functions
  (test-case "Parse patches from content with multiple patches"
    (define content "##### Create: test.txt\n```\nhello world\n```\n\n##### Update: test2.txt\n```\nmodified content\n```")
    (define patches (extract-patches-from-content content))
    (check-equal? (length patches) 2)
    (check-equal? (hash-ref (first patches) 'type) "Create")
    (check-equal? (hash-ref (second patches) 'type) "Update"))

  ;; Test patch parsing with patch IDs
  (test-case "Parse patches with existing patch IDs"
    (define content "<!-- patch-id: existing-123 -->\n##### Update: test.txt\n```\ncontent\n```")
    (define patches (extract-patches-from-content content))
    (check-equal? (length patches) 1)
    (check-equal? (hash-ref (first patches) 'id) "existing-123")
    (check-true (hash-ref (first patches) 'existing-id?)))

  ;; Test simple text content parsing
  (test-case "Parse simple text content"
    (define input "Hello world")
    (define result (parse-user-message-content input))
    (check-equal? (length result) 1)
    (check-true (text-content? (first result))))

  ;; Test variable references
  (test-case "Parse variable references"
    (define input "@variable_name")
    (define result (parse-user-message-content input))
    (check-equal? (length result) 1)
    (check-true (text-content? (first result))))

  ;; Test link parsing
  (test-case "Parse simple links"
    (define input "[example](http://example.com)")
    (define result (parse-user-message-content input))
    (check-equal? (length result) 1)
    (check-true (link? (first result))))

  ;; Test basic variable assignment
  (test-case "Parse variable assignments"
    (define input "{{@var = \"hello\"}}")
    (define result (parse-user-message-content input))
    (check-equal? (length result) 1)
    (define cmd (llm-md-command-content (first result)))
    (check-true (assignment? cmd)))

  ;; Test shell commands
  (test-case "Parse shell commands"
    (define input "{{$ echo hello}}")
    (define result (parse-user-message-content input))
    (check-equal? (length result) 1)
    (define cmd (llm-md-command-content (first result)))
    (check-true (shell-command? cmd)))

  ;; Test return statements
  (test-case "Parse return statements"
    (define input "{{@return success}}")
    (define result (parse-user-message-content input))
    (check-equal? (length result) 1)
    (define cmd (llm-md-command-content (first result)))
    (check-true (return-statement? cmd)))

  ;; Test eval commands with simple text
  (test-case "Parse eval commands"
    (define input "{{eval! hello}}")
    (define result (parse-user-message-content input))
    (check-equal? (length result) 1)
    (define cmd (llm-md-command-content (first result)))
    (check-true (eval-command? cmd)))

  ;; Test message splitting with edge cases
  (test-case "Split messages with no headers"
    (define input "Just plain text with no headers")
    (define msgs (split-into-messages (open-input-string input)))
    (check-equal? (length msgs) 1)
    (check-equal? (car (first msgs)) "")  ; Empty header
    (check-equal? (cdr (first msgs)) input))  ; Full content

  ;; Test position tracking in backticks
  (test-case "Handle nested backticks correctly"
    (define input "### user >>> agent\nSome ```code with ### fake``` and more ```### also fake```")
    (define msgs (split-into-messages (open-input-string input)))
    (check-equal? (length msgs) 1)  ; Should be treated as one message
    (check-true (string-contains? (cdr (first msgs)) "fake")))

  ;; Test error handling in message parsing
  (test-case "Handle empty agent chain messages"
    (define input "### user >>> \nSome content")
    (define-values (result start-pos end-pos) (parse-llm-md (open-input-string input)))
    (check-true (llm-md-file? result)))

  ;; Test complex agent chain structures
  (test-case "Parse complex nested agent chains"
    (define chain-str "researcher >>> (analyst >>=  (reviewer =>> critic)) >>> summarizer")
    (define chain (parse-agent-chain chain-str))
    (check-true (agent-chain? chain))
    (check-true (>= (length (agent-chain-elements chain)) 3)))

  ;; Test loop chains with contracts
  (test-case "Parse agent loops with implicit contracts"
    (define chain-str "@validator !>> @checker")
    (define chain (parse-agent-chain chain-str))
    (check-true (agent-chain? chain))
    (define loop-elem (first (agent-chain-elements chain)))
    (check-true (agent-loop-chain? (agent-element-agent loop-elem))))

  ;; Test link parsing edge cases
  (test-case "Parse links with titles and various formats"
    (define input "[link text](https://example.com \"tooltip\")") 
    (define result (parse-user-message-content input))
    (check-equal? (length result) 1)
    (check-true (link? (first result)))
    (check-equal? (link-text (first result)) "link text")
    (check-equal? (link-url (first result)) "https://example.com")
    (check-equal? (link-title (first result)) "tooltip"))

  ;; Test empty link parsing
  (test-case "Parse empty links"
    (define input "[](https://example.com)")
    (define result (parse-user-message-content input))
    (check-equal? (length result) 1)
    (check-true (link? (first result)))
    (check-equal? (link-text (first result)) ""))

  ;; Test image parsing with variables
  (test-case "Parse images with variable sources"
    (define input "![alt text](@image_var)")
    (define result (parse-user-message-content input))
    (check-equal? (length result) 1)
    (check-true (image? (first result)))
    (check-true (variable? (image-url (first result)))))

  ;; Test string parsing with delimiters
  (test-case "Parse quoted strings correctly"
    (define input "\"hello world\"")
    (define result (parse-user-message-content input))
    (check-equal? (length result) 1)
    (check-true (string-text? (first result)))
    (check-equal? (string-text-text (first result)) "hello world"))

  ;; Test variable operations
  (test-case "Parse variable operations"
    (define input "{{@var append hello}}")
    (define result (parse-user-message-content input))
    (check-equal? (length result) 1)
    (define cmd (llm-md-command-content (first result)))
    (check-true (variable-operation? cmd)))

  ;; Test simple escaped text parsing
  (test-case "Parse escaped text blocks"
    (define input "```\nsome code here\n```")
    (define result (parse-user-message-content input))
    (check-equal? (length result) 1)
    (check-true (escaped-text? (first result)))
    (check-true (string-contains? (escaped-text-text (first result)) "some code here")))

  ;; Test patch parsing with different content types
  (test-case "Parse patches with various content formats"
    (define content "##### Create: test.py\npython\nprint('hello')\n")
    (define patches (extract-patches-from-content content))
    (check-equal? (length patches) 1)
    (check-equal? (hash-ref (first patches) 'contents) "print('hello')"))

  (test-case "Parse patches with diff content"
    (define content "##### Update: test.txt\ndiff\n-old line\n+new line\n")
    (define patches (extract-patches-from-content content))
    (check-equal? (length patches) 1)
    (check-equal? (hash-ref (first patches) 'contents) "-old line\n+new line"))

  ;; Test error cases in enhanced tool parsing
  (test-case "Handle invalid tool specifications"
    (check-exn exn:fail? (lambda () (parse-single-enhanced-tool-command "@invalid" "args"))))

  ;; Test tool flag parsing
  (test-case "Parse tool flags correctly"
    (define args '("arg1" "--flag1=value1" "--flag2" "arg2"))
    (define result (separate-args-and-flags args))
    (check-equal? (first result) '("arg1" "arg2"))  ; args
    (define flags (second result))
    (check-equal? (hash-ref flags 'flag1) "value1")
    (check-equal? (hash-ref flags 'flag2) #t))

  ;; Test edge cases in patch ID generation
  (test-case "Generate patch IDs correctly"
    (define patch-id (generate-patch-id "test-conversation.md" 1))
    (check-equal? patch-id "test-conversation-patch-1"))

  ;; Test unknown message type handling
  (test-case "Handle unknown message types"
    (define input "### unknown-type >>> agent\nContent here")
    (define-values (result start-pos end-pos) (parse-llm-md (open-input-string input)))
    (check-true (llm-md-file? result))
    (define msgs (llm-md-file-messages result))
    (check-equal? (length msgs) 1)
    (check-true (agent-message? (first msgs))))  ; Should default to agent message

  ;; Test case-insensitive context parsing
  (test-case "Parse context messages with different cases"
    (define input "### context >>>\ntitle = \"Test\"\n### user >>> agent\nHello")
    (define-values (result start-pos end-pos) (parse-llm-md (open-input-string input)))
    (define msgs (llm-md-file-messages result))
    (check-true (context-message? (first msgs))))

  ;; Test file position tracking
  (test-case "Track file positions correctly"
    (define input "### user >>> agent\nSimple message")
    (define-values (result start-pos end-pos) (parse-llm-md (open-input-string input)))
    (check-true (exact-nonnegative-integer? start-pos))
    (check-true (exact-nonnegative-integer? end-pos))
    (check-true (>= end-pos start-pos)))

  ;; Test handling of whitespace in agent chains
  (test-case "Handle whitespace in agent chain parsing"
    (define chain-str "  user   >>>   assistant   ")
    (define chain (parse-agent-chain chain-str))
    (check-true (agent-chain? chain))
    (check-equal? (length (agent-chain-elements chain)) 2)))
