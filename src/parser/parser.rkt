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
               (values llm-md-file? exact-nonnegative-integer? exact-nonnegative-integer?))])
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
             (agent-message (agent-chain (list (agent-element (agent (agent-id "unknown")) #f #f)))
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
   (precs (nonassoc MESSAGE-DELIMITER) ; Give MESSAGE-DELIMITER lowest precedence
          (right NEWLINE)
          (left TEXT URI VARIABLE-NAME EQUALS) ; Group these together with left associativity
          (nonassoc COMMAND-END)
          (right FAN-IN)
          (right SEQUENTIAL-FLOW)
          (right FAN-OUT)
          (left AGENT-LOOP EOF)) ;; Highest precedence - prefer shifting over reducing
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
                                            (list (agent-element (agent (agent-id "unknown")) #f #f))
                                            $3)])
                       (append $1
                               (map (lambda (elem) (struct-copy agent-element elem [operation $2]))
                                    target-list)))]
                    ;; Rule for loop WITH an explicit body
                    [(agent-element-list AGENT-LOOP agent-element-list)
                     (list (agent-element (agent-loop-chain (car $1) $3 (hash)) #f #f))]
                    ;; NEW RULE for loop WITHOUT an explicit body (self-loop)
                    [(agent-element-list AGENT-LOOP)
                     ;; We represent the implicit self-loop by making the body a copy of the head.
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
   (precs
    (nonassoc EOF) ;; Lowest precedence
    (nonassoc NEWLINE)
    (nonassoc TEXT URI VARIABLE-NAME PATH) ;; Basic content tokens
    (left STRING-DELIMITER)
    (nonassoc EQUALS)
    (left COMMENT-START) ;; Comments - higher precedence
    (left LINK-START IMAGE-START) ;; Start of structured elements
    (left LINK-END) ;; End of link text
    (left COMMAND-START) ;; Commands
    (left FORCE-MODIFIER) ;; Force modifier
    (left COMMAND-END) ;; End commands
    (left ESCAPED-TEXT) ;; Escaped text blocks
    (left LEFT-PAREN RIGHT-PAREN) ;; Parentheses
    (left DOLLAR) ;; Shell commands
    (left PENDING-RESPONSE) ;; Pending responses
    (left TERMINATOR) ;; Terminators
    (left COLON) ;; Colons
    (left MESSAGE-DELIMITER FAN-OUT FAN-IN SEQUENTIAL-FLOW AGENT-LOOP)) ;; Message and flow operators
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
                  [(NEWLINE) (newline-content)]
                  [(URI) (text-content $1)]
                  [(VARIABLE-NAME) (text-content (string-append "@" $1))]
                  ;; Fallback for special tokens using a separate non-terminal
                  [(token-text) $1])
    (token-text [(LEFT-PAREN) (token->text-content 'LEFT-PAREN)]
                [(RIGHT-PAREN) (token->text-content 'RIGHT-PAREN)]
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
    (value [(TEXT) $1] [(STRING-DELIMITER TEXT STRING-DELIMITER) $2] [(VARIABLE-NAME) $1])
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
    (assignment [(VARIABLE-NAME EQUALS expression) (assignment (variable $1) '= $3)])
    (variable-operation [(VARIABLE-NAME expression) (variable-operation $1 $2)])
    (eval-command [(EVAL-KEYWORD expression) (eval-command $2)])
    (expression [(PENDING-RESPONSE) (pending-response)]
                [(TEXT) (text-content $1)]
                [(STRING-DELIMITER TEXT STRING-DELIMITER) (string-text $2)]
                [(VARIABLE-NAME) (variable $1)]
                [(llm-md-command) $1])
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
                        [(COMMAND-END) "}}"]
                        [(FORCE-MODIFIER) "!!"]
                        [(PENDING-RESPONSE) "??"]
                        [(COMMENT-START) ";;"]
                        [(TERMINATOR) "_"]
                        [(DOLLAR) "$"])
    (comment [(COMMENT-START TEXT) (comment $2)] [(COMMENT-START) (comment "")]))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tool Command Parsing Helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Helper function for string prefix checking
(define (string-starts-with? str prefix)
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
    (check-true (> (length result) 0) "Should contain parsed content")))
