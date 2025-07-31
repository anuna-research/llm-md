### context >>>
system = "You are an expert racket lang programmer."
lang = "llm-md"
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
lexer = "./src/parser/lexer.rkt

### user >>>

Is there a way to return multiple tokens from a lexer rule?

At the moment, one of my rules is swallowing too many tokens;

   ;; Match "### user" precisely (case-insensitive)
   [(:: bol "###" (:+ whitespace-char) 
         (:or "user" "User" "USER")
         (:* whitespace-char)
         (:? (:: (:or ">>>" ">>=" "=>>") (:* whitespace-char))))
    (begin
      (set! current-message-type 'user)
      (set! in-agent-chain-mode? #t)
      (printf "Lexer: Found user message\n")
      (token-MESSAGE-DELIMITER))]
      
      
in {{@lexer}}

IF I can somehow return multiple tokens, it would be ok.

Here are the docs for reference

[lexer docs](https://docs.racket-lang.org/parser-tools/Lexers.html)

