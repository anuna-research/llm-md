#lang racket

(require parser-tools/lex
         (prefix-in : parser-tools/lex-sre))

(provide llm-md-lexer syntax-tokens value-tokens)

(define-empty-tokens syntax-tokens
  (NEWLINE AGENT-SEPARATOR CONTEXT-SEPARATOR YAML-SEPARATOR 
   LINK-START LINK-END IMAGE-START IMAGE-END
   FILE-INSERTION-START FILE-INSERTION-END
   RECURSIVE-FILE-INSERTION-START RECURSIVE-FILE-INSERTION-END
   SHELL-COMMAND-START SHELL-COMMAND-END
   COMMENT-START ESCAPED-TEXT-START ESCAPED-TEXT-END
   FUTURE-RESPONSE-START FUTURE-RESPONSE-END
   YAML-LIST-ITEM EOF))

(define-tokens value-tokens (TEXT))

(define llm-md-lexer
  (lexer
   [(:or "\n" "\r\n") (token-NEWLINE)]
   [(:+ (:or #\space #\tab)) (llm-md-lexer input-port)]  ; Skip whitespace
   ["context >>>" (token-CONTEXT-SEPARATOR)]
   [">>>" (token-AGENT-SEPARATOR)]
   [":" (token-YAML-SEPARATOR)]
   ["[" (token-LINK-START)]
   ["](" (token-LINK-END)]
   ["![" (token-IMAGE-START)]
   ["{{" (token-FILE-INSERTION-START)]
   ["}}" (token-FILE-INSERTION-END)]
   ["{{!!" (token-RECURSIVE-FILE-INSERTION-START)]
   ["{{$" (token-SHELL-COMMAND-START)]
   ["{{?? |" (token-FUTURE-RESPONSE-START)]
   [";;" (token-COMMENT-START)]
   ["```" (token-ESCAPED-TEXT-START)]
   ["```" (token-ESCAPED-TEXT-END)]
   ["- " (token-YAML-LIST-ITEM)]
   [(eof) (token-EOF)]
   [(:+ (:~ #\newline #\return #\space #\tab))
    (token-TEXT (string-trim lexeme))]))
