#lang racket

(require "src/parser/lexer.rkt"
         parser-tools/lex)

;; Helper function to lex a string
(define (lex-string str)
  (let* ([ip (open-input-string str)]
         [lexer (llm-md-lexer)])
    (let loop ([tok (lexer ip)]
               [acc '()])
      (cond
        [(eq? (position-token-token tok) eof) (reverse acc)]
        [else (loop (lexer ip) (cons tok acc))]))))

;; Test URL in escaped text
(define test-input "```https://example.com```")
(define tokens (lex-string test-input))

(printf "Input: ~s\n" test-input)
(printf "Tokens: ~s\n"
        (map (lambda (t)
               (let ([tok (position-token-token t)])
                 (if (token? tok)
                     (list (token-name tok) (token-value tok))
                     tok)))
             tokens))

;; Test URL with markdown syntax in escaped text
(define test-input2 "```[link](https://example.com)```")
(define tokens2 (lex-string test-input2))

(printf "\nInput2: ~s\n" test-input2)
(printf "Tokens2: ~s\n"
        (map (lambda (t)
               (let ([tok (position-token-token t)])
                 (if (token? tok)
                     (list (token-name tok) (token-value tok))
                     tok)))
             tokens2))
