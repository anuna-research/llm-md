#lang racket

(require parser-tools/lex
         (prefix-in : parser-tools/lex-sre)
         racket/contract)

(provide
 (contract-out
  [llm-md-lexer (-> input-port? (or/c token? symbol?))])
 syntax-tokens
 value-tokens)

;; Define empty syntax tokens
(define-empty-tokens syntax-tokens
  (NEWLINE AGENT-SEPARATOR CONTEXT-SEPARATOR FAN-OUT-SEPARATOR BALANCED-TARGET-SEPARATOR
           AGENT_MESSAGE_START TOML_CONTENT
           LINK-START LINK-END IMAGE-START IMAGE-END
           COMMAND-START COMMAND-END FORCE-MODIFIER LEFT-PAREN RIGHT-PAREN
           COMMENT-START ESCAPED-TEXT-START ESCAPED-TEXT-END
           VARIABLE-OP PENDING-RESPONSE MESSAGE-TERMINATOR
           WHITESPACE

           ;; EOF token
           EOF))

;; Define value tokens
(define-tokens value-tokens
  (TEXT QUOTED-TEXT MULTI_LINE_STRING NUMBER BOOLEAN))

(define in-toml (make-parameter #f))

;; @brief Reads TOML content until an agent message is encountered
;; @param input-port The input port to read from
;; @return A TOML_CONTENT token with the collected TOML content
(define (read-toml-content input-port)
  (define builder (current-output-port))
  (let loop ((start-pos (file-position input-port)))
    (let ((line (read-line input-port 'any)))
      (cond
        [(eof-object? line)
         (in-toml #f)
         (token-TOML_CONTENT (get-output-string builder))]
        [(regexp-match #px"^\\s*\\w[\\w\\s]*>>>\\s*$" line)
         ;; Push back line
         (file-position input-port start-pos)
         (in-toml #f)
         (token-TOML_CONTENT (get-output-string builder))]
        [else
         (displayln line builder)
         (loop (file-position input-port))]))))

;; @brief Lexer for LLM-MD files
;; @param input-port The input port to read from
;; @return A token or symbol representing the next lexical unit
(define (llm-md-lexer input-port)
  (if (in-toml)
      (read-toml-content input-port)
      (lexer
       [(:or "\n" "\r\n") (token-NEWLINE)]
       [(:+ (:or #\space #\tab)) (token-WHITESPACE)]
       ["context >>>"
        (begin
          (in-toml #t)
          (token-CONTEXT-SEPARATOR))]
       ;; Match agent message start lines
       [(:seq (:* (:or #\space #\tab))
              (:* (:or (:& #\w) #\s))  ; agent identifier with possible spaces
              (:* (:or #\space #\tab)) ">>>")
        (token-AGENT_MESSAGE_START lexeme)]
       [">>>" (token-AGENT-SEPARATOR)]
       [">>=" (token-FAN-OUT-SEPARATOR)]
       ["=>>" (token-BALANCED-TARGET-SEPARATOR)]
       ["](" (token-LINK-END)]
       ["![" (token-IMAGE-START)]
       ["{{" (token-COMMAND-START)]
       ["}}" (token-COMMAND-END)]
       ["!!" (token-FORCE-MODIFIER)]
       ["(" (token-LEFT-PAREN)]
       [")" (token-RIGHT-PAREN)]
       [";;" (token-COMMENT-START)]
       ["```" (token-ESCAPED-TEXT-START)]
       ["```" (token-ESCAPED-TEXT-END)]
       ["@" (token-VARIABLE-OP)]
       ["??" (token-PENDING-RESPONSE)]
       ["_" (token-MESSAGE-TERMINATOR)]
       [(:seq "\"\"\"" (:* (:or (:~ "\"") (:seq "\"" (:~ "\"")) (:seq "\"\"" (:~ "\"")))) "\"\"\"")
        (token-MULTI_LINE_STRING (substring lexeme 3 (- (string-length lexeme) 3)))]
       [(:or "true" "false")
        (token-BOOLEAN (string=? lexeme "true"))]
       [(:or (:seq (:? "-") (:+ (:/ "0" "9")) "." (:+ (:/ "0" "9")))
             (:seq (:? "-") (:+ (:/ "0" "9"))))
        (token-NUMBER (string->number lexeme))]
       [(:seq "\"" (:* (:or (:~ "\"" "\\") (:seq "\\" any-char))) "\"")
        (token-QUOTED-TEXT (substring lexeme 1 (sub1 (string-length lexeme))))]
       [(:+ (:~ #\newline #\return #\space #\tab #\{ #\} #\[ #\] #\, #\= #\"))
        (token-TEXT lexeme)]
       [(eof) (token-EOF)])))
