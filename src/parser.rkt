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
        (format "Parse error near '~a' (token type: ~a) at position ~a
Stack: ~a"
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
     [(message messages) (cons $1 $2)]
     [(message) (list $1)])

    (message
     [(agent-message) $1]
     )

    (agent-message
     [(agent-chain DOUBLE-NEWLINE message-content)
      (agent-message $1 $3)]
     [(agent-chain NEWLINE)
      (agent-message $1 '())]
     [(agent-chain)
      (agent-message $1 '())])

    (optional-whitespace
     [() '()]
     [(NEWLINE) '()]
     [(DOUBLE-NEWLINE) '()])

    (optional-message-content
     [() '()]
     [(message-content) $1])

    ;; Agent Chain

    (agent-chain
     [(agent-element) (agent-chain (list $1))]
     [(agent-chain operation agent-element)
      (agent-chain (append (agent-chain-elements $1)
                           (list (struct-copy agent-element $3 [operation $2]))))])

    (agent-element
     [(agent)
      (agent-element $1 #f #f)]
     [(agent-label agent)
      (agent-element $2 #f $1)]
     [(LEFT-PAREN agent-chain RIGHT-PAREN)
      (agent-element $2 #f #f)]
     [(node-reference)
      (agent-element $1 #f #f)])

    ;; Optional Operation
    (optional-operation
     [() #f]
     [(operation) $1])

    ;; Operation
    (operation
     [(FAN-OUT) (operation 'fan-out)]
     [(SEQUENTIAL-FLOW) (operation 'sequential)]
     [(FAN-IN) (operation 'fan-in)])

    ;; Agent Label (optional)
    (agent-label-opt
     [() '()]
     [(agent-label) $1])

    ;; Agent Label
    (agent-label
     [(AGENT-IDENTIFIER COLON) (agent-label (agent-id $1))])

    ;; Agent.
    (agent
     [(agent-identifier) (agent $1)]
     [(terminator) $1])

    ;; Node Reference
    (node-reference
     [(VARIABLE-START agent-identifier) (node-reference $2)])

    ;; Agent Identifier.
    (agent-identifier
     [(AGENT-IDENTIFIER) (agent-id $1)])

    ;; Terminator.
    (terminator
     [(TERMINATOR) (terminator)])

    ;; Message Content.
    (message-content
     [(message-content-item) (list $1)]
     [(message-content-item message-content) (cons $1 $2)])


    ;; Message Content Item.
    (message-content-item
     [(TEXT) (text-content $1)]
     [(link) $1]
     [(image) $1]
     [(llm-md-command) $1]
     [(comment) $1]
     [(escaped-text) $1]
     [(NEWLINE) (newline-content)])

    ;; Link.
    (link
     [(LINK-START TEXT LINK-END uri optional-title RIGHT-PAREN)
      (link $2 $4 $5)])

    ;; Image.
    (image
     [(IMAGE-START TEXT LINK-END uri optional-title RIGHT-PAREN)
      (image $2 $4 $5)])

    ;; Optional Title.
    (optional-title
     [(TEXT) (extract-value $1)]
     [() #f])

    ;; uri
    (uri
     [(TEXT) (extract-value $1)])

    ;; LLM-MD Command.
    (llm-md-command
     [(COMMAND-START force-modifier? command-content COMMAND-END)
      (llm-md-command $2 $3)])

    ;; Force Modifier.
    (force-modifier?
     [(FORCE-MODIFIER) #t]
     [() #f])

    ;; Command Content.
    (command-content
     [(variable-operation) $1]
     [(control-statement) $1]
     [(shell-command) $1]
     [(PENDING-RESPONSE) (pending-response)]
     [(comment) $1]
     [(TEXT) (text-content $1)])

    ;; Shell Command.
    (shell-command
     [(shell-definition SHELL-COMMAND-SEPARATOR shell-command-content)
      (shell-command $1 $3)])

    ;; Shell Definition.
    (shell-definition
     [(VARIABLE-START shell-name) $2]
     [() (void)])

    ;; Shell Name.
    (shell-name
     [(TEXT) (extract-value $1)])

    ;; Shell Command Content.
    (shell-command-content
     [(command-text-items) (string-append* $1)])

    ;; Command Text Items.
    (command-text-items
     [(command-text-item) (list $1)]
     [(command-text-items command-text-item) (append $1 (list $2))])

    ;; Command Text Item.
    (command-text-item
     [(TEXT) (extract-value $1)]
     [(PENDING-RESPONSE) (pending-response)]
     [(llm-md-command) $1])

    ;; Variable Value.
    (variable-value
     [(string-value) $1]
     [(number-value) $1]
     [(boolean-value) $1]
     [(PENDING-RESPONSE) (pending-response)]
     [(llm-md-command) $1])

    (variable-operation
     [(VARIABLE-NAME)
      (variable-operation $1 #f)]
     [(VARIABLE-NAME ASSIGNMENT-OPERATOR expression)
      (variable-operation $1 $3)])

    (expression
     [(value) $1]
     [(variable) $1]
     [(expression ARITHMETIC-OPERATOR expression) (arithmetic-expression $1 $2 $3)]
     [(PENDING-RESPONSE) (pending-response)]
     [(llm-md-command) $1])

    (value
     [(NUMBER-VALUE) $1]
     [(BOOLEAN-VALUE) $1]
     [(STRING-VALUE) $1])

    (variable
     [(VARIABLE-NAME) (variable $1)])

    ;; Optional expression
    (expression-opt
     [() #f]
     [(expression) $1])

    ;; Control statement
    (control-statement
     [(RETURN-KEYWORD expression-opt) (return-statement $2)]
     [(BREAK-KEYWORD) (break-statement)]
     [(CONTINUE-KEYWORD) (continue-statement)])

    ;; String Value.
    (string-value
     [(TEXT) (extract-value $1)])

    ;; Number Value.
    (number-value
     [(NUMBER-VALUE) $1])

    ;; Boolean Value.
    (boolean-value
     [(BOOLEAN-VALUE) $1])

    ;; Comment.
    (comment
     [(COMMENT-START TEXT NEWLINE) (comment $2)])

    ;; Escaped Text.
    (escaped-text
     [(ESCAPED-TEXT-START TEXT ESCAPED-TEXT-END)
      (escaped-text $2)])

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
    [(agent-chain? chain) (first (agent-chain-elements chain))]
    [(agent-element? chain) (agent-element-agent chain)]
    [else (error 'agent-chain-agent "Invalid agent chain")]))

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
