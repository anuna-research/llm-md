#lang racket

(require rackunit
         "../src/parser.rkt"
         "../src/ast.rkt")

;; Helper function to parse input and return the AST
(define (parse-input input)
  (define-values (ast start-pos end-pos)
    (parse-llm-md (open-input-string input)))
  ast)

;; Simple Tests

(test-case
 "Simple agent message"
 (define input "User >>> Assistant\n\nHello, world!\n")
 (define ast (parse-input input))
 (check-true (llm-md-file? ast))
 (check-equal? (length (llm-md-file-messages ast)) 1)
 (check-true (agent-message? (first (llm-md-file-messages ast))))
 (let* ([message (first (llm-md-file-messages ast))]
        [chain (agent-message-agent-chain message)]
        [elements (agent-chain-elements chain)])
   (check-equal? (length elements) 2)
   (check-equal? (agent-id-name (agent-identifier (agent-element-agent (first elements))))
                 "User")
   (check-equal? (agent-id-name (agent-identifier (agent-element-agent (second elements))))
                 "Assistant")
   (check-equal? (operation-type (agent-element-operation (second elements)))
                 'sequential))
 (check-equal? (text-content-text (first (agent-message-content (first (llm-md-file-messages ast)))))
               "Hello, world"))

(test-case
 "Simple fan-out operation"
 (define input "User >>= Assistant1 Assistant2\n\nPlease help me.\n")
 (define ast (parse-input input))
 (check-true (llm-md-file? ast))
 (check-equal? (length (llm-md-file-messages ast)) 1)
 (check-true (agent-message? (first (llm-md-file-messages ast))))
 (let* ([message (first (llm-md-file-messages ast))]
        [chain (agent-message-agent-chain message)]
        [elements (agent-chain-elements chain)])
   (check-equal? (length elements) 3)
   (check-equal?
    (agent-id-name (agent-identifier (agent-element-agent (second elements))))
    "Assistant1")
   (check-equal? (operation-type (agent-element-operation (second elements)))
                 'fan-out)))

(test-case
 "Simple fan-in operation"
 (define input "Assistant1  Assistant2 =>> User\n\nHere's our combined response.\n")
 (define ast (parse-input input))
 (check-true (llm-md-file? ast))
 (check-equal? (length (llm-md-file-messages ast)) 1)
 (check-true (agent-message? (first (llm-md-file-messages ast))))
 (let* ([message (first (llm-md-file-messages ast))]
        [chain (agent-message-agent-chain message)]
        [elements (agent-chain-elements chain)])
   (check-equal? (length elements) 3)
   (check-equal? (operation-type (agent-element-operation (third elements)))
                 'fan-in)))

(test-case
 "Empty agent"
 (define input "agent >>>\n\nHello\n")
 (define ast (parse-input input))
 (check-true (llm-md-file? ast))
 (let* ([message (first (llm-md-file-messages ast))]
        [chain (agent-message-agent-chain message)]
        [elements (agent-chain-elements chain)])
   (check-equal? (length elements) 2)
   (check-equal? (agent-id-name
                  (agent-identifier
                   (agent-element-agent (first elements))))
                 "agent")
   (check-equal? (agent-id-name
                  (agent-identifier
                   (agent-element-agent (second elements))))
                 "")))

;; Intermediate Tests
(test-case
 "Message with link and image"
 (define input "User >>> Assistant\n\nCheck out this [link](https://example.com) and ![image](https://example.com/image.jpg)\n")
 (define ast (parse-input input))
 (check-true (llm-md-file? ast))
 (check-equal? (length (llm-md-file-messages ast)) 1)
 (let* ([message (first (llm-md-file-messages ast))]
        [content (agent-message-content message)])
   (check-true (link? (second content)))
   (check-true (image? (fourth content)))))

(test-case
 "Message with command and variable"
 (define input "Assistant >>> User\n\nHere's the result: {{@result}} and a command {{@shell $ls}}\n")
 (define ast (parse-input input))
 (check-true (llm-md-file? ast))
 (check-equal? (length (llm-md-file-messages ast)) 1)
 (let* ([message (first (llm-md-file-messages ast))]
        [content (agent-message-content message)])
   (check-true (llm-md-command? (second content)))
   (check-true (variable? (llm-md-command-content (second content))))
   (check-true (llm-md-command? (fourth content)))
   (check-true (shell-command? (llm-md-command-content (fourth content))))))

(test-case
 "Message with comment and escaped text"
 (define input "User >>> Assistant\n\n;; This is a comment\n```This is escaped text```\n")
 (define ast (parse-input input))
 (check-true (llm-md-file? ast))
 (check-equal? (length (llm-md-file-messages ast)) 1)
 (let* ([message (first (llm-md-file-messages ast))]
        [content (agent-message-content message)])
   (check-true (comment? (first content)) (format "~a" content))
   (check-true (escaped-text? (second content)) (format "~a" content))))

;; Complex Tests
(test-case
 "Complex agent chain with multiple operations"
 (define input "User >>> Assistant1 >>= (Researcher >>> Analyst) =>> Assistant2 >>> User\n\nComplex query here.\n")
 (define ast (parse-input input))
 (check-true (llm-md-file? ast))
 (check-equal? (length (llm-md-file-messages ast)) 1)
 (let* ([message (first (llm-md-file-messages ast))]
        [chain (agent-message-agent-chain message)]
        [elements (agent-chain-elements chain)])
   (check-equal? (length elements) 5)
   (check-true (agent-chain? (agent-element-agent (third elements))))))

(test-case
 "Multiple messages with various content types"
 (define input "User >>> Assistant\n\nQuestion with [link](https://example.com) and {{@variable}}\n\nAssistant >>> User\n\nResponse with ![image](https://example.com/image.jpg) and {{@shell $echo 'Hello'}}\n")
 (define ast (parse-input input))
 (check-true (llm-md-file? ast))
 (check-equal? (length (llm-md-file-messages ast)) 2)
 (let* ([message1 (first (llm-md-file-messages ast))]
        [content1 (agent-message-content message1)]
        [message2 (second (llm-md-file-messages ast))]
        [content2 (agent-message-content message2)])
   (check-true (link? (second content1)))
   (check-true (llm-md-command? (fourth content1)))
   (check-true (variable? (llm-md-command-content (fourth content1))))
   (check-true (image? (second content2)))
   (check-true (llm-md-command? (fourth content2)))
   (check-true (shell-command? (llm-md-command-content (fourth content2))))))

(test-case
 "Basic context message"
 (define input "context >>> \ntest = \"value\"\n\n person1 >>> \n some content")
 (define-values (ast start end) (parse-llm-md (open-input-string input)))
 (printf "AST: ~v\n" ast)  ; Debug print
 (check-true (llm-md-file? ast))
 (check-equal? (length (llm-md-file-messages ast)) 2)
 (check-true (context-message? (first (llm-md-file-messages ast)))))

(test-case
 "Context section with TOML-like syntax"
 (define input "context >>>\nkey1 = \"value1\"\nkey2 = 42\n\nUser >>> Assistant\n\nUse the context.\n")
 (define ast (parse-input input))
 
 ;; Check overall structure
 (check-true (llm-md-file? ast))
 (check-equal? (length (llm-md-file-messages ast)) 2)
 
 ;; Check first message (context message)
 (let ([first-msg (first (llm-md-file-messages ast))])
   (check-true (context-message? first-msg))
   (define context-hash (context-message-toml-data first-msg))
   (check-equal? (hash-ref context-hash 'key1) "value1")
   (check-equal? (hash-ref context-hash 'key2) 42))
 
 ;; Check second message (agent message)
 (let ([second-msg (second (llm-md-file-messages ast))])
   (check-true (agent-message? second-msg))
   (check-equal? 
    (agent-id-name 
     (agent-identifier 
      (agent-element-agent 
       (first (agent-chain-elements 
               (agent-message-agent-chain second-msg))))))
    "User")
   (check-equal? (agent-message-content second-msg)
                  (list (text-content "Use the context") (text-content ".") (newline-content)))))

;; New Tests for Additional AST Structures

(test-case
 "Agent label"
 (define input "labeled:User >>> Assistant\n\nHello\n")
 (define ast (parse-input input))
 (let* ([message (first (llm-md-file-messages ast))]
        [chain (agent-message-agent-chain message)]
        [elements (agent-chain-elements chain)])
   (check-equal? (length elements) 2)  ; Should only be 2 elements: labeled User and Assistant
   (let ([first-element (first elements)])
     (check-true (agent-element? first-element))
     (check-true (agent-label? (agent-element-label first-element)))
     (check-equal?
      (agent-label-name    ; Use agent-label-name instead of agent-label-identifier
       (agent-element-label first-element))
      "labeled")
     (check-equal?
      (agent-id-name
       (agent-identifier
        (agent-element-agent first-element)))
      "User"))
   (let ([second-element (second elements)])
     (check-equal?
      (agent-id-name
       (agent-identifier
        (agent-element-agent second-element)))
      "Assistant"))))

(test-case
 "Node reference"
 (define input "user >>> @PreviousAssistant\n\nRefer to previous response\n")
 (define ast (parse-input input))
 (let* ([message (first (llm-md-file-messages ast))]
        [chain (agent-message-agent-chain message)]
        [elements (agent-chain-elements chain)])
   (check-true (node-reference? (agent-element-agent (second elements))))
   (check-equal? 
    (agent-id-name (node-reference-identifier (agent-element-agent (second elements))))
    "PreviousAssistant")))

;; Error Cases

(test-case
 "Invalid agent chain"
 (check-exn
  exn:fail:llm-md?
  (lambda () (parse-input "User>>Assistant\n\nThis should fail.\n"))))

(test-case
 "Mismatched command brackets"
 (check-exn
  exn:fail:llm-md?
  (lambda () (parse-input "User >>> Assistant\n\nThis {{should fail.\n"))))

(test-case
 "Invalid operation"
 (check-exn
  exn:fail:llm-md?
  (lambda () (parse-input "User >>>> Assistant\n\nThis should fail.\n"))))
