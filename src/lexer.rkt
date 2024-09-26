#lang racket

(require parser-tools/lex
         (prefix-in : parser-tools/lex-sre) ; Import SRE syntax with ':' prefix
         racket/contract
         racket/string
         racket/port)

(provide
 (contract-out
  [llm-md-lexer (-> input-port? (-> token?))]) ; Lexer returns a function that produces tokens
 syntax-tokens
 value-tokens)

;; Define empty syntax tokens
(define-empty-tokens syntax-tokens
  (NEWLINE AGENT-SEPARATOR CONTEXT-SEPARATOR FAN-OUT-SEPARATOR BALANCED-TARGET-SEPARATOR
           AGENT_MESSAGE_START
           LINK-START LINK-END IMAGE-START IMAGE-END
           COMMAND-START COMMAND-END FORCE-MODIFIER LEFT-PAREN RIGHT-PAREN
           COMMENT-START ESCAPED-TEXT-START ESCAPED-TEXT-END
           VARIABLE-OP PENDING-RESPONSE MESSAGE-TERMINATOR
           WHITESPACE

           ;; EOF token
           EOF))

;; Define value tokens
(define-tokens value-tokens
  (TEXT QUOTED-TEXT MULTI_LINE_STRING NUMBER BOOLEAN TOML_CONTENT))

(define in-toml? (make-parameter #f))

;; The main lexer function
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
    [newline-char (:or #\newline #\return)])

  ;; Function to read TOML content until a new section is detected
  (define (read-toml-content)
    (define builder (open-output-string))
    (let loop ()
      (define start-pos (file-position input-port))
      (define line (read-line input-port 'any))
      (printf "Processing line: ~a\n" line)
      (if (eof-object? line)
          (begin
            (in-toml? #f)
            (token-TOML_CONTENT (get-output-string builder)))
          (if (line-matches-section-start? line)
              (begin
                ;; Set the input port back to the start of this line
                ;; Replace set-file-position! with file-position
                (file-position input-port start-pos) ; Corrected line
                (in-toml? #f)
                (token-TOML_CONTENT (get-output-string builder)))
              (begin
                (displayln line builder)
                (loop))))))

  ;; Helper function to check if a line matches the start of a new section
  (define (line-matches-section-start? line)
    (or
     ;; Match 'context >>>' lines
     (regexp-match? #px"^\\s*context\\s*>>>\\s*$" line)
     ;; Match agent message start lines
     (regexp-match? #px"^\\s*(?:[\\w ]+\\s*)?>>>.*$" line)))

  ;; Define the lexer
  (define the-lexer
    ((lexer-src-pos
      ;; Regular Lexer Rules

      ;; Ignore whitespace
      [(:+ space-char) (return-without-pos (the-lexer))]

      [(:or "\n" "\r\n" "\r") (token-NEWLINE)]

      ;; Match the context separator and switch to TOML mode
      [(:seq (:* space-char) "context >>>")
       (begin
         (in-toml? #t)
         (token-CONTEXT-SEPARATOR))]

      ;; Match agent message start lines
      [(:seq
        (:* space-char)
        (:* (:or word-char space-char))
        (:* space-char)
        ">>>"
        (:* (:~ newline-char))) ; Match any characters until the end of the line
       (token-AGENT_MESSAGE_START lexeme)]

      ;; Match various symbols and tokens
      [">>>" (token-AGENT-SEPARATOR)]
      [">>=" (token-FAN-OUT-SEPARATOR)]
      ["=>>" (token-BALANCED-TARGET-SEPARATOR)]

      ;; Match parentheses
      ["(" (token-LEFT-PAREN)]
      [")" (token-RIGHT-PAREN)]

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

      ;; Match multi-line strings
      [(:seq "\"\"\"" (:* (:or (:~ "\"") (:seq "\"" (:~ "\"")) (:seq "\"\"" (:~ "\"")))) "\"\"\"")
       (token-MULTI_LINE_STRING (substring lexeme 3 (- (string-length lexeme) 3)))]

      ;; Match boolean literals
      [(:or "true" "false")
       (token-BOOLEAN (string=? lexeme "true"))]

      ;; Match numbers (integers and decimals)
      [(:or (:seq (:? "-") (:+ digit) "." (:+ digit))
            (:seq (:? "-") (:+ digit)))
       (token-NUMBER (string->number lexeme))]

      ;; Match quoted strings
      [(:seq "\"" (:* (:or (:~ "\"") (:seq "\\" any-char))) "\"")
       (token-QUOTED-TEXT (substring lexeme 1 (sub1 (string-length lexeme))))]

      ;; Match agent identifiers as TEXT tokens (adjust if necessary)
      [(:+ (:or word-char space-char))
       (token-TEXT (string-trim lexeme))]  ; Trim leading/trailing spaces
      
      ;; Match text (any characters except newline)
      [(:+ (:~ newline-char))
       (token-TEXT lexeme)]
      
      ;; End of file
      [(eof) (token-EOF)]
      ) input-port))

  ;; The lexer function
  (lambda ()
    (let ([token (if (in-toml?)
                     (read-toml-content)
                     (the-lexer))])
      (printf "Lexer returned token: ~a\n" token)
      token)))
