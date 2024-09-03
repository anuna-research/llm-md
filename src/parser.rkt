#lang racket

(require parser-tools/yacc
         parser-tools/lex
         racket/port
         (prefix-in : parser-tools/lex-sre)
         "lexer.rkt"
         "ast.rkt")

(provide parse-llm-md)

(struct position (offset line col) #:transparent)

(define (debug-log message . args)
  (printf "DEBUG: ~a~n" (apply format message args)))

(define llm-md-parser
  (parser
   (start llm-md-file)
   (end EOF)
   (tokens value-tokens syntax-tokens)

   (error (lambda (tok-ok? tok-name tok-value start-pos end-pos)
            (error 'llm-md-parser
                   "Parse error near ~a (token type: ~a) at position ~a:~a"
                   tok-value
                   tok-name
                   (position-line start-pos)
                   (position-col start-pos))))
   (grammar
    (llm-md-file
     [(messages) (begin (debug-log "Parsed complete file") (llm-md-file $1))])

    (messages
     [(message) (begin (debug-log "Parsed single message") (list $1))]
     [(message messages) (begin (debug-log "Parsed message with newline") (cons $1 $2))])
    
    (message
     [(context-message) (begin (debug-log "Parsed context message") $1)]
     [(agent-message) (begin (debug-log "Parsed agent message") $1)])
    
    (context-message
     [(CONTEXT-SEPARATOR NEWLINE yaml-content)
      (begin (debug-log "Parsed context message with YAML content") (context-message $3))])
    
    (yaml-content
     [(yaml-items) (begin (debug-log "Parsed YAML content") $1)])
    
    (yaml-items
     [() '()]
     [(yaml-item yaml-items) (begin (debug-log "Parsed YAML item") (cons $1 $2))]
     [(NEWLINE yaml-items) (begin (debug-log "Skipped empty line in YAML content") $2)])
    
    (yaml-item
     [(TEXT YAML-SEPARATOR TEXT)
      (begin (debug-log "Parsed YAML key-value pair: ~a: ~a" $1 $3) 
             (yaml-item $1 $3))]
     [(TEXT YAML-SEPARATOR NEWLINE yaml-value)
      (begin (debug-log "Parsed YAML key-value pair with multi-line value: ~a" $1) 
             (yaml-item $1 $4))]
     [(YAML-LIST-ITEM TEXT)
      (begin (debug-log "Parsed YAML list item: ~a" $2) 
             (yaml-item #f $2))])
    
    (yaml-value
     [(TEXT) (begin (debug-log "Parsed YAML value: ~a" $1) $1)]
     [(TEXT NEWLINE yaml-value) 
      (begin (debug-log "Parsed multi-line YAML value")
             (string-append $1 "\n" $3))])
    
    (agent-message
     [(agent-chain NEWLINE message-content)
      (begin (debug-log "Parsed agent message with content") (agent-message $1 $3))])
    
    (agent-chain
     [(TEXT AGENT-SEPARATOR TEXT) 
      (begin (debug-log "Parsed agent chain: ~a >>> ~a" $1 $3) 
             (agent-chain (list $1 $3)))]
     [(TEXT AGENT-SEPARATOR agent-chain) 
      (begin (debug-log "Parsed nested agent chain") 
             (agent-chain (cons $1 (agent-chain-agents $3))))])
    
    (message-content
     [(TEXT) (begin (debug-log "Parsed message content: ~a" $1) 
                    (list $1))]
     [(TEXT message-content) 
      (begin (debug-log "Parsed multi-line message content") 
             (cons $1 $2))])
    
    (user-content
     [(TEXT) $1]
     [(link) $1]
     [(image) $1]
     [(file-insertion) $1]
     [(shell-command) $1]
     [(comment) $1]
     [(escaped-text) $1]
     [(future-response-command) $1])
    
    (ai-content
     [(TEXT) (ai-content $1)])
    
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
    
    (file-insertion
     [(simple-file-insertion) $1]
     [(recursive-file-insertion) $1])
    
    (simple-file-insertion
     [(FILE-INSERTION-START TEXT FILE-INSERTION-END)
      (simple-file-insertion $2)])
    
    (recursive-file-insertion
     [(RECURSIVE-FILE-INSERTION-START TEXT FILE-INSERTION-END)
      (recursive-file-insertion $2)])
    
    (shell-command
     [(SHELL-COMMAND-START TEXT SHELL-COMMAND-END)
      (shell-command #f $2)]
     [(SHELL-COMMAND-START TEXT TEXT SHELL-COMMAND-END)
      (shell-command $2 $3)])
    
    (comment
     [(COMMENT-START TEXT)
      (comment $2)])
    
    (escaped-text
     [(ESCAPED-TEXT-START TEXT ESCAPED-TEXT-END)
      (escaped-text $2)])
    
    (future-response-command
     [(FUTURE-RESPONSE-START TEXT SHELL-COMMAND-END)
      (future-response-command $2)])
    )))

(define (parse-llm-md input-port)
  (port-count-lines! input-port)
  (llm-md-parser 
   (lambda ()
     (let* ((start-pos (file-position input-port))
            (token (llm-md-lexer input-port))
            (end-pos (file-position input-port))
            (line-col (port-next-location input-port)))
       (debug-log "Lexer produced token: ~a at positions ~a-~a" token start-pos end-pos)
       (token-info token 
                   (make-position start-pos (car line-col) (cadr line-col))
                   (make-position end-pos (car line-col) (cadr line-col)))))))
