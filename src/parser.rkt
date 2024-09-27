#lang racket

;; @file parser.rkt
;; @brief Defines the LLM-MD parser based on the updated grammar.
;; Parses LLM-MD files and constructs an abstract syntax tree (AST) representing the structure.

(require parser-tools/yacc
         parser-tools/lex
         racket/contract
         racket/exn
         (prefix-in : parser-tools/lex-sre)
         "lexer.rkt"
         "ast.rkt"
         "tokens.rkt")

(provide
 (contract-out
  [parse-llm-md (-> input-port?
                    (values llm-md-file? exact-nonnegative-integer? exact-nonnegative-integer?))])
 exn:fail:llm-md
 exn:fail:llm-md?)

;; @struct exn:fail:llm-md
;; @extensible exn:fail:syntax
;; @field [token any/c] The token causing the failure.
;; @field [start-pos position?] The starting position of the token.
;; @field [end-pos position?] The ending position of the token.
;; @brief Custom exception structure for LLM-MD parser errors.
(define-struct (exn:fail:llm-md exn:fail:syntax)
  ([token]
   [start-pos]
   [end-pos])
  #:transparent)

;; @brief Parses an LLM-MD file from the given input port.
;; @param [input-port input-port?] The input port to read from.
;; @return [values llm-md-file? exact-nonnegative-integer? exact-nonnegative-integer?]
;;         Returns the parsed AST and start/end positions.
(define/contract (parse-llm-md input-port)
  (-> input-port? (values llm-md-file? exact-nonnegative-integer? exact-nonnegative-integer?))
  ;; Ensure that line counting is enabled on the input port
  (port-count-lines! input-port)
  (define lexer (llm-md-lexer input-port))  ;; Use the lexer directly
  ;; Parse the input using the LLM-MD parser
  (define parse-result
    (llm-md-parser lexer))
  (define end-pos (file-position input-port))
  ;; Verify that the result is an llm-md-file struct
  (if (llm-md-file? parse-result)
      (values parse-result 0 0)  ;; Adjust start and end positions as needed
      (error 'parse-llm-md "Parser did not return an llm-md-file struct")))

;; @brief Defines the LLM-MD parser based on the updated grammar.
(define llm-md-parser
  (parser
   (start llm-md-file)
   (end EOF)
   (tokens value-tokens syntax-tokens)
   (src-pos)
   ;; Precedence declarations (if needed)
   (precs
    (left AGENT-SEPARATOR FAN-OUT-SEPARATOR BALANCED-TARGET-SEPARATOR))
   ;; Error handling for the parser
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
        tok-value
        start-pos
        end-pos))))
   ;; Grammar rules
   (grammar
    ;; LLM-MD File
    (llm-md-file
     [(message-list) (llm-md-file $1)])
    ;; Message List
    (message-list
     [(message) (list $1)]
     [(message-list message) (append $1 (list $2))])
    ;; Message
    (message
     [(agent-chain delimiter message-content)
      (message $1 $3)]
     [(agent-chain delimiter)
      (message $1 '())])
    ;; Delimiter (double newline)
    (delimiter
     [(NEWLINE NEWLINE) (void)])
    ;; Agent Chain
    (agent-chain
     [(agent-element)]
     [(agent-chain operation agent-element)
      (combine-agent-elements $1 $2 $3)])
    ;; Agent Element
    (agent-element
     [(agent) $1]
     [(LEFT-PAREN agent-chain RIGHT-PAREN) $2])
    ;; Agent
    (agent
     [(agent-id) (agent $1)]
     [(terminator) (terminator)])
    ;; Agent Identifier (renamed to avoid conflict)
    (agent-id
     [(IDENTIFIER) (agent-identifier $1)])
    ;; Operation
    (operation
     [(FAN-OUT-SEPARATOR) (operation 'fan-out)]
     [(AGENT-SEPARATOR) (operation 'sequential)]
     [(BALANCED-TARGET-SEPARATOR) (operation 'fan-in)])
    ;; Terminator
    (terminator
     [(MESSAGE-TERMINATOR) (terminator)])
    ;; Message Content
    (message-content
     [(message-content-items) $1]
     [() '()])
    ;; Message Content Items
    (message-content-items
     [(message-content-item)]
     [(message-content-item message-content-items) (cons $1 $2)])
    ;; Message Content Item
    (message-content-item
     [(TEXT) (text-content $1)]
     [(link) $1]
     [(image) $1]
     [(llm-md-command) $1]
     [(comment) $1]
     [(escaped-text) $1]
     [(NEWLINE) (newline-content)])
    ;; Link
    (link
     [(LINK-START TEXT LINK-END URI optional-title RIGHT-PAREN)
      (link $2 $4 $5)])
    ;; Image
    (image
     [(IMAGE-START TEXT LINK-END URI optional-title RIGHT-PAREN)
      (image $2 $4 $5)])
    ;; Optional Title
    (optional-title
     [(QUOTED-TEXT) $1]
     [() #f])
    ;; URI
    (URI
     [(TEXT) $1])
    ;; LLM-MD Command
    (llm-md-command
     [(COMMAND-START force-modifier command-content COMMAND-END)
      (llm-md-command $2 $3)])
    ;; Force Modifier
    (force-modifier
     [(FORCE-MODIFIER) #t]
     [() #f])
    ;; Command Content
    (command-content
     [(shell-command) $1]
     [(variable-operation) $1]
     [(PENDING-RESPONSE) (pending-response)])
    ;; Shell Command
    (shell-command
     [(shell-definition DOLLAR shell-command-content)
      (shell-command $1 $3)])
    ;; Shell Definition
    (shell-definition
     [(AT-SIGN shell-name) $2]
     [() #f])
    ;; Shell Name
    (shell-name
     [(IDENTIFIER) $1])
    ;; Shell Command Content
    (shell-command-content
     [(command-text-items)
      (string-append* $1)])
    ;; Command Text Items
    (command-text-items
     [(command-text-item)]
     [(command-text-item command-text-items) (cons $1 $2)])
    ;; Command Text Item
    (command-text-item
     [(TEXT) $1]
     [(PENDING-RESPONSE) (pending-response)]
     [(llm-md-command) $1])
    ;; Variable Operation
    (variable-operation
     [(VARIABLE-OP variable-name optional-variable-value)
      (variable-operation $2 $3)])
    ;; Variable Name
    (variable-name
     [(IDENTIFIER) $1])
    ;; Optional Variable Value
    (optional-variable-value
     [variable-value]
     [() #f])
    ;; Variable Value
    (variable-value
     [(string-value) $1]
     [(number-value) $1]
     [(boolean-value) $1]
     [(PENDING-RESPONSE) (pending-response)]
     [(llm-md-command) $1])
    ;; String Value
    (string-value
     [(QUOTED-TEXT) $1])
    ;; Number Value
    (number-value
     [(NUMBER) $1])
    ;; Boolean Value
    (boolean-value
     [(BOOLEAN) $1])
    ;; Comment
    (comment
     [(COMMENT-START TEXT NEWLINE) (comment $2)])
    ;; Escaped Text
    (escaped-text
     [(ESCAPED-TEXT-START TEXT ESCAPED-TEXT-END)
      (escaped-text $2)])
    )))

;; Helper Functions for Parser Actions

;; @brief Combines agent elements based on the operation.
;; @param [left any/c] The left agent or chain.
;; @param [op operation?] The operation.
;; @param [right any/c] The right agent or chain.
;; @return [agent-chain?] Returns the combined agent chain.
(define (combine-agent-elements left op right)
  (case (operation-type op)
    [('fan-out)
     (fan-out-chain left (list right))]
    [('sequential)
     (sequential-chain (append (agent-chain-agents left)
                               (agent-chain-agents right)))]
    [('fan-in)
     (fan-in-chain (if (agent-chain? left)
                       (agent-chain-agents left)
                       (list left))
                   right)]
    [else (error 'combine-agent-elements "Unknown operation type: ~a" (operation-type op))]))

;; @brief Extracts agents from an agent chain.
;; @param [chain any/c] The agent chain or agent element.
;; @return [listof agent-element?] A list of agent elements.
(define (agent-chain-agents chain)
  (cond
    [(sequential-chain? chain) (sequential-chain-agents chain)]
    [(agent-element? chain) (list chain)]
    [else (error 'agent-chain-agents "Expected an agent chain or agent element, got: ~a" chain)]))

;; The following function is needed to allow `append` to work correctly in `combine-agent-elements`.
;; If `left` or `right` are single agent elements, we convert them to lists.
(define (agent-element->list elem)
  (if (agent-element? elem)
      (list elem)
      elem))
