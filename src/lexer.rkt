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
  (NEWLINE AGENT-SEPARATOR FAN-OUT-SEPARATOR BALANCED-TARGET-SEPARATOR
   CONTEXT-SEPARATOR YAML-SEPARATOR LINK-START LINK-END IMAGE-START IMAGE-END
   COMMAND-START COMMAND-END FORCE-MODIFIER LEFT-PAREN RIGHT-PAREN
   COMMENT-START ESCAPED-TEXT-START ESCAPED-TEXT-END
   YAML-LIST-ITEM VARIABLE-OP PENDING-RESPONSE MESSAGE-TERMINATOR EOF
   WHITESPACE
   ;; YAML-related tokens
   YAML-FLOW-MAP-START YAML-FLOW-MAP-END
   YAML-FLOW-SEQ-START YAML-FLOW-SEQ-END
   YAML-BLOCK-SEQ-START YAML-LITERAL-BLOCK YAML-FOLDED-BLOCK
   YAML-COMMA YAML-ANCHOR YAML-ALIAS))

;; Define value tokens
(define-tokens value-tokens
  (TEXT NUMBER BOOLEAN NULL))

;; @brief Lexer for LLM-MD files
;; @param input-port The input port to read from
;; @return A token or symbol representing the next lexical unit
(define llm-md-lexer
  (lexer
   [(:or "\n" "\r\n") (token-NEWLINE)]
   [(:+ (:or #\space #\tab)) (token-WHITESPACE)]
   ["context >>>" (token-CONTEXT-SEPARATOR)]
   [">>>" (token-AGENT-SEPARATOR)]
   [">>=" (token-FAN-OUT-SEPARATOR)]
   ["=>>" (token-BALANCED-TARGET-SEPARATOR)]
   [":" (token-YAML-SEPARATOR)]
   ["[" (if (regexp-match? #px"^\\[\\s*[^\\]]+\\]\\(" input-port)
            (token-LINK-START)
            (token-YAML-FLOW-SEQ-START))]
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
   ["- " (token-YAML-BLOCK-SEQ-START)]
   ["@" (token-VARIABLE-OP)]
   ["??" (token-PENDING-RESPONSE)]
   ["_" (token-MESSAGE-TERMINATOR)]
   ;; New YAML-related lexer rules
   ["{" (token-YAML-FLOW-MAP-START)]
   ["}" (token-YAML-FLOW-MAP-END)]
   ["[" (token-YAML-FLOW-SEQ-START)]
   ["]" (token-YAML-FLOW-SEQ-END)]
   ["|" (token-YAML-LITERAL-BLOCK)]
   [">" (token-YAML-FOLDED-BLOCK)]
   ["," (token-YAML-COMMA)]
   ["&" (token-YAML-ANCHOR)]
   ["*" (token-YAML-ALIAS)]
   [(:seq (:+ (:/ "0" "9")) ":" (:+ (:/ "0" "9")))
    (token-TEXT lexeme)]
   [(:or (:seq (:? "-") (:+ (:/ "0" "9")) "." (:+ (:/ "0" "9")))
         (:seq (:? "-") (:+ (:/ "0" "9"))))
    (token-NUMBER (string->number lexeme))]
   [(:or "true" "false")
    (token-BOOLEAN (string=? lexeme "true"))]
   ["null" (token-NULL)]
   [(:+ (:~ #\newline #\return #\space #\tab #\{ #\} #\[ #\] #\, #\: #\| #\>))
    (token-TEXT lexeme)]
   [(eof) (token-EOF)]))
