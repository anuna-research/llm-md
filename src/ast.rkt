#lang racket

;; @file ast.rkt
;; @brief Defines the abstract syntax tree (AST) structures for the LLM-MD language.

(provide (all-defined-out))

(require racket/contract
         racket/list)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Structures
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; LLM-MD File
;; Represents an LLM-MD file containing multiple messages.

(struct llm-md-file
  ([messages #:mutable])   ; List of messages
  #:guard (lambda (messages name)
            (unless (and (list? messages) (andmap message? messages))
              (error 'llm-md-file "messages must be a list of messages"))
            messages)
  #:transparent)

;; Message
;; Represents a message in the LLM-MD file.

;; Define message as a base struct with no fields
(struct message ()
  #:transparent)

;; Agent Message inherits from message
(struct agent-message message
  (agent-chain content)
  #:transparent)

;; Context Message inherits from message
(struct context-message message
  (text-content)
  #:transparent)

;; Agent Chain
;; Represents a chain of agents.

(struct agent-chain
  ([elements #:mutable])
  #:guard (lambda (elements name)
            (unless (and (list? elements) (andmap agent-element? (flatten elements)))
              (error 'agent-chain "elements must be a list of agent elements"))
            elements)
  #:transparent)

;; Agent Element
;; Represents an agent element in the chain.

(struct agent-element
  ([agent]
   [operation #:mutable]
   [label #:mutable])
  #:guard (lambda (agent operation label name)
            (unless (agent-type? agent)
              (error 'agent-element "agent must be an agent or terminator"))
            (unless (or (operation? operation) (not operation))
              (error 'agent-element "operation must be an operation or #f"))
            (unless (or (agent-label? label) (not label))
              (error 'agent-element "label must be an agent-label or #f"))
            (values agent operation label))
  #:transparent)

;; Agent
;; Represents an agent.

(struct agent
  ([identifier])
  #:guard (lambda (identifier name)
            (unless (agent-id? identifier)
              (error 'agent "identifier must be an agent-id"))
            identifier)
  #:transparent)

;; Terminator
;; Represents a terminator in the agent chain.

(struct terminator ()
  #:transparent)

;; Agent Identifier
;; Represents an agent identifier.

(struct agent-id
  ([name])
  #:guard (lambda (name id-name)
            (unless (string? name)
              (error 'agent-id "name must be a string"))
            name)
  #:transparent)

;; Operation
;; Represents an operation between agents.
(struct operation
  ([type])
  #:guard (lambda (type name)
            (unless (symbol? type)
              (error 'operation "type must be a symbol"))
            type)
  #:transparent)

;; Fan-Out Chain
;; Represents a fan-out operation chain.

(struct fan-out-chain
  ([source]
   [targets])
  #:guard (lambda (source targets name)
            (unless (agent-element? source)
              (error 'fan-out-chain "source must be an agent-element"))
            (unless (and (list? targets) (andmap agent-element? targets))
              (error 'fan-out-chain "targets must be a list of agent elements"))
            (values source targets))
  #:transparent)

;; Fan-In Chain
;; Represents a fan-in operation chain.

(struct fan-in-chain
  ([sources]
   [target])
  #:guard (lambda (sources target name)
            (unless (and (list? sources) (andmap agent-element? sources))
              (error 'fan-in-chain "sources must be a list of agent elements"))
            (unless (agent-element? target)
              (error 'fan-in-chain "target must be an agent-element"))
            (values sources target))
  #:transparent)

;; Sequential Chain
;; Represents a sequential chain of agents.

(struct sequential-chain
  ([agents])
  #:guard (lambda (agents name)
            (unless (and (list? agents) (andmap agent-element? agents))
              (error 'sequential-chain "agents must be a list of agent elements"))
            agents)
  #:transparent)

;; Message Content Items
;; Represents an item in the message content.

;; Text Content
;; Represents plain text in the message content.

(struct text-content
  ([text])
  #:guard (lambda (text name)
            (unless (string? text)
              (error 'text-content "text must be a string"))
            text)
  #:transparent)

;; String Text
;; Represents quoted text in the message content.
(struct string-text
  ([text])
  #:guard (lambda (text name)
            (unless (string? text)
              (error 'string-text "text must be a string"))
            text)
  #:transparent)

;; Link
;; Represents a link in the message content.

(struct link
  ([text]
   [url]
   [title])
  #:guard (lambda (text url title name)
            (unless (string? text)
              (error 'link "text must be a string"))
            (unless (string? url)
              (error 'link "url must be a string"))
            (unless (or (string? title) (not title))
              (error 'link "title must be a string or #f"))
            (values text url title))
  #:transparent)

;; Image
;; Represents an image in the message content.

(struct image
  ([alt-text]
   [url]
   [title])
  #:guard (lambda (alt-text url title name)
            (unless (string? alt-text)
              (error 'image "alt-text must be a string"))
            (unless (string? url)
              (error 'image "url must be a string"))
            (unless (or (string? title) (not title))
              (error 'image "title must be a string or #f"))
            (values alt-text url title))
  #:transparent)

;; LLM-MD Command
;; Represents an LLM-MD command in the message content.

(struct llm-md-command
  ([force-modifier?]
   [content])
  #:guard (lambda (force-modifier? content name)
            (unless (boolean? force-modifier?)
              (error 'llm-md-command "force-modifier? must be a boolean"))
            (unless (command-content? content)
              (error 'llm-md-command 
                    (format "content must be a command-content, got: ~a" content)))
            (values force-modifier? content))
  #:transparent)

;; Shell Command
;; Represents a shell command.

(struct shell-command
  ([shell]
   [command])
  #:guard (lambda (shell command name)
            (unless (or (string? shell) (not shell))
              (error 'shell-command "shell must be a string or #f"))
            (unless (string? command)
              (error 'shell-command "command must be a string"))
            (values shell command))
  #:transparent)

;; Variable Operation
;; Represents a variable operation.

(struct variable-operation
  ([name]
   [value])
  #:guard (lambda (name value constructor-name)
            (unless (string? name)
              (error 'variable-operation "name must be a string"))
            (unless (or (string? value)
                       (number? value)
                       (boolean? value)
                       (pending-response? value)
                       (llm-md-command? value)
                       (arithmetic-expression? value)
                       (variable? value)  ; Add this line
                       (text-content? value)  ; Add this line
                       (not value))
              (error 'variable-operation 
                    (format "value must be a valid variable value, got: ~a" value)))
            (values name value))
  #:transparent)

;; Pending Response
;; Represents a pending response placeholder.

(struct pending-response ()
  #:transparent)

;; Comment
;; Represents a comment in the message content.

(struct comment
  ([text])
  #:guard (lambda (text name)
            (unless (string? text)
              (error 'comment "text must be a string"))
            text)
  #:transparent)

;; Escaped Text
;; Represents escaped text in the message content.

(struct escaped-text
  ([text])
  #:guard (lambda (text name)
            (unless (string? text)
              (error 'escaped-text "text must be a string"))
            text)
  #:transparent)

;; Newline Content
;; Represents a newline in the message content.

(struct newline-content ()
  #:transparent)

;; Agent Label
(struct agent-label
  ([name])  ; Just a string, not an agent-id
  #:guard (lambda (name struct-name)
            (unless (string? name)
              (error 'agent-label "name must be a string"))
            name)
  #:transparent)

;; Node Reference
(struct node-reference
  ([identifier])
  #:transparent)

;; Variable
(struct variable
  ([name])
  #:transparent)

;; Arithmetic Expression
(struct arithmetic-expression
  ([left]   ; Can be text-content, variable, or another arithmetic-expression
   [operator]
   [right]) ; Can be text-content, variable, or another arithmetic-expression
  #:guard (lambda (left operator right name)
            (unless (or (text-content? left)
                       (variable? left)
                       (arithmetic-expression? left))
              (error 'arithmetic-expression
                     "left operand must be text, variable, or arithmetic expression"))
            (unless (string? operator)
              (error 'arithmetic-expression "operator must be a string"))
            (unless (or (text-content? right)
                       (variable? right)
                       (arithmetic-expression? right))
              (error 'arithmetic-expression
                     "right operand must be text, variable, or arithmetic expression"))
            (values left operator right))
  #:transparent)

;; Assignment
(struct assignment
  ([variable]
   [operator]
   [value])
  #:transparent)

;; Control Statements
(struct return-statement
  ([expression])
  #:transparent)

(struct break-statement () #:transparent)

(struct continue-statement () #:transparent)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Predicates and Helper Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @brief Predicate for message content items.
(define (message-content-item? x)
  "Checks if x is a valid message content item."
  (or (text-content? x)
      (string-text? x)
      (link? x)
      (image? x)
      (llm-md-command? x)
      (comment? x)
      (escaped-text? x)
      (newline-content? x)))

;; @brief Predicate for agent types (agents, terminators or node-ref).
(define (agent-type? x)
  (or (agent? x)
      (terminator? x)
      (agent-chain? x)
      (node-reference? x)))

;; @brief Predicate for command content.
(define (command-content? x)
  "Checks if x is a valid command content."
  (or (shell-command? x)
      (variable-operation? x)
      (assignment? x)
      (return-statement? x)
      (break-statement? x)
      (continue-statement? x)
      (pending-response? x)
      (comment? x)
      (text-content? x)
      (variable? x)  
      (arithmetic-expression? x)))

(define (expression? x)
  (or (variable? x)
      (arithmetic-expression? x)
      (number? x)
      (boolean? x)
      (string? x)
      (llm-md-command? x)
      (pending-response? x)))

;; The 'agent-element?' predicate is automatically provided by the 'agent-element' struct.

;; The 'pending-response?' predicate is automatically provided by the 'pending-response' struct.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Example Usage
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit)


  ;; Add tests for new structures
  (test-case "Agent Label"
             (define label (agent-label "User"))
             (check-true (agent-label? label)))

  (test-case "Node Reference"
             (define ref (node-reference (agent-id "Assistant")))
             (check-true (node-reference? ref)))

  (test-case "Variable Operation"
             (define var-op (variable-operation "x" 42))
             (check-true (variable-operation? var-op)))

  (test-case "Arithmetic Expression"
             (define arith-expr (arithmetic-expression (text-content "5") "+" (text-content "3")))
             (check-true (arithmetic-expression? arith-expr)))

  (test-case "Assignment"
             (define assign (assignment (variable "x") '= 42))
             (check-true (assignment? assign)))

  (test-case "Control Statements"
             (define ret-stmt (return-statement 42))
             (check-true (return-statement? ret-stmt))
             (check-true (break-statement? (break-statement)))
             (check-true (continue-statement? (continue-statement))))

  ;; Update existing tests if needed
  (test-case "Updated Agent Element"
             (define agent-elem (agent-element 
                                               (agent (agent-id "Assistant"))
                                               (operation 'sequential)
                                               (agent-label "User")))
             (check-true (agent-element? agent-elem)))

  ;; Example of creating an agent identifier
  (define agent1-id (agent-id "User"))
  ;; Example of creating an agent
  (define agent1 (agent agent1-id))
  ;; Example of creating a message content item
  (define content-item (text-content "Hello, world!"))
  ;; Example of creating an agent element
  (define agent-elem (agent-element agent1 (operation 'sequential) #f))
  ;; Example of creating a message
  (define msg (message))

  ;; Assertions
  (check-true (agent-id? agent1-id))
  (check-true (agent? agent1))
  (check-true (text-content? content-item))
  (check-true (agent-element? agent-elem))
  (check-true (message? msg))
  )
