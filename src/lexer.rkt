#lang racket

;; @file lexer.rkt
;; @brief Defines the LLM-MD lexer that converts input text into a stream of tokens for the parser.

(require parser-tools/lex
         (prefix-in : parser-tools/lex-sre)
         racket/contract
         racket/string
         racket/port)

(provide
 (contract-out
  [llm-md-lexer (-> (-> input-port? position-token?))]
  [read-quoted-string (-> string? string?)])
  syntax-tokens
  value-tokens)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tokens
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Define empty syntax tokens (tokens without associated values).

(define-empty-tokens syntax-tokens
  (NEWLINE AGENT-SEPARATOR FAN-OUT-SEPARATOR BALANCED-TARGET-SEPARATOR
   LINK-START LINK-END IMAGE-START COMMAND-START COMMAND-END FORCE-MODIFIER
   LEFT-PAREN RIGHT-PAREN COMMENT-START ESCAPED-TEXT-START ESCAPED-TEXT-END
   VARIABLE-OP PENDING-RESPONSE MESSAGE-TERMINATOR WHITESPACE
   DOLLAR AT-SIGN EOF))

;; Define value tokens (tokens associated with values).

(define-tokens value-tokens
  (TEXT QUOTED-TEXT NUMBER BOOLEAN IDENTIFIER))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Lexer Definition
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-lex-abbrevs
  [upper-case-letter (:/ #\A #\Z)]
  [lower-case-letter (:/ #\a #\z)]
  [letter (:or upper-case-letter lower-case-letter)]
  [digit (:/ #\0 #\9)]
  [word-char (:or letter digit #\_)]
  [space-char #\space]
  [tab-char #\tab]
  [newline-char (:or #\newline #\return)]
  [escape-seq (:seq "\\" any-char)]
  [string-char (:~ (:or "\"" "\\"))]
  [text-char (:~ newline-char)])


;; @brief Creates a lexer function that reads from the input port and returns tokens.
;; @param [input-port input-port?] The input port to read from.
;; @return [lexer?] A lexer function compatible with parser-tools.

(define (llm-md-lexer)
  (lexer-src-pos
      ;; Ignore whitespace.
      [(:+ (:or space-char tab-char)) (void)]
      ;; Newlines.
      [(:or "\n" "\r\n" "\r") (token-NEWLINE)]
      ;; Agent separators.
      [">>>" (token-AGENT-SEPARATOR)]
      [">>=" (token-FAN-OUT-SEPARATOR)]
      ["=>>" (token-BALANCED-TARGET-SEPARATOR)]
      ;; Punctuation and symbols.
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
      ["@" (token-AT-SIGN)]
      ["$" (token-DOLLAR)]
      ["_" (token-MESSAGE-TERMINATOR)]
      ;; Boolean literals.
      [(:or "true" "false") (token-BOOLEAN (string=? lexeme "true"))]
      ;; Numbers (integer and float).
      [(:or
        ;; Float: optional '-', digits, '.', digits
        (:seq (:? "-") (:+ digit) "." (:+ digit))
        ;; Integer: optional '-', digits
        (:seq (:? "-") (:+ digit)))
       (token-NUMBER (string->number lexeme))]
      ;; Quoted strings.
      [(:seq "\"" (:* string-char) "\"")
       (token-QUOTED-TEXT (read-quoted-string lexeme))]
      ;; Identifiers.
      [(:+ word-char) (token-IDENTIFIER lexeme)]
      ;; Text.
      [(:+ text-char) (token-TEXT lexeme)]
      ;; End of file.
      [(eof) (token-EOF)]))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Helper Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @brief Reads and unescapes a quoted string.
;; @param [str string?] The string to process.
;; @return [string?] The unescaped string without quotes.

(define (read-quoted-string str)
  ;; Remove the starting and ending quotes.
  (define content (substring str 1 (sub1 (string-length str))))
  ;; Process escape sequences.
  (string-replace content "\\\"" "\""))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Example Usage
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (define test-input "User >>> Assistant\nHello, world!\n")
  (define lexer (llm-md-lexer (open-input-string test-input)))
  (define tokens
    (let loop ([tok (lexer)] [acc '()])
      (if (eq? (token-name tok) 'EOF)
          (reverse acc)
          (loop (lexer) (cons tok acc)))))
  tokens) ; Should produce a list of tokens.
