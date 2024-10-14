#lang racket

;; @file parser.rkt
;; @brief Defines the LLM-MD parser that constructs an AST from the token stream.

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

;; @struct exn:fail:llm-md
;; @extends exn:fail:syntax
;; @field [token any/c] The token causing the failure.
;; @field [start-pos position?] The starting position of the token.
;; @field [end-pos position?] The ending position of the token.
;; @brief Custom exception structure for LLM-MD parser errors.

(struct exn:fail:llm-md exn:fail:syntax (token start-pos end-pos)
  #:transparent
  #:constructor-name make-exn:fail:llm-md)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Helper Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @brief Helper function to extract the value from a position-token.
(define (extract-value pos-token)
  (token-value (position-token-token pos-token)))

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


;; @brief The LLM-MD parser based on the provided BNF grammar.
(define llm-md-parser
  (parser
   (start llm-md-file)
   (end EOF)
   (tokens value-tokens syntax-tokens)
   (src-pos)

   (precedence
    (left FAN-IN)
    (left SEQUENTIAL-FLOW)
    (left FAN-OUT))
      
   (error
    (λ (tok-ok? tok-name tok-value start-pos end-pos)
      (define error-msg
        (format "Parse error near '~a' (token type: ~a) at position ~a and ~a."
                tok-value
                tok-name
                start-pos
                end-pos))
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
     [() (llm-md-file '())]
     [(message-list) (llm-md-file $1)])

    ;; Message List.
    (message-list
     [(message) (list $1)]
     [(message-list message) (append $1 (list $2))])
    ;; Message.
    (message
     [(agent-chain delimiter message-content delimiter)
      (message $1 $3)]
     [(agent-chain delimiter)
      (message $1 '())])
    ;; Delimiter (double newline).
    (delimiter
     [(NEWLINE NEWLINE) (void)])
    ;; Agent Chain.
    (agent-chain
     [(agent-element) (agent-chain (list $1))]
     [(agent-chain operation agent-element)
      (agent-chain (combine-agent-elements $1 $2 $3))])
    ;; Agent Element.
    (agent-element
     [(agent) (agent-element $1 #f)]
     [(LEFT-PAREN agent-chain RIGHT-PAREN)
      (agent-element $2 #f)])
    ;; Agent.
    (agent
     [(agent-id) (agent $1)]
     [(terminator) (terminator $1)])
    ;; Agent Identifier.
    (agent-id
     [(AGENT-IDENTIFIER) (agent-id $1)])
    ;; Terminator.
    (terminator
     [(TERMINATOR) (terminator)])
    ;; Operation.
    (operation
     [(FAN-OUT) (operation 'fan-out)]
     [(SEQUENTIAL-FLOW) (operation 'sequential)]
     [(FAN-IN) (operation 'fan-in)])
    ;; Message Content.
    (message-content
     [() '()]
     [(message-content message-content-item) (append $1 (list $2))])
    ;; Message Content Item.
    (message-content-item
     [(TEXT) (text-content (extract-value $1))]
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
     [(TEXT) $1]
     [() #f])
    ;; uri
    (uri
     [(TEXT) $1])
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
     [(shell-command) $1]
     [(variable-operation) $1]
     [(PENDING-RESPONSE) (pending-response)])
    ;; Shell Command.
    (shell-command
     [(shell-definition SHELL-COMMAND-SEPARATOR shell-command-content)
      (shell-command $1 $3)])
    ;; Shell Definition.
    (shell-definition
     [(VARIABLE-START shell-name) $2]
     [() #f])
    ;; Shell Name.
    (shell-name
     [(TEXT) $1])
    ;; Shell Command Content.
    (shell-command-content
     [(command-text-items) (string-append* $1)])
    ;; Command Text Items.
    (command-text-items
     [(command-text-item) (list $1)]
     [(command-text-items command-text-item) (append $1 (list $2))])
    ;; Command Text Item.
    (command-text-item
     [(TEXT) $1]
     [(PENDING-RESPONSE) (pending-response)]
     [(llm-md-command) $1])
    ;; Variable Operation.
    (variable-operation
     [(VARIABLE-START variable-name optional-variable-value)
      (variable-operation $2 $3)])
    ;; Variable Name.
    (variable-name
     [(TEXT) $1])
    ;; Optional Variable Value.
    (optional-variable-value
     [(variable-value) $1]
     [() #f])
    ;; Variable Value.
    (variable-value
     [(string-value) $1]
     [(number-value) $1]
     [(boolean-value) $1]
     [(PENDING-RESPONSE) (pending-response)]
     [(llm-md-command) $1])
    ;; String Value.
    (string-value
     [(TEXT) $1])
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

;; @brief Combines agent elements based on the operation.
;; @param [left agent-chain?] The left agent chain.
;; @param [op operation?] The operation.
;; @param [right agent-element?] The right agent element.
;; @return [agent-chain?] Returns the combined agent chain.

(define (combine-agent-elements left-chain op right-element)
  ;; Merge the left chain with the right element based on the operation.
  (agent-chain
   (append (agent-chain-elements left-chain)
           (list (agent-element (agent-element-agent right-element) op)))))

;; @brief Helper function to create a list of strings.
;; @param [lst (listof string?)] The list of strings.
;; @return [string?] The concatenated string.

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
  (check-equal? end-pos 0)
  ;; Additional tests can be added here.
  )
