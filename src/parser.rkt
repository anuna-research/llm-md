#lang racket

(require parser-tools/yacc
         parser-tools/lex
         "lexer.rkt"
         "ast.rkt"
         racket/contract
         racket/exn
         rackunit)

(provide
 (contract-out
  [parse-llm-md (-> input-port?
                    (values llm-md-file?
                            exact-nonnegative-integer?
                            exact-nonnegative-integer?))])
 exn:fail:llm-md
 exn:fail:llm-md?)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Exception Definitions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(struct exn:fail:llm-md exn:fail:syntax (token start-pos end-pos)
  #:transparent
  #:constructor-name make-exn:fail:llm-md)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Helper Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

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

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Parser Definition
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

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
    (left FAN-IN)
    (left SEQUENTIAL-FLOW)
    (left FAN-OUT))

   (src-pos)

   (error
    (λ (tok-ok? tok-name tok-value start-pos end-pos #:stack stack)
      (define error-msg
        (format "Parse error near '~a' (token type: ~a) at position ~a \n\n Stack: ~a"
                tok-value
                tok-name
                start-pos
                (format-stack stack)))
      (define stx
        (datum->syntax
         #f
         tok-value
         (list 'llm-md
               (position-line start-pos)
               (position-col start-pos)
               (position-offset start-pos)
               (- (position-offset end-pos) (position-offset start-pos)))))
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
     [(messages) (llm-md-file $1)]
     [() (llm-md-file '())])

    (messages
     [() '()]
     [(message DOUBLE-NEWLINE messages) (cons $1 $3)]  ; Add explicit DOUBLE-NEWLINE
     [(message) (list $1)])

    (message
     [(agent-message) $1]
     [(context-message) $1])

    (context-message
     [(CONTEXT-AGENT DOUBLE-NEWLINE context-content)
      (context-message $3)])

    (CONTEXT-AGENT
     [(TEXT)
      (if (string=? (string-trim $1) "context")
          'context
          (error 'parse-llm-md "Invalid agent for context-message"))])

    (context-content
     [(TEXT) $1]
     ;; rules to parse the content of the context message
     )

    (agent-message
     [(agent-chain DOUBLE-NEWLINE message-content)
      (agent-message $1 $3)]
     [(agent-chain NEWLINE message-content)  ; Allow single newline
      (agent-message $1 $3)]
     [(agent-chain)
      (agent-message $1 '())])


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
      (map (lambda (a) (agent-element (agent (agent-id a)) #f #f)) (extract-agents $1))]
     [(VARIABLE-NAME)
      (list (agent-element (node-reference (agent-id $1)) #f #f))])

    (operation
     [(FAN-OUT) (operation 'fan-out)]
     [(SEQUENTIAL-FLOW) (operation 'sequential)]
     [(FAN-IN) (operation 'fan-in)])

    (message-content
     [(message-content-item) (list $1)]
     [(message-content-item message-content) (cons $1 $2)]
     [(NEWLINE message-content) $2]  ; Handle intermediate newlines
     [(NEWLINE) '()])  ; Handle trailing newline

    (link
     [(LINK-START TEXT LINK-END URI RIGHT-PAREN)
      (link $2 $4 #f)]
     [(LINK-START TEXT LINK-END URI TEXT RIGHT-PAREN)
      (link $2 $4 $5)])

    (image
     [(IMAGE-START TEXT LINK-END URI RIGHT-PAREN)
      (image $2 $4 #f)]
     [(IMAGE-START TEXT LINK-END URI TEXT RIGHT-PAREN)
      (image $2 $4 $5)])

    (message-content-item
     [(TEXT) (text-content $1)]
     [(link) $1]
     [(image) $1]
     [(llm-md-command) $1]
     [(comment) $1]
     [(ESCAPED-TEXT TEXT ESCAPED-TEXT) (escaped-text $2)]
     [(NEWLINE) (newline-content)])

    (llm-md-command
     [(COMMAND-START force-modifier? command-content COMMAND-END)
      (llm-md-command $2 $3)])

    (force-modifier?
     [(FORCE-MODIFIER) #t]
     [() #f])

    (command-content
     [(variable-operation) $1]
     [(control-statement) $1]
     [(shell-command) $1]
     [(PENDING-RESPONSE) (pending-response)]
     [(comment) $1]
     [(TEXT) (text-content $1)])

    (variable-operation
     [(VARIABLE-NAME)
      (variable-operation $1 #f)]
     [(VARIABLE-NAME ASSIGNMENT-OPERATOR expression)
      (variable-operation $1 $3)])

    (expression
     [(TEXT) (text-content $1)]
     [(VARIABLE-NAME) (variable $1)]
     [(PENDING-RESPONSE) (pending-response)]
     [(llm-md-command) $1])

    (shell-command
     [(SHELL-COMMAND-SEPARATOR TEXT)
      (shell-command #f $2)]
     [(VARIABLE-NAME SHELL-COMMAND-SEPARATOR TEXT)
      (shell-command $1 $3)]
     [(TEXT SHELL-COMMAND-SEPARATOR TEXT)  ; Add this rule
      (shell-command $1 $3)])

    (control-statement
     [(RETURN-KEYWORD expression) (return-statement $2)]
     [(BREAK-KEYWORD) (break-statement)]
     [(CONTINUE-KEYWORD) (continue-statement)])

    (comment
     [(COMMENT-START TEXT NEWLINE) (comment $2)])

    )))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Helper Functions for Parser Actions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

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
  (regexp-match* agent-regex (string-trim text)))

;; Helper function to create a list of strings.
(define (string-append* lst)
  (apply string-append lst))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Unit Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit)
  ;; Test input.
  (define test-input
    "User >>> Assistant\n\nHello, world!\n")
  ;; Parse the input.
  (define-values (ast start-pos end-pos)
    (parse-llm-md (open-input-string test-input)))
  ;; Assertions.
  (check-true (llm-md-file? ast))
  (check-equal? start-pos 0)
  ;; Additional tests can be added here.
  )
