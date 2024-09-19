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
   CONTEXT-SEPARATOR LINK-START LINK-END IMAGE-START IMAGE-END
   COMMAND-START COMMAND-END FORCE-MODIFIER LEFT-PAREN RIGHT-PAREN
   COMMENT-START ESCAPED-TEXT-START ESCAPED-TEXT-END
   VARIABLE-OP PENDING-RESPONSE MESSAGE-TERMINATOR EOF
   WHITESPACE
   ;; TOML-related tokens
   EQUALS LEFT-BRACKET RIGHT-BRACKET LEFT-BRACE RIGHT-BRACE
   COMMA DOT DOUBLE_LEFT_BRACKET COMMENT)) 

;; Define value tokens
(define-tokens value-tokens
  (TEXT QUOTED-TEXT MULTI_LINE_STRING NUMBER BOOLEAN))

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
   ["[" (token-LEFT-BRACKET)]
   ["]" (token-RIGHT-BRACKET)]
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
   ["=" (token-EQUALS)]
   ["{" (token-LEFT-BRACE)]
   ["}" (token-RIGHT-BRACE)]
   ["," (token-COMMA)]
   ["." (token-DOT)]
   ["[[" (token-DOUBLE_LEFT_BRACKET)]
   [(:seq "#" (:* (:~ #\newline))) (token-COMMENT)]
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
   [(eof) (token-EOF)]))

;; @brief Converts a string to a number if possible, otherwise returns the original string
;; @param str The input string
;; @return A number if the string can be converted, otherwise the original string
(define (string->number-or-string str)
  (let ([num (string->number str)])
    (if num num str)))
