#lang racket

(require "types.rkt"
         "../parser/ast.rkt"
         "../interpreter/types.rkt"
         "api.rkt"
         "providers.rkt"
         "utils.rkt")

(provide
 (contract-out
  [ast-to-conversation (-> agent-message? string? conversation?)]
  [agent-to-llm-urn (-> (or/c agent? node-reference?) llm-urn?)]
  [content-to-message (-> any/c string?)]
  [chain-to-conversations (-> agent-chain? (listof conversation?))]
  [execute-llm-chain (-> agent-chain? (listof string?))]
  [default-system-message string?]))

;; Default system message for LLM conversations
(define default-system-message
  "You are a helpful AI assistant. Respond directly and concisely.")

;; @function ast-to-conversation
;; @description Converts an agent message to a conversation struct
;; @param msg The agent message to convert
;; @param system-msg Optional system message
;; @return A conversation struct
(define (ast-to-conversation msg system-msg)
  (define messages
    (for/list ([content (agent-message-content msg)])
      (hash 'role "user"
            'content (content-to-message content))))
  
  (make-conversation messages system-msg))

;; @function agent-to-llm-urn
;; @description Converts an agent to an LLM URN
;; @param agent The agent or node reference
;; @return An LLM URN struct
(define (agent-to-llm-urn agent)
  (match agent
    [(? agent? a)
     (define name (agent-id-name (agent-identifier a)))
     (cond
       [(string-prefix? name "gpt-") 
        (llm-urn 'openai name)]
       [(string-prefix? name "claude-")
        (llm-urn 'anthropic name)]
       [(string-prefix? name "gemini-")
        (llm-urn 'google name)]
       [else
        (llm-urn 'openai "gpt-4")])] ; Default to GPT-4
    
    [(? node-reference? ref)
     (define name (agent-id-name (node-reference-identifier ref)))
     (llm-urn 'openai name)]))

;; @function content-to-message
;; @description Converts content items to message strings
;; @param content The content to convert
;; @return A string representation
(define (content-to-message content)
  (match content
    [(? text-content? t) (text-content-text t)]
    [(? string-text? s) (string-text-text s)]
    [(? link? l) 
     (format "[~a](~a)~a"
             (link-text l)
             (link-url l)
             (if (link-title l)
                 (format " \"~a\"" (link-title l))
                 ""))]
    [(? image? i)
     (format "![~a](~a)~a"
             (image-alt-text i)
             (image-url i)
             (if (image-title i)
                 (format " \"~a\"" (image-title i))
                 ""))]
    [(? comment? c) ""]
    [(? escaped-text? e) (escaped-text-text e)]
    [(? newline-content?) "\n"]
    [(? list?) (string-join (map content-to-message content) "")]
    [else (format "~a" content)]))

;; @function chain-to-conversations
;; @description Converts an agent chain to a list of conversations
;; @param chain The agent chain to convert
;; @return List of conversation structs
(define (chain-to-conversations chain)
  (define elements (agent-chain-elements chain))
  
  (for/list ([element (flatten elements)])
    (match element
      [(? agent-element? e)
       (define agent (agent-element-agent e))
       (define label (agent-element-label e))
       
       (make-conversation
        (list (hash 'role "user"
                    'content (if label
                                (format "~a: ~a"
                                        (agent-label-name label)
                                        (content-to-message element))
                                (content-to-message element))))
        default-system-message)])))

;; @function execute-llm-chain
;; @description Executes an agent chain using LLM calls
;; @param chain The agent chain to execute
;; @return List of response strings
(define (execute-llm-chain chain)
  (define conversations (chain-to-conversations chain))
  
  (for/list ([conv conversations]
             [element (flatten (agent-chain-elements chain))])
    (match element
      [(? agent-element? e)
       (define agent (agent-element-agent e))
       (define urn (agent-to-llm-urn agent))
       (send-prompt urn conv)])))

(module+ test
  (require rackunit)

  (test-case "Content to Message Conversion"
    (check-equal? 
     (content-to-message (text-content "Hello"))
     "Hello")
    
    (check-equal?
     (content-to-message 
      (link "text" "url" "title"))
     "[text](url) \"title\"")
    
    (check-equal?
     (content-to-message
      (list (text-content "Hello") 
            (newline-content)
            (text-content "World")))
     "Hello\nWorld"))

  (test-case "Agent to URN Conversion"
    (define gpt4-agent 
      (agent (agent-id "gpt-4")))
    
    (define claude-agent
      (agent (agent-id "claude-3-opus-20240229")))
    
    (check-equal?
     (llm-urn-provider (agent-to-llm-urn gpt4-agent))
     'openai)
    
    (check-equal?
     (llm-urn-provider (agent-to-llm-urn claude-agent))
     'anthropic))

  (test-case "Conversation Creation"
    (define msg
      (agent-message
       (agent-chain
        (list (agent-element 
               (agent (agent-id "gpt-4"))
               #f #f)))
       (list (text-content "Hello"))))
    
    (define conv
      (ast-to-conversation msg default-system-message))
    
    (check-equal?
     (conversation-system-message conv)
     default-system-message)
    
    (check-equal?
     (length (conversation-messages conv))
     1)))
