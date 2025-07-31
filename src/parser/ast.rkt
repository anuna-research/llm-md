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

(struct llm-md-file ([messages #:mutable]) ; List of messages
  #:guard (lambda (messages name)
            (unless (and (list? messages) (andmap message? messages))
              (error 'llm-md-file "messages must be a list of messages"))
            messages)
  #:transparent)

;; Message
;; Represents a message in the LLM-MD file.

;; Define message as a base struct with no fields
(struct message () #:transparent)

;; Agent Message inherits from message
(struct agent-message message (agent-chain content) #:transparent)

;; Context Message inherits from message
(struct context-message message ([toml-data #:mutable]) ; Changed from text-content to toml-data
  #:guard (lambda (data name)
            (unless (hash? data)
              (error 'context-message
                     "Context message data must be a hash table (parsed TOML), got: ~a"
                     data))
            data)
  #:transparent)

;; Agent Chain
;; Represents a chain of agents.

(struct agent-chain ([elements #:mutable])
  #:guard (lambda (elements name)
            (unless (and (list? elements) (andmap agent-element? (flatten elements)))
              (error 'agent-chain "elements must be a list of agent elements"))
            elements)
  #:transparent)

;; Agent Element
;; Represents an agent element in the chain.

(struct agent-element ([agent] [operation #:mutable] [label #:mutable])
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

(struct agent ([identifier])
  #:guard (lambda (identifier name)
            (unless (agent-id? identifier)
              (error 'agent "identifier must be an agent-id"))
            identifier)
  #:transparent)

;; Eval Agent
;; Represents an eval! agent that executes commands in the iteration state.

(struct eval-agent () #:transparent #:extra-constructor-name make-eval-agent)

;; Terminator
;; Represents a terminator in the agent chain.

(struct terminator () #:transparent)

;; Agent Identifier
;; Represents an agent identifier.

(struct agent-id ([name])
  #:guard (lambda (name id-name)
            (unless (string? name)
              (error 'agent-id "name must be a string"))
            name)
  #:transparent)

;; Operation
;; Represents an operation between agents.
(struct operation ([type])
  #:guard (lambda (type name)
            (unless (symbol? type)
              (error 'operation "type must be a symbol"))
            type)
  #:transparent)

;; Fan-Out Chain
;; Represents a fan-out operation chain.

(struct fan-out-chain ([source] [targets])
  #:guard (lambda (source targets name)
            (unless (agent-element? source)
              (error 'fan-out-chain "source must be an agent-element"))
            (unless (and (list? targets) (andmap agent-element? targets))
              (error 'fan-out-chain "targets must be a list of agent elements"))
            (values source targets))
  #:transparent)

;; Fan-In Chain
;; Represents a fan-in operation chain.

(struct fan-in-chain ([sources] [target])
  #:guard (lambda (sources target name)
            (unless (and (list? sources) (andmap agent-element? sources))
              (error 'fan-in-chain "sources must be a list of agent elements"))
            (unless (agent-element? target)
              (error 'fan-in-chain "target must be an agent-element"))
            (values sources target))
  #:transparent)

;; Sequential Chain
;; Represents a sequential chain of agents.

(struct sequential-chain ([agents])
  #:guard (lambda (agents name)
            (unless (and (list? agents) (andmap agent-element? agents))
              (error 'sequential-chain "agents must be a list of agent elements"))
            agents)
  #:transparent)
;; Agent Loop Chain
;; Represents an agent loop operation.

(struct agent-loop-chain ([head] [body] [constraints])
  #:guard (lambda (head body constraints name)
            (unless (agent-element? head)
              (error 'agent-loop-chain "head must be an agent-element"))
            (unless (and (list? body) (andmap agent-element? body))
              (error 'agent-loop-chain "body must be a list of agent elements"))
            (unless (hash? constraints)
              (error 'agent-loop-chain "constraints must be a hash table"))
            (values head body constraints))
  #:transparent
  #:extra-constructor-name make-agent-loop-chain)

;; Message Content Items
;; Represents an item in the message content.

;; Text Content
;; Represents plain text in the message content.

(struct text-content ([text])
  #:guard (lambda (text name)
            (unless (string? text)
              (error 'text-content "text must be a string"))
            text)
  #:transparent)

;; String Text
;; Represents quoted text in the message content.
(struct string-text ([text])
  #:guard (lambda (text name)
            (unless (string? text)
              (error 'string-text "text must be a string"))
            text)
  #:transparent)

;; Link
;; Represents a link in the message content.

(struct link ([text] [url] [title])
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

(struct image ([alt-text] [url] [title])
  #:guard (lambda (alt-text url title name)
            (unless (string? alt-text)
              (error 'image "alt-text must be a string"))
            (unless (or (string? url) (variable? url) (llm-md-command? url))
              (error 'image "url must be a string, variable reference, or command"))
            (unless (or (string? title) (not title))
              (error 'image "title must be a string or #f"))
            (values alt-text url title))
  #:transparent)

;; LLM-MD Command
;; Represents an LLM-MD command in the message content.

(struct llm-md-command ([force-modifier?] [content])
  #:guard (lambda (force-modifier? content name)
            (unless (boolean? force-modifier?)
              (error 'llm-md-command "force-modifier? must be a boolean"))
            (unless (command-content? content)
              (error 'llm-md-command (format "content must be a command-content, got: ~a" content)))
            (values force-modifier? content))
  #:transparent)

;; Shell Command
;; Represents a shell command.

(struct shell-command ([shell] [command])
  #:guard (lambda (shell command name)
            (unless (or (string? shell) (not shell))
              (error 'shell-command "shell must be a string or #f"))
            (unless (string? command)
              (error 'shell-command "command must be a string"))
            (values shell command))
  #:transparent)

;; Session Command
;; Represents a shell session command (@session:<name> <command> or @shell:<op>).

(struct session-command ([session-name] [command])
  #:guard (lambda (session-name command name)
            (unless (or (string? session-name) (not session-name))
              (error 'session-command "session-name must be a string or #f"))
            (unless (string? command)
              (error 'session-command "command must be a string"))
            (values session-name command))
  #:transparent)

;; Variable Operation
;; Represents a variable operation.

(struct variable-operation ([name] [value])
  #:guard
  (lambda (name value constructor-name)
    (unless (string? name)
      (error 'variable-operation "name must be a string"))
    (unless (or (string? value)
                (number? value)
                (boolean? value)
                (pending-response? value)
                (llm-md-command? value)
                (variable? value) ; Add this line
                (text-content? value) ; Add this line
                (not value))
      (error 'variable-operation (format "value must be a valid variable value, got: ~a" value)))
    (values name value))
  #:transparent)

;; Eval Command
;; Represents an eval! command, which dynamically executes LLM-MD syntax.

(struct eval-command ([expression])
  #:guard (lambda (expression name)
            (unless (any/c expression)
              (error 'eval-command "expression must be a valid expression"))
            expression)
  #:transparent
  #:extra-constructor-name make-eval-command)

;; Pending Response
;; Represents a pending response placeholder.

(struct pending-response () #:transparent)

;; Comment
;; Represents a comment in the message content.

(struct comment ([text])
  #:guard (lambda (text name)
            (unless (string? text)
              (error 'comment "text must be a string"))
            text)
  #:transparent)

;; Escaped Text
;; Represents escaped text in the message content.

(struct escaped-text ([text])
  #:guard (lambda (text name)
            (unless (string? text)
              (error 'escaped-text "text must be a string"))
            text)
  #:transparent)

;; Newline Content
;; Represents a newline in the message content.

(struct newline-content () #:transparent)

;; Agent Label
(struct agent-label ([name]) ; Just a string, not an agent-id
  #:guard (lambda (name struct-name)
            (unless (string? name)
              (error 'agent-label "name must be a string"))
            name)
  #:transparent)

;; Node Reference
(struct node-reference ([identifier]) #:transparent)

;; Variable
(struct variable ([id]) ; Simple, clear, and not a reserved word
  #:transparent)

;; Assignment
(struct assignment ([variable] [operator] [value]) #:transparent)

;; Control Statements
(struct return-statement ([expression]) #:transparent)

(struct break-statement () #:transparent)

(struct continue-statement () #:transparent)

(struct input-statement () #:transparent)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tools System AST Structures
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Unified tool command with assignment and pipe support
(struct tool-command
        ([tool-name] [operation] [arguments] [flags] [target-variable] [scope] [pipe-input-type])
  #:guard (lambda (tool-name operation arguments flags target-variable scope pipe-input-type name)
            (unless (string? tool-name)
              (error 'tool-command "tool-name must be a string"))
            (unless (string? operation)
              (error 'tool-command "operation must be a string"))
            (unless (and (list? arguments) (andmap string? arguments))
              (error 'tool-command "arguments must be a list of strings"))
            (unless (hash? flags)
              (error 'tool-command "flags must be a hash"))
            (unless (or (string? target-variable) (not target-variable))
              (error 'tool-command "target-variable must be a string or #f"))
            (unless (or (symbol? scope) (not scope))
              (error 'tool-command "scope must be a symbol or #f"))
            (unless (or (symbol? pipe-input-type) (not pipe-input-type))
              (error 'tool-command "pipe-input-type must be a symbol or #f"))
            (values tool-name operation arguments flags target-variable scope pipe-input-type))
  #:transparent)

;; Pipe expression for functional composition
(struct pipe-expression ([commands] [target-variable] [scope])
  #:guard (lambda (commands target-variable scope name)
            (unless (and (list? commands) (andmap tool-command? commands) (>= (length commands) 2))
              (error 'pipe-expression "commands must be a list of at least 2 tool-commands"))
            (unless (or (string? target-variable) (not target-variable))
              (error 'pipe-expression "target-variable must be a string or #f"))
            (unless (or (symbol? scope) (not scope))
              (error 'pipe-expression "scope must be a symbol or #f"))
            (values commands target-variable scope))
  #:transparent)

;; Variable reference with explicit scope
(struct variable-reference ([name] [scope])
  #:guard (lambda (name scope struct-name)
            (unless (string? name)
              (error 'variable-reference "name must be a string"))
            (unless (or (symbol? scope) (not scope))
              (error 'variable-reference "scope must be a symbol or #f"))
            (values name scope))
  #:transparent)

;; Custom Tool Definition (for context message tools)
(struct custom-tool ([name] [description] [type] [safe-mode] [operations])
  #:guard (lambda (name description type safe-mode operations name-arg)
            (unless (string? name)
              (error 'custom-tool "name must be a string"))
            (unless (string? description)
              (error 'custom-tool "description must be a string"))
            (unless (member type '("shell" "script" "http" "template"))
              (error 'custom-tool "type must be shell, script, http, or template"))
            (unless (boolean? safe-mode)
              (error 'custom-tool "safe-mode must be a boolean"))
            (unless (hash? operations)
              (error 'custom-tool "operations must be a hash"))
            (values name description type safe-mode operations))
  #:transparent)

;; Custom Operation Definition
(struct custom-operation ([command] [args] [flags] [config])
  #:guard (lambda (command args flags config name)
            (unless (string? command)
              (error 'custom-operation "command must be a string"))
            (unless (and (list? args) (andmap string? args))
              (error 'custom-operation "args must be a list of strings"))
            (unless (and (list? flags) (andmap string? flags))
              (error 'custom-operation "flags must be a list of strings"))
            (unless (hash? config)
              (error 'custom-operation "config must be a hash"))
            (values command args flags config))
  #:transparent)

;; Structured tool result for type safety
(struct tool-result ([success?] [data] [message] [type] [metadata])
  #:guard (lambda (success? data message type metadata name)
            (unless (boolean? success?)
              (error 'tool-result "success? must be a boolean"))
            (unless (symbol? type)
              (error 'tool-result "type must be a symbol"))
            (unless (hash? metadata)
              (error 'tool-result "metadata must be a hash"))
            (values success? data message type metadata))
  #:transparent)

;; Tool result constructors
(define (tool-success data type [message ""] [metadata (hash)])
  (tool-result #t data message type metadata))

(define (tool-error message [data #f] [type 'error] [metadata (hash)])
  (tool-result #f data message type metadata))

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
      (node-reference? x)
      (eval-agent? x)
      (agent-loop-chain? x)))

;; @brief Predicate for command content.
(define (command-content? x)
  "Checks if x is a valid command content."
  (or (shell-command? x)
      (session-command? x)
      (variable-operation? x)
      (assignment? x)
      (return-statement? x)
      (break-statement? x)
      (continue-statement? x)
      (input-statement? x)
      (pending-response? x)
      (eval-command? x)
      (comment? x)
      (text-content? x)
      (variable? x)
      (tool-command? x) ; Add tool commands
      (pipe-expression? x) ; Add pipe expressions
      (variable-reference? x) ; Add variable references
      (tool-result? x))) ; Add tool results

(define (expression? x)
  (or (variable? x) (number? x) (boolean? x) (string? x) (llm-md-command? x) (pending-response? x)))

;; TOML data validation
(define (valid-toml-data? data)
  (and (hash? data)
       (for/and ([(k v) (in-hash data)])
         (and (string? k) (or (string? v) (number? v) (boolean? v) (hash? v) (list? v))))))

;; The 'agent-element?' predicate is automatically provided by the 'agent-element' struct.

;; The 'pending-response?' predicate is automatically provided by the 'pending-response' struct.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Example Usage
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit)

  (test-case "Agent Loop Chain"
    (define head (agent-element (agent (agent-id "Controller")) #f #f))
    (define body (list (agent-element (agent (agent-id "Worker")) #f #f)))
    (define constraints (hash 'budget 100))
    (define loop-chain (agent-loop-chain head body constraints))
    (check-true (agent-loop-chain? loop-chain))
    (check-equal? (agent-loop-chain-head loop-chain) head)
    (check-equal? (agent-loop-chain-body loop-chain) body)
    (check-equal? (agent-loop-chain-constraints loop-chain) constraints))

  (test-case "Eval Command"
    (define expression (text-content "x = 5"))
    (define eval-cmd (eval-command expression))
    (check-true (eval-command? eval-cmd))
    (check-equal? (eval-command-expression eval-cmd) expression))

  (test-case "Eval Agent"
    (define eval-a (eval-agent))
    (check-true (eval-agent? eval-a))
    (check-true (agent-type? eval-a)))

  (test-case "Agent Label"
    (define label (agent-label "User"))
    (check-true (agent-label? label)))

  (test-case "Node Reference"
    (define ref (node-reference (agent-id "Assistant")))
    (check-true (node-reference? ref)))

  (test-case "Variable Operation"
    (define var-op (variable-operation "x" 42))
    (check-true (variable-operation? var-op)))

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
    (define agent-elem
      (agent-element (agent (agent-id "Assistant")) (operation 'sequential) (agent-label "User")))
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

  ;; Test tool system structures
  (test-case "Tool Command"
    (define cmd (tool-command "file" "read" '("test.txt") (hash 'encoding "utf-8") #f #f #f))
    (check-true (tool-command? cmd))
    (check-equal? (tool-command-tool-name cmd) "file")
    (check-equal? (tool-command-operation cmd) "read"))

  (test-case "Pipe Expression"
    (define cmd1 (tool-command "search" "text" '("TODO") (hash) #f #f #f))
    (define cmd2 (tool-command "file" "read" '() (hash) #f #f #f))
    (define pipe (pipe-expression (list cmd1 cmd2) "result" 'local))
    (check-true (pipe-expression? pipe))
    (check-equal? (pipe-expression-target-variable pipe) "result"))

  (test-case "Variable Reference"
    (define var-ref (variable-reference "my_var" 'local))
    (check-true (variable-reference? var-ref))
    (check-equal? (variable-reference-name var-ref) "my_var"))

  (test-case "Tool Result"
    (define success-result (tool-success "data" 'string "Success"))
    (define error-result (tool-error "Error message"))
    (check-true (tool-result? success-result))
    (check-true (tool-result? error-result))
    (check-true (tool-result-success? success-result))
    (check-false (tool-result-success? error-result)))

  (test-case "Custom Tool"
    (define ops (hash "deploy" (hash 'command "deploy.sh")))
    (define custom (custom-tool "deploy-tool" "Deploy app" "shell" #f ops))
    (check-true (custom-tool? custom))
    (check-equal? (custom-tool-name custom) "deploy-tool")))
