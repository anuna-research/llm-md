#lang racket

(require parser-tools/yacc
         parser-tools/lex
         "lexer.rkt"
         "ast.rkt"
         racket/contract
         racket/exn
         rackunit
         toml)

(provide
 (contract-out
  [parse-llm-md (-> input-port?
                    (values llm-md-file?
                            exact-nonnegative-integer?
                            exact-nonnegative-integer?))])
 exn:fail:llm-md
 exn:fail:llm-md?)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Exception Definitions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(struct exn:fail:llm-md exn:fail:syntax (token start-pos end-pos)
  #:transparent
  #:constructor-name make-exn:fail:llm-md)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Helper Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Helper to extract the first agent name from a chain
(define (get-first-agent-name chain)
  (define elements (agent-chain-elements chain))
  (if (null? elements)
      ""
      (let* ([first-element-or-list (car elements)]
             ;; Handle the case where elements can be nested in a list
             [first-element (if (agent-element? first-element-or-list)
                               first-element-or-list
                               (car (flatten (list first-element-or-list))))]
             [agent (agent-element-agent first-element)])
        (cond
          [(agent? agent) 
           (agent-id-name (agent-identifier agent))]
          [(node-reference? agent)
           (agent-id-name (node-reference-identifier agent))]
          [(agent-chain? agent)
           (get-first-agent-name agent)]  ;; Recursively get name from nested chain
          [else ""]))))

(define (extract-value pos-token)
  (printf "extract-value ~a \n\n" pos-token)
  (token-value (position-token-token pos-token)))

;; Helper function to format the stack
(define (format-stack stack)
  (string-join
   (map (λ (item)
          (format "~a" (if (symbol? item)
                           item
                           (format "~a:~a" (car item) (cdr item)))))
        stack)
   " "))

;; Modified parse-context-message helper
(define (parse-context-message content)
  (define toml-string
    (string-join
     (map (λ (item)
            (text-content-text item))
          (flatten content))
     ""
     ))
  (with-handlers ([exn:fail?
                   (λ (e)
                     (printf "TOML parse error: ~a\nContent: ~a\n"
                             (exn-message e) toml-string)
                     (context-message (hash)))])  ; Return empty hash on error
    (context-message (parse-toml toml-string))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Parser Definition
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @brief Parses an LLM-MD file from the given input port.
;; @param [input-port input-port?] The input port to read from.
;; @return [values llm-md-file?
;;          exact-nonnegative-integer?
;;          exact-nonnegative-integer?]
;;         Returns the parsed AST and start/end positions.
(define (parse-llm-md input-port)
  ;; Ensure that line counting is enabled on the input port.
  (port-count-lines! input-port)
  (define start-pos (file-position input-port))

  ;; Create a lexer function that closes over the input-port
  (define (lex)
    ((llm-md-lexer) input-port))

  ;; Parse the input using the LLM-MD parser.
  (define parse-result (llm-md-parser lex))

  (define end-pos (file-position input-port))
  ;; Verify that the result is an llm-md-file struct.
  (if (llm-md-file? parse-result)
      (values parse-result start-pos end-pos)
      (error 'parse-llm-md "Parser did not return an llm-md-file struct")))

;; Add precedence declarations here
(define llm-md-parser
  (parser
   (start llm-md-file)
   (end EOF)
   (tokens value-tokens syntax-tokens)

   ;; Define operator precedence and associativity
   (precs
    (nonassoc MESSAGE-DELIMITER)  ; Give MESSAGE-DELIMITER lowest precedence
    (right NEWLINE)
    (left TEXT URI VARIABLE-NAME EQUALS)  ; Group these together with left associativity
    (nonassoc COMMAND-END)
    (right FAN-IN)
    (right SEQUENTIAL-FLOW)
    (right FAN-OUT))

   (debug "parser-debug.txt")
   (src-pos)

   (error
    (λ (tok-ok? tok-name tok-value start-pos end-pos #:stack stack)
      (define line-number (position-line start-pos))
      (define column-number (position-col start-pos))
      (define error-msg
        (format "Parse error at line ~a, column ~a:
              Token: '~a' 
              Type: ~a
              Position: ~a
              Stack: ~a"
                line-number
                column-number
                tok-value
                tok-name
                start-pos
                (format-stack stack)))
      (define stx
        (datum->syntax
         #f
         tok-value
         (list 'llm-md
               line-number
               column-number
               (position-offset start-pos)
               (- (position-offset end-pos)
                  (position-offset start-pos)))))
      (raise
       (make-exn:fail:llm-md
        error-msg
        (current-continuation-marks)
        (list stx)
        tok-value
        start-pos
        end-pos))))
   
   ;; Grammar rules.
   (grammar
    ;; LLM-MD File.
    (llm-md-file
     [(messages) (llm-md-file $1)])

    (messages
     [(message) (list $1)]
     [(message messages) (cons $1 $2)])

    (message
     ;; Context message with TOML
     [(CONTEXT-START toml-section)
      (parse-context-message $2)]

     ;; Regular message (user or agent)
     [(MESSAGE-DELIMITER agent-chain NEWLINE message-content)
      (let ([first-agent (get-first-agent-name $2)])
        (printf "first-agent: ~a\n" first-agent)
        (printf "in user message: ~a\n" (in-user-message?))
        (printf "in agent message: ~a\n" (in-agent-message?))
        (agent-message $2 $4))])

    ;; TOML section - collect everything until MESSAGE-DELIMITER
    (toml-section
     [(toml-lines) $1])

    ;; Collect lines until MESSAGE-DELIMITER
    (toml-lines
     [(toml-line NEWLINE toml-lines) (cons $1 $3)]
     [(toml-line) (list $1)]
     )

    ;; Single TOML line
    (toml-line
     [(toml-tokens) $1]
     )

    ;; Tokens in a line
    (toml-tokens
     [(toml-token) (list $1)]
     [(toml-token toml-tokens) (cons $1 $2)])
    
    ;; Match any token that could be part of TOML content
    (toml-token
     [(TEXT) (text-content $1)]
     [(URI) (text-content $1)]
     [(VARIABLE-NAME) (text-content (string-append "@" $1))]
     [(NEWLINE) (text-content "\n")]
     [(EQUALS) (text-content "=")]
     [(STRING-DELIMITER) (text-content "\"")]
     [(LEFT-PAREN) (text-content "(")]
     [(RIGHT-PAREN) (text-content ")")]
     [(LINK-START) (text-content "[")]
     [(LINK-END) (text-content "](")]
     [(COLON) (text-content ":")]
     [(SEQUENTIAL-FLOW) (text-content ">>>")]
     [(FAN-OUT) (text-content ">>=")]
     [(FAN-IN) (text-content "=>>")]
     [(COMMAND-START) (text-content "{{")]
     [(COMMAND-END) (text-content "}}")]
     [(FORCE-MODIFIER) (text-content "!!")]
     [(PENDING-RESPONSE) (text-content "??")]
     [(COMMENT-START) (text-content ";;")]
     [(ESCAPED-TEXT) (text-content "```")]
     [(TERMINATOR) (text-content "_")]
     [(SHELL-COMMAND-SEPARATOR) (text-content "$")])
    
    (agent-chain
     [(agent-elements) (agent-chain $1)]
     [(agent-chain operation agent-elements)
      (agent-chain (append (agent-chain-elements $1)
                           (map (lambda (elem) (struct-copy agent-element elem [operation $2])) $3)))])
    
    (agent-elements
     [(agent-element) $1]
     [(LEFT-PAREN agent-chain RIGHT-PAREN) (list (agent-element $2 #f #f))])
    
    (agent-element
     [(TEXT)
      (map (lambda (a)
             (agent-element
              (agent (agent-id (car a)))     ; Agent name
              #f
              (if (cdr a)                    ; Label
                  (agent-label (cdr a))      ; Just pass the string directly
                  #f)))
           (extract-agents $1))]
     [(VARIABLE-NAME)
      (list (agent-element (node-reference (agent-id $1)) #f #f))]
     [() ; Rule for empty agent
      (list (agent-element (agent (agent-id "")) #f #f))])
    
    (operation
     [(FAN-OUT) (operation 'fan-out)]
     [(SEQUENTIAL-FLOW) (operation 'sequential)]
     [(FAN-IN) (operation 'fan-in)])
    
    (message-content
     [(content-items) $1])
    
    (content-items
     [() '()]
     [(content-item content-items) (cons $1 $2)])
    
    (content-item
     [(TEXT) (text-content $1)]
     [(STRING-DELIMITER TEXT STRING-DELIMITER) (string-text $2)]
     [(link) $1]
     [(image) $1]
     [(llm-md-command) $1]
     [(comment) $1]
     [(ESCAPED-TEXT escaped-content ESCAPED-TEXT) (escaped-text $2)]
     [(NEWLINE) (newline-content)]
     )

    (escaped-content
     [(escaped-lines) (string-join $1 "\n")])

    (escaped-lines
     [(escaped-line) (list $1)]
     [(escaped-line NEWLINE) (list $1)]
     [(escaped-line NEWLINE escaped-lines) (cons $1 $3)])

    (escaped-line
     [(escaped-tokens) (string-join $1 "")])

    (escaped-tokens
     [(escaped-token) (list $1)]
     [(escaped-token escaped-tokens) (cons $1 $2)])

    ;; TODO refactor escaped-token, shell-token, toml-token to be the same
    (escaped-token
     [(TEXT) $1]
     [(URI) $1]
     [(VARIABLE-NAME) $1]
     [(EQUALS) "="]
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
     [(COMMAND-END) "}}"]
     [(FORCE-MODIFIER) "!!"]
     [(PENDING-RESPONSE) "??"]
     [(COMMENT-START) ";;"]
     [(TERMINATOR) "_"]
     [(SHELL-COMMAND-SEPARATOR) "$"])
    
    (value
     [(TEXT) $1]
     [(STRING-DELIMITER TEXT STRING-DELIMITER) $2]
     [(VARIABLE-NAME) $1])

    (link
     [(LINK-START TEXT LINK-END URI RIGHT-PAREN)
      (link $2 $4 #f)]
     [(LINK-START TEXT LINK-END URI TEXT RIGHT-PAREN)
      (link $2 $4 $5)]
     [(LINK-START LINK-END URI RIGHT-PAREN)
      (link "" $3 #f)])
    
    (image
     [(IMAGE-START TEXT LINK-END URI RIGHT-PAREN)
      (image $2 $4 #f)]
     [(IMAGE-START TEXT LINK-END URI TEXT RIGHT-PAREN)
      (image $2 $4 $5)]
     [(IMAGE-START LINK-END URI RIGHT-PAREN)
      (image "" $3 #f)])
    
    (llm-md-command
     [(COMMAND-START force-modifier? command-content COMMAND-END)
      (llm-md-command $2 $3)])
    
    (force-modifier?
     [(FORCE-MODIFIER) #t]
     [() #f])
    
    (command-content
     [(control-statement) $1]
     [(assignment) $1]
     [(variable-operation) $1]
     [(shell-command) $1]
     [(PENDING-RESPONSE) (pending-response)]
     [(comment) $1]
     [(VARIABLE-NAME) (variable $1)]
     [(TEXT) (text-content $1)])
    
    (assignment
     [(VARIABLE-NAME EQUALS expression)
      (assignment (variable $1) '= $3)])
    
    (variable-operation
     [(VARIABLE-NAME expression)
      (variable-operation $1 $2)])
    
    (expression
     [(TEXT) (text-content $1)]
     [(STRING-DELIMITER TEXT STRING-DELIMITER)
      (string-text $2)]
     [(VARIABLE-NAME) (variable $1)]
     [(PENDING-RESPONSE) (pending-response)]
     [(llm-md-command) $1])

    (shell-command
     [(SHELL-COMMAND-SEPARATOR remaining-text)
      (shell-command #f $2)]
     [(VARIABLE-NAME SHELL-COMMAND-SEPARATOR remaining-text)
      (shell-command $1 $3)]
     [(TEXT SHELL-COMMAND-SEPARATOR remaining-text)
      (shell-command $1 $3)])

    (remaining-text
     [(shell-token) $1]
     [(shell-token remaining-text) (string-append $1 $2)])
    
    (shell-token
     [(TEXT) $1]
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
     [(PENDING-RESPONSE) "??"]
     [(COMMENT-START) ";;"]
     [(ESCAPED-TEXT) "```"]
     [(TERMINATOR) "_"]
     [(SHELL-COMMAND-SEPARATOR) "$"])

    (control-statement
     [(RETURN-KEYWORD expression) (return-statement $2)]
     [(BREAK-KEYWORD) (break-statement)]
     [(CONTINUE-KEYWORD) (continue-statement)])
    
    (comment
     [(COMMENT-START TEXT NEWLINE) (comment $2)])
    )))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Helper Functions for Parser Actions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (combine-agent-chains chain1 op chain2)
  (agent-chain
   (list (agent-element (agent-chain-agent chain1) (operation-type op))
         (agent-element (agent-chain-agent chain2) #f))))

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
        (list (cons agent-name label)))  ; Swap: agent-name first, label second
      (map (lambda (a) (cons a #f))      ; Agent name first, no label
           (regexp-match* agent-regex (string-trim text)))))

;; Helper function to create a list of strings.
(define (string-append* lst)
  (apply string-append lst))
