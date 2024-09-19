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
   (error (lambda args
            (define tok-ok? (and (>= (length args) 1) (first args)))
            (define tok-name (and (>= (length args) 2) (second args)))
            (define tok-value (and (>= (length args) 3) (third args)))
            (define start-pos (and (>= (length args) 4) (fourth args)))
            (define end-pos (and (>= (length args) 5) (fifth args)))
            (error 'llm-md-parser
                   "Parse error near ~a (token type: ~a) at position ~a:~a"
                   tok-value
                   tok-name
                   (if (position? start-pos) (position-line start-pos) 'unknown)
                   (if (position? start-pos) (position-col start-pos) 'unknown))))
   (grammar
    (llm-md-file
     [(messages) (llm-md-file $1)])

    (messages
     [() '()]
     [(message messages) (cons $1 $2)])

    (message
     [(agent-message) $1]
     [(context-message) $1])

    (agent-message
     [(agent-chain NEWLINE message-content)
      (agent-message $1 $3)])

    (agent-chain
     [(fan-out-chain) $1]
     [(sequential-chain) $1])

    (fan-out-chain
     [(agent-identifier FAN-OUT-SEPARATOR agent-list AGENT-SEPARATOR agent-identifier)
      (fan-out-chain $1 $3 $5)]
     [(agent-identifier FAN-OUT-SEPARATOR agent-list BALANCED-TARGET-SEPARATOR balanced-target-list)
      (fan-out-chain $1 $3 $5)])

    (sequential-chain
     [(agent-identifier AGENT-SEPARATOR agent-identifier)
      (sequential-chain (list $1 $3))]
     [(agent-identifier AGENT-SEPARATOR sequential-chain)
      (sequential-chain (cons $1 (sequential-chain-agents $3)))])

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
     [() '()]
     [(message-content-item message-content) (cons $1 $2)])

    (message-content-item
     [(TEXT) $1]
     [(link) $1]
     [(image) $1]
     [(llm-md-command) $1]
     [(comment) $1]
     [(escaped-text) $1])

    (context-message
     [(CONTEXT-SEPARATOR NEWLINE yaml-content)
      (context-message $3)])

    (yaml-content
     [(yaml-mapping) (yaml-content $1)])

    (yaml-document
     [(yaml-node) $1])

    (yaml-node
     [(yaml-scalar) $1]
     [(yaml-mapping) $1]
     [(yaml-sequence) $1])

    (yaml-scalar
     [(TEXT) (yaml-string $1)]
     [(TEXT WHITESPACE yaml-scalar) (yaml-string (string-append $1 " " (yaml-string-value $3)))]
     [(TEXT NEWLINE WHITESPACE yaml-scalar) (yaml-string (string-append $1 "\n" (yaml-string-value $4)))]
     [(NUMBER) (yaml-number $1)]
     [(BOOLEAN) (yaml-boolean $1)]
     [(NULL) (yaml-null)])

    (yaml-string
     [(TEXT) (yaml-string $1)]
     [(quoted-string) $1]
     [(multi-line-string) $1])

    (quoted-string
     [(TEXT TEXT) (yaml-string (string-append $1 " " $2))])

    (multi-line-string
     [(YAML-LITERAL-BLOCK NEWLINE indented-text)
      (yaml-multi-line-string 'literal $3)]
     [(YAML-FOLDED-BLOCK NEWLINE indented-text)
      (yaml-multi-line-string 'folded $3)])

    (yaml-value
     [(yaml-scalar) $1]
     [(YAML-LITERAL-BLOCK NEWLINE indented-text)
      (yaml-multi-line-string 'literal $3)]
     [(YAML-FOLDED-BLOCK NEWLINE indented-text)
      (yaml-multi-line-string 'folded $3)]
     [(yaml-flow-sequence) $1]
     [(yaml-flow-mapping) $1])
    
    (yaml-number
     [(NUMBER) (yaml-number $1)])

    (yaml-boolean
     [(BOOLEAN) (yaml-boolean $1)])

    (yaml-null
     [(NULL) (yaml-null)])

    (yaml-mapping
     [(yaml-block-map-entry) (yaml-mapping (list $1))]
     [(yaml-block-map-entry yaml-mapping) (yaml-mapping (cons $1 (yaml-mapping-entries $2)))])

    (yaml-block-mapping
     [(yaml-block-map-entry) (yaml-mapping (list $1))]
     [(yaml-block-map-entry yaml-block-mapping) (yaml-mapping (cons $1 (yaml-mapping-entries $2)))])

    (yaml-block-map-entry
     [(yaml-key YAML-SEPARATOR optional-whitespace yaml-value NEWLINE)
      (yaml-map-entry $1 $4)])

    (yaml-flow-mapping
     [(YAML-FLOW-MAP-START YAML-FLOW-MAP-END) (yaml-mapping '())]
     [(YAML-FLOW-MAP-START yaml-flow-map-entries YAML-FLOW-MAP-END) (yaml-mapping $2)]
     [(YAML-FLOW-MAP-START yaml-flow-map-entries) (yaml-mapping $2)]) ; Handle EOF

    (yaml-flow-map-entries
     [(yaml-key YAML-SEPARATOR yaml-value) (list (yaml-map-entry $1 $3))]
     [(yaml-key YAML-SEPARATOR yaml-value YAML-COMMA yaml-flow-map-entries)
      (cons (yaml-map-entry $1 $3) $5)])

    (yaml-flow-map-entry
     [(yaml-scalar YAML-SEPARATOR yaml-node) (yaml-map-entry (yaml-key (yaml-string-value $1)) $3)])

    (yaml-sequence
     [(yaml-block-sequence) $1]
     [(yaml-flow-sequence) $1])

    (yaml-block-sequence
     [(yaml-block-seq-entry) (yaml-sequence (list $1))]
     [(yaml-block-seq-entry yaml-block-sequence) (yaml-sequence (cons $1 (yaml-sequence-items $2)))])

    (yaml-block-seq-entry
     [(YAML-BLOCK-SEQ-START optional-whitespace yaml-node NEWLINE)
      $3])

    (yaml-flow-sequence
     [(YAML-FLOW-SEQ-START YAML-FLOW-SEQ-END) (yaml-sequence '())]
     [(YAML-FLOW-SEQ-START yaml-flow-seq-items YAML-FLOW-SEQ-END) (yaml-sequence $2)]
     [(YAML-FLOW-SEQ-START yaml-flow-seq-items) (yaml-sequence $2)]) ; Handle EOF

    (yaml-flow-seq-items
     [(yaml-value) (list $1)]
     [(yaml-value YAML-COMMA yaml-flow-seq-items) (cons $1 $3)])


    (yaml-flow-seq-entries
     [() '()]
     [(yaml-node) (list $1)]
     [(yaml-node YAML-COMMA yaml-flow-seq-entries) (cons $1 $3)])

    (yaml-key
     [(TEXT) (yaml-key $1)])

    (optional-whitespace
     [() (void)]
     [(WHITESPACE) (void)])

    (indented-text
     [(WHITESPACE TEXT NEWLINE) (list $2)]
     [(WHITESPACE TEXT NEWLINE indented-text) (cons $2 $4)]
     [(WHITESPACE TEXT WHITESPACE indented-text) (cons (string-append $2 " " (car $4)) (cdr $4))])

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
    )))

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
(define (parse-llm-md input-port)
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
