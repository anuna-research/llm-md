#lang racket

;; @file lexer.rkt
;; @brief Defines the LLM-MD lexer based on the updated grammar.
;; Converts input text into a stream of tokens for the parser.

(require parser-tools/lex
         (prefix-in : parser-tools/lex-sre) ; Import SRE syntax with ':' prefix
         racket/contract
         racket/string
         racket/port)

(provide
 (contract-out
  [llm-md-lexer (-> input-port? (-> position-token?))])
 syntax-tokens
 value-tokens)

;; Define empty syntax tokens (tokens without associated values)
(define-empty-tokens syntax-tokens
  (NEWLINE AGENT-SEPARATOR FAN-OUT-SEPARATOR BALANCED-TARGET-SEPARATOR
   LINK-START LINK-END IMAGE-START COMMAND-START COMMAND-END FORCE-MODIFIER
   LEFT-PAREN RIGHT-PAREN COMMENT-START ESCAPED-TEXT-START ESCAPED-TEXT-END
   VARIABLE-OP PENDING-RESPONSE MESSAGE-TERMINATOR WHITESPACE
   DOLLAR AT-SIGN EOF))

;; Define value tokens (tokens associated with values)
(define-tokens value-tokens
  (TEXT QUOTED-TEXT NUMBER BOOLEAN IDENTIFIER))

;; @brief Creates a lexer function that reads from the input port and returns tokens.
;; @param [input-port input-port?] The input port to read from.
;; @return [-> position-token?] A function that returns the next token with position info.
(define (llm-md-lexer input-port)
  ;; Define abbreviations for character classes using SRE syntax
  (define-lex-abbrevs
    ;; Matches any uppercase letters
    [upper-case-letter (:/ #\A #\Z)]
    ;; Matches any lowercase letters
    [lower-case-letter (:/ #\a #\z)]
    ;; Matches any letter (uppercase or lowercase)
    [letter (:or upper-case-letter lower-case-letter)]
    ;; Matches any digit
    [digit (:/ #\0 #\9)]
    ;; Matches letters, digits, or underscore
    [word-char (:or letter digit #\_)]
    ;; Matches space or tab characters
    [space-char (:or #\space #\tab)]
    ;; Matches newline or return characters
    [newline-char (:or #\newline #\return)]
    ;; Escape sequences for strings
    [escape-seq (:seq "\\" any-char)]
    ;; Characters allowed inside double-quoted strings
    [string-char (:or (:~ (:or "\"" "\\")) escape-seq)]
    ;; Characters allowed inside single-line TEXT tokens
    [text-char (:~ newline-char)])

  ;; Define the lexer
  (define the-lexer
    ((lexer-src-pos
      ;; Ignore whitespace
      [(:+ space-char) (the-lexer)]
      ;; Newlines
      [(:or "\n" "\r\n" "\r") (token-NEWLINE)]
      ;; Agent separators
      [">>>" (token-AGENT-SEPARATOR)]
      [">>=" (token-FAN-OUT-SEPARATOR)]
      ["=>>" (token-BALANCED-TARGET-SEPARATOR)]
      ;; Punctuation and symbols
      ["(" (token-LEFT-PAREN)]
      [")" (token-RIGHT-PAREN)]
      ["[" (token-LINK-START)]
      ["](" (token-LINK-END)]
      ["![" (token-IMAGE-START)]
      ["{{" (token-COMMAND-START)]
      ["}}" (token-COMMAND-END)]
      ["!!" (token-FORCE-MODIFIER)]
      [";;" (token-COMMENT-START)]
      ["```" (token-ESCAPED-TEXT-START)]
      ["```" (token-ESCAPED-TEXT-END)]
      ["@" (token-VARIABLE-OP)]
      ["??" (token-PENDING-RESPONSE)]
      ["_" (token-MESSAGE-TERMINATOR)]
      ["$" (token-DOLLAR)]
      ["@" (token-AT-SIGN)]
      ;; Boolean literals
      [(:or "true" "false")
       (token-BOOLEAN (string=? lexeme "true"))]
      ;; Numbers (integer and float)
      [(:or (:seq (:? "-") (:+ digit) "." (:+ digit))
            (:seq (:? "-") (:+ digit)))
       (token-NUMBER (string->number lexeme))]
      ;; Quoted strings
      [(:seq "\"" (:* string-char) "\"")
       (token-QUOTED-TEXT (read-quoted-string lexeme))]
      ;; Identifiers
      [(:+ word-char)
       (token-IDENTIFIER lexeme)]
      ;; Text (any characters except control characters)
      [(:+ text-char)
       (token-TEXT lexeme)]
      ;; End of file
      [(eof) (token-EOF)]
      ) input-port))
  ;; The lexer function
  (lambda ()
    (define token (the-lexer))
    token))

;; @brief Reads and unescapes a quoted string.
;; @param [str string?] The string to process.
;; @return [string?] The unescaped string without quotes.
;; @note Assumes that the input string starts and ends with double quotes.
(define (read-quoted-string str)
  ;; Remove the starting and ending quotes
  (define content (substring str 1 (sub1 (string-length str))))
  ;; Process escape sequences
  (string-replace content "\\\"" "\""))
