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
         toml)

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
             (agent-message agent-chain (list (text-content content)))]
            [else
             (log-warning "Unknown message type, treating as agent message: ~a" msg-type)
             (agent-message (agent-chain (list (agent-element (agent (agent-id "unknown")) #f #f)))
                            (list (text-content content)))]))))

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

  ;; Define the pattern to match message headers with correct flag syntax
  (define header-pattern #rx"###[^\n]*(>>>|>>=|=>>)[^\n]*\n")

  ;; Find all positions of headers
  (define header-positions
    (for/list ([m (in-list (regexp-match-positions* header-pattern content))])
      (cons (car m) (cdr m))))

  ;; Also match "### context >>>" headers
  (define context-pattern #px"### (?:context|Context|CONTEXT)(>>>)[^\n]*\n")

  (define context-positions
    (for/list ([m (in-list (regexp-match-positions* context-pattern content))])
      (cons (car m) (cdr m))))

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

  ;; Helper to find line and column from string position
  (define (position->line-col str pos)
    (define lines (string-split str "\n" #:trim? #f))
    (let loop ([line-num 1]
               [current-pos 0]
               [lines lines])
      (cond
        [(null? lines) (values line-num 1)]
        [(> (+ current-pos (string-length (car lines))) pos)
         (values line-num (+ 1 (- pos current-pos)))]
        [else (loop (+ line-num 1) (+ current-pos (string-length (car lines)) 1) (cdr lines))])))

  (with-handlers
      ([exn:fail? (λ (e)
                    ;; Extract line information from TOML error if available
                    (define error-msg (exn-message e))
                    (define lines (string-split content "\n"))

                    ;; Try to extract line number from TOML error message
                    (define line-match (regexp-match #rx"at ([0-9]+):([0-9]+)" error-msg))
                    (when line-match
                      (let ([line-num (string->number (cadr line-match))]
                            [col-num (string->number (caddr line-match))])
                        (when (and line-num (> line-num 0) (<= line-num (length lines)))
                          (define error-line (list-ref lines (- line-num 1)))
                          (log-error "Error on line ~a: ~s" line-num error-line)
                          (log-error "~a~a^"
                                     (make-string (+ 14 col-num) #\space) ; "Error on line N: " offset
                                     (make-string (max 0 (- col-num 1)) #\space)))))

                    (log-error "TOML parse error in parse-context-message: ~a" (exn-message e))
                    (context-message (hash)))])
    (define toml-string
      (string-join (map (λ (line) (string-trim line)) (string-split content "\n")) "\n"))
    (log-debug "parse-context-message: Processed TOML string for parsing (first 200): ~s"
               (substring toml-string 0 (min 200 (string-length toml-string))))

    (when (regexp-match? #rx"test-file" toml-string) ; Only print for the problematic TOML
      (flush-output))

    (define parsed-toml (parse-toml toml-string)) ; This is the suspected line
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
          (right AGENT-LOOP)
          (right FAN-OUT))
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
    (agent-chain
     [(agent-elements) (agent-chain $1)]
     [(agent-chain operation agent-elements)
      (agent-chain (append (agent-chain-elements $1)
                           (map (lambda (elem) (struct-copy agent-element elem [operation $2])) $3)))]
     [(agent-elements AGENT-LOOP agent-elements)
      (agent-chain (list (agent-element (agent-loop-chain (car $1) $3 (hash)) #f #f)))])
    (agent-elements [(agent-element) $1]
                    [(LEFT-PAREN agent-chain RIGHT-PAREN) (list (agent-element $2 #f #f))])
    (agent-element [(TEXT)
                    (map (lambda (a)
                           (agent-element (agent (agent-id (car a))) ; Agent name
                                          #f
                                          (if (cdr a) ; Label
                                              (agent-label (cdr a)) ; Just pass the string directly
                                              #f)))
                         (extract-agents $1))]
                   [(EVAL-KEYWORD) (list (agent-element (eval-agent) #f #f))]
                   [(VARIABLE-NAME) (list (agent-element (node-reference (agent-id $1)) #f #f))]
                   [() ; Rule for empty agent
                    (list (agent-element (agent (agent-id "")) #f #f))])
    (operation [(FAN-OUT) (operation 'fan-out)]
               [(SEQUENTIAL-FLOW) (operation 'sequential)]
               [(AGENT-LOOP) (operation 'agent-loop)]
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
      [(SHELL-COMMAND-SEPARATOR) "$"]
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
   ;; Keep precedence declarations minimal to avoid conflicts
   (precs (nonassoc SPECIAL-TOKEN) ;; Lowest precedence
          (left TEXT URI VARIABLE-NAME) ;; Higher precedence
          )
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
    ;; Structured syntax
    (content-item [(link) $1]
                  [(image) $1]
                  [(llm-md-command) $1]
                  [(comment) $1]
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
    (escaped-content [(escaped-lines) (string-join $1 "\n")])
    (escaped-lines [(escaped-line) (list $1)]
                   [(escaped-line NEWLINE) (list $1)]
                   [(escaped-line NEWLINE escaped-lines) (cons $1 $3)])
    (escaped-line [(escaped-tokens) (string-join $1 "")])
    (escaped-tokens [(escaped-text-token) (list $1)]
                    [(escaped-text-token escaped-tokens) (cons $1 $2)])
    (value [(TEXT) $1] [(STRING-DELIMITER TEXT STRING-DELIMITER) $2] [(VARIABLE-NAME) $1])
    (link [(LINK-START TEXT LINK-END URI RIGHT-PAREN)
           (link $2
                 $4
                 #f)]
          [(LINK-START TEXT LINK-END URI TEXT RIGHT-PAREN)
           (link $2
                 $4
                 $5)]
          [(LINK-START LINK-END URI RIGHT-PAREN)
           (link ""
                 $3
                 #f)])
    (image [(IMAGE-START TEXT LINK-END image-source RIGHT-PAREN) (image $2 $4 #f)]
           [(IMAGE-START TEXT LINK-END image-source TEXT RIGHT-PAREN) (image $2 $4 $5)]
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
    (shell-command [(SHELL-COMMAND-SEPARATOR remaining-text) (shell-command #f $2)]
                   [(VARIABLE-NAME SHELL-COMMAND-SEPARATOR remaining-text) (shell-command $1 $3)]
                   [(TEXT SHELL-COMMAND-SEPARATOR remaining-text) (shell-command $1 $3)]
                   [(SHELL-COMMAND-SEPARATOR VARIABLE-NAME) (shell-command #f (format "@~a" $2))])
    (remaining-text [(shell-token) $1] [(shell-token remaining-text) (string-append $1 $2)])
    (escaped-text-token [(TEXT) $1]
                        [(PATH) $1]
                        [(URI) $1]
                        [(VARIABLE-NAME) $1]
                        [(EQUALS) "="]
                        [(NEWLINE) "\n"]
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
                        [(SHELL-COMMAND-SEPARATOR) "$"])
    (shell-token [(TEXT) $1]
                 [(PATH) $1]
                 [(URI) $1]
                 [(VARIABLE-NAME) $1]
                 [(EQUALS) "="]
                 [(NEWLINE) "\n"]
                 [(STRING-DELIMITER) "\""]
                 [(LEFT-PAREN) "("]
                 [(RIGHT-PAREN) ")"]
                 [(LINK-START) "["]
                 [(LINK-END) "]("]
                 [(COLON) ":"]
                 [(SEQUENTIAL-FLOW) ">>>"]
                 [(FAN-OUT) ">>="]
                 [(FAN-IN) "=>>"]
                 [(COMMAND-START) "{{"]
                 [(FORCE-MODIFIER) "!!"]
                 [(COMMENT-START) ";;"]
                 [(ESCAPED-TEXT) "```"]
                 [(PENDING-RESPONSE) (pending-response)]
                 [(TERMINATOR) "_"]
                 [(SHELL-COMMAND-SEPARATOR) "$"])
    (comment [(COMMENT-START TEXT NEWLINE) (comment $2)] [(COMMENT-START TEXT) (comment $2)])
    (token-text [(LEFT-PAREN) (token->text-content 'LEFT-PAREN)]
                [(RIGHT-PAREN) (token->text-content 'RIGHT-PAREN)]
                [(LINK-START) (token->text-content 'LINK-START)]
                [(LINK-END) (token->text-content 'LINK-END)]
                [(IMAGE-START) (token->text-content 'IMAGE-START)]
                [(COLON) (token->text-content 'COLON)]
                [(EQUALS) (token->text-content 'EQUALS)]
                [(MESSAGE-DELIMITER) (token->text-content 'MESSAGE-DELIMITER)]
                [(FAN-OUT) (token->text-content 'FAN-OUT)]
                [(FAN-IN) (token->text-content 'FAN-IN)]
                [(SEQUENTIAL-FLOW) (token->text-content 'SEQUENTIAL-FLOW)]
                [(AGENT-LOOP) (token->text-content 'AGENT-LOOP)]
                [(EVAL-KEYWORD) (token->text-content 'EVAL-KEYWORD)]
                [(COMMAND-START) (token->text-content 'COMMAND-START)]
                [(COMMAND-END) (token->text-content 'COMMAND-END)]
                [(FORCE-MODIFIER) (token->text-content 'FORCE-MODIFIER)]
                [(PENDING-RESPONSE) (token->text-content 'PENDING-RESPONSE)]
                [(COMMENT-START) (token->text-content 'COMMENT-START)]
                [(TERMINATOR) (token->text-content 'TERMINATOR)]
                [(SHELL-COMMAND-SEPARATOR) (token->text-content 'SHELL-COMMAND-SEPARATOR)]))))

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
    (check-equal? (length result) 3) ; Comment, newline, and text
    (check-true (comment? (first result)))
    (check-equal? (comment-text (first result)) " This is a comment")
    (check-true (text-content? (third result))))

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
    (check-true (regexp-match? #rx"/usr/local/bin/myapp.app" full-text))))
