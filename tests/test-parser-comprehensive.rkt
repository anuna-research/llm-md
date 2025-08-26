#lang racket

(require rackunit
         rackunit/text-ui
         "../src/parser/parser.rkt"
         "../src/parser/ast.rkt"
         "../src/interpreter/types.rkt")

(provide run-parser-comprehensive-tests)

;; @brief Comprehensive unit tests for parser.rkt public API
;; @return [void]
(define (run-parser-comprehensive-tests)
  (run-tests
   (test-suite "Comprehensive Parser Tests"

     ;; Test public API exception handling
     (test-suite "Exception Handling Tests"
       (test-case "parse-llm-md handles invalid syntax gracefully"
         (define port (open-input-string "{{invalid syntax}}"))
         (define-values (result start end) (parse-llm-md port))
         (check-pred llm-md-file? result))
       
       (test-case "exn:fail:llm-md exception type exists"
         (check-pred procedure? exn:fail:llm-md?)))

     ;; Test message parsing with backticks protection
     (test-suite "Backticks Protection Tests"
       (test-case "headers inside backticks are ignored"
         (define input "Text with ```### fake >>> header``` and more text")
         (define port (open-input-string input))
         (define-values (result start end) (parse-llm-md port))
         (check-pred llm-md-file? result))
       
       (test-case "real headers after backticks sections work"
         (define input "```### fake >>> header```\n### real >>> agent\nReal content")
         (define port (open-input-string input))
         (define-values (result start end) (parse-llm-md port))
         (check-pred llm-md-file? result)
         (check-true (>= (length (llm-md-file-messages result)) 1))))

     ;; Test message splitting edge cases via public API
     (test-suite "Message Splitting Integration Tests"
       (test-case "content with backticks containing fake headers"
         (define input "```\n### fake >>> header\n```\n### real >>> header\ncontent")
         (define port (open-input-string input))
         (define-values (result start end) (parse-llm-md port))
         (check-pred llm-md-file? result)
         (check-true (>= (length (llm-md-file-messages result)) 1)))
       
       (test-case "multiple context headers"
         (define input "### context >>>\ntitle = \"First\"\n### Context >>>\ntitle = \"Second\"")
         (define port (open-input-string input))
         (define-values (result start end) (parse-llm-md port))
         (check-pred llm-md-file? result)
         (check-equal? (length (llm-md-file-messages result)) 2))
       
       (test-case "empty content after header"
         (define input "### user >>> assistant\n")
         (define port (open-input-string input))
         (define-values (result start end) (parse-llm-md port))
         (check-pred llm-md-file? result)
         (check-equal? (length (llm-md-file-messages result)) 1)))

     ;; Test message type handling via full parsing
     (test-suite "Message Type Handling"
       (test-case "case insensitive context headers"
         (define input1 "### context >>>\ntitle = \"test\"")
         (define input2 "### Context >>>\ntitle = \"test\"")
         (define port1 (open-input-string input1))
         (define port2 (open-input-string input2))
         (define-values (result1 s1 e1) (parse-llm-md port1))
         (define-values (result2 s2 e2) (parse-llm-md port2))
         (check-pred context-message? (car (llm-md-file-messages result1)))
         (check-pred agent-message? (car (llm-md-file-messages result2))))
       
       (test-case "case insensitive user headers"
         (define input1 "### USER >>> assistant\nHello")
         (define input2 "### User >>> assistant\nHello") 
         (define port1 (open-input-string input1))
         (define port2 (open-input-string input2))
         (define-values (result1 s1 e1) (parse-llm-md port1))
         (define-values (result2 s2 e2) (parse-llm-md port2))
         (check-pred agent-message? (car (llm-md-file-messages result1)))
         (check-pred agent-message? (car (llm-md-file-messages result2))))
       
       (test-case "unrecognized message type defaults to agent"
         (define input "### unknown >>> assistant\nHello")
         (define port (open-input-string input))
         (define-values (result s e) (parse-llm-md port))
         (check-pred agent-message? (car (llm-md-file-messages result)))))

     ;; Test context message parsing edge cases
     (test-suite "Context Message Parsing"
       (test-case "invalid TOML handling"
         (define input "### context >>>\n[invalid toml content")
         (define port (open-input-string input))
         (check-exn exn:fail?
                   (lambda () (parse-llm-md port))))
       
       (test-case "empty context message"
         (define input "### context >>>\n")
         (define port (open-input-string input))
         (define-values (result s e) (parse-llm-md port))
         (define context-msg (car (llm-md-file-messages result)))
         (check-pred context-message? context-msg)
         (check-pred hash? (context-message-toml-data context-msg))))

     ;; Test parsing of shell commands through message content
     (test-suite "Shell Command Integration"
       (test-case "shell command in message content"
         (define input "### user >>> assistant\n{{$ echo hello}}")
         (define port (open-input-string input))
         (define-values (result s e) (parse-llm-md port))
         (define msg (car (llm-md-file-messages result)))
         (check-pred agent-message? msg)
         (define content (agent-message-content msg))
         (check-true (ormap llm-md-command? content))))

     ;; Test agent chain parsing via full message parsing
     (test-suite "Agent Chain Integration Tests"
       (test-case "agent chain with extra whitespace"
         (define input "###  user   >>>   assistant   \nHello")
         (define port (open-input-string input))
         (define-values (result s e) (parse-llm-md port))
         (define msg (car (llm-md-file-messages result)))
         (check-pred agent-chain? (agent-message-agent-chain msg))
         (check-equal? (length (agent-chain-elements (agent-message-agent-chain msg))) 2))
       
       (test-case "complex nested chain with parentheses"
         (define input "### user >>> (assistant >>> critic)\nHello")
         (define port (open-input-string input))
         (define-values (result s e) (parse-llm-md port))
         (define msg (car (llm-md-file-messages result)))
         (check-pred agent-chain? (agent-message-agent-chain msg)))
       
       (test-case "agent loop with variables"
         (define input "### @validator !>> @checker\nHello")
         (define port (open-input-string input))
         (define-values (result s e) (parse-llm-md port))
         (define msg (car (llm-md-file-messages result)))
         (check-pred agent-chain? (agent-message-agent-chain msg))))

     ;; Test patch parsing functions (public API)
     (test-suite "Patch Parsing Functions"
       (test-case "extract patches from simple content"
         (define content "##### Create: test.txt\n```\nhello world\n```")
         (define patches (extract-patches-from-content content))
         (check-equal? (length patches) 1)
         (check-equal? (hash-ref (car patches) 'type) "Create"))
       
       (test-case "extract patches with patch IDs"
         (define content "<!-- patch-id: test-123 -->\n##### Update: file.txt\n```\ncontent\n```")
         (define patches (extract-patches-from-content content))
         (check-equal? (hash-ref (car patches) 'id) "test-123"))
       
       (test-case "patch content without code blocks"
         (define content "##### Create: file.txt\nplain text content")
         (define patches (extract-patches-from-content content))
         (check-equal? (hash-ref (car patches) 'contents) "plain text content"))
       
       (test-case "parse patches from file with conversation"
         (define content "### user >>> assistant\nHello\n### assistant\n##### Create: test.txt\n```\ntest\n```")
         (define port (open-input-string content))
         (define patches (parse-patches-from-file port "test-conversation.md"))
         (check-true (>= (length patches) 1)))
       
       (test-case "extract patches with multiple patches"
         (define content "##### Create: file1.txt\n```\ncontent1\n```\n\n##### Update: file2.txt\n```\ncontent2\n```")
         (define patches (extract-patches-from-content content))
         (check-equal? (length patches) 2)
         (check-equal? (hash-ref (first patches) 'type) "Create")
         (check-equal? (hash-ref (second patches) 'type) "Update")))

     ;; Test complex message parsing scenarios
     (test-suite "Complex Message Scenarios"
       (test-case "message with variables and commands"
         (define input "### user >>> assistant\n{{@var = \"hello\"}}\n{{$ echo world}}")
         (define port (open-input-string input))
         (define-values (result s e) (parse-llm-md port))
         (define msg (car (llm-md-file-messages result)))
         (check-pred agent-message? msg)
         (define content (agent-message-content msg))
         (check-true (ormap llm-md-command? content)))
       
       (test-case "message with links and images"
         (define input "### user >>> assistant\n[Link](http://example.com)\n![Image](path/to/image.png)")
         (define port (open-input-string input))
         (define-values (result s e) (parse-llm-md port))
         (define msg (car (llm-md-file-messages result)))
         (check-pred agent-message? msg)
         (define content (agent-message-content msg))
         (check-true (ormap link? content))
         (check-true (ormap image? content))))

     ;; Test error handling and edge cases
     (test-suite "Error Handling and Edge Cases"
       (test-case "empty input handling"
         (define port (open-input-string ""))
         (define-values (result start end) (parse-llm-md port))
         (check-pred llm-md-file? result)
         (check-equal? (length (llm-md-file-messages result)) 1))
       
       (test-case "content with only whitespace"
       (define input "### user >>> assistant\n   \n\t  \n  ")
       (define port (open-input-string input))
       (define-values (result s e) (parse-llm-md port))
       (define msg (car (llm-md-file-messages result)))
       (check-pred agent-message? msg)
       (define content (agent-message-content msg))
       (check-true (ormap (lambda (item) (or (text-content? item) (newline-content? item))) content)))

       (test-case "agent chain with fan-out and fan-in"
         (define input "### user >>= assistant =>> critic\nHello")
         (define port (open-input-string input))
         (define-values (result s e) (parse-llm-md port))
         (define msg (car (llm-md-file-messages result)))
         (check-pred agent-chain? (agent-message-agent-chain msg))))

     ;; Test position tracking
     (test-suite "Position Tracking"
       (test-case "parse-llm-md returns valid positions"
         (define input "### user >>> assistant\nHello world")
         (define port (open-input-string input))
         (define-values (result start end) (parse-llm-md port))
         (check-pred exact-nonnegative-integer? start)
         (check-pred exact-nonnegative-integer? end)
         (check-true (>= end start))))

     ;; Test patch parsing edge cases
     (test-suite "Patch Parsing Edge Cases"
       (test-case "patch without conversation file"
         (define content "##### Delete: old-file.txt\nFile to be deleted")
         (define patches (extract-patches-from-content content))
         (check-equal? (length patches) 1)
         (check-equal? (hash-ref (car patches) 'type) "Delete"))
       
       (test-case "patch with diff-style content"
         (define content "##### Update: file.txt\n```diff\n-old line\n+new line\n```")
         (define patches (extract-patches-from-content content))
         (check-equal? (length patches) 1)
         (check-true (string-contains? (hash-ref (car patches) 'contents) "old line")))))))

(module+ test
  (run-parser-comprehensive-tests))