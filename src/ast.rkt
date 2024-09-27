#lang racket

;; @file ast.rkt
;; @brief Defines the abstract syntax tree (AST) structures for the LLM-MD language.

(provide (all-defined-out))

(require racket/contract
         racket/hash)

;; LLM-MD File

;; @struct llm-md-file
;; @field [messages (listof message?)] The list of messages in the file.
;; @brief Represents an LLM-MD file containing multiple messages.
(struct llm-md-file (messages) #:transparent)

;; Messages

;; @struct message
;; @field [chain agent-chain?] The agent chain associated with the message.
;; @field [content (listof message-content-item?)] The content of the message.
;; @brief Represents a message in the LLM-MD file.
(struct message (chain content) #:transparent)

;; Agent Chains and Operations

;; @struct agent-chain
;; @field [elements (listof agent-element?)] The elements of the agent chain.
;; @brief Represents a chain of agents.
(struct agent-chain (elements) #:transparent)

;; @struct agent-element
;; @field [agent agent?] The agent.
;; @field [operation (or/c operation? #f)] The operation connecting to the next agent (if any).
;; @brief Represents an agent element in the chain.
(struct agent-element (agent operation) #:transparent)

;; @struct agent
;; @field [identifier agent-identifier?] The agent identifier.
;; @brief Represents an agent.
(struct agent (identifier) #:transparent)

;; @struct terminator
;; @brief Represents a terminator in the agent chain.
(struct terminator () #:transparent)

;; @struct agent-identifier
;; @field [name string?] The name of the agent.
;; @brief Represents an agent identifier.
(struct agent-identifier (name) #:transparent)

;; @struct operation
;; @field [type symbol?] The type of operation ('fan-out, 'sequential, 'fan-in).
;; @brief Represents an operation between agents.
(struct operation (type) #:transparent)

;; @struct fan-out-chain
;; @field [source agent-element?] The source agent.
;; @field [targets (listof agent-element?)] The target agents.
;; @brief Represents a fan-out operation chain.
(struct fan-out-chain (source targets) #:transparent)

;; @struct fan-in-chain
;; @field [sources (listof agent-element?)] The source agents.
;; @field [target agent-element?] The target agent.
;; @brief Represents a fan-in operation chain.
(struct fan-in-chain (sources target) #:transparent)

;; @struct sequential-chain
;; @field [agents (listof agent-element?)] The sequence of agents.
;; @brief Represents a sequential chain of agents.
(struct sequential-chain (agents) #:transparent)

;; Message Content

;; @struct message-content-item
;; @brief Represents an item in the message content.
;; @note This is a generic type for union of all possible content item structs.

;; @struct text-content
;; @field [text string?] The text content.
;; @brief Represents plain text in the message content.
(struct text-content (text) #:transparent)

;; @struct link
;; @field [text string?] The display text.
;; @field [url string?] The URL.
;; @field [title (or/c string? #f)] Optional title.
;; @brief Represents a link in the message content.
(struct link (text url title) #:transparent)

;; @struct image
;; @field [alt-text string?] The alternative text for the image.
;; @field [url string?] The image URL.
;; @field [title (or/c string? #f)] Optional title.
;; @brief Represents an image in the message content.
(struct image (alt-text url title) #:transparent)

;; @struct llm-md-command
;; @field [force-modifier? boolean?] Indicates if the force modifier is present.
;; @field [content command-content?] The command content.
;; @brief Represents an LLM-MD command in the message content.
(struct llm-md-command (force-modifier? content) #:transparent)

;; @struct shell-command
;; @field [shell (or/c string? #f)] Optional shell name.
;; @field [command string?] The shell command.
;; @brief Represents a shell command.
(struct shell-command (shell command) #:transparent)

;; @struct variable-operation
;; @field [name string?] The variable name.
;; @field [value (or/c string? number? boolean? pending-response? llm-md-command? #f)]
;;        The value of the variable.
;; @brief Represents a variable operation.
(struct variable-operation (name value) #:transparent)

;; @struct pending-response
;; @brief Represents a pending response placeholder.
(struct pending-response () #:transparent)

;; @struct comment
;; @field [text string?] The comment text.
;; @brief Represents a comment in the message content.
(struct comment (text) #:transparent)

;; @struct escaped-text
;; @field [text string?] The escaped text.
;; @brief Represents escaped text in the message content.
(struct escaped-text (text) #:transparent)

;; @struct newline-content
;; @brief Represents a newline in the message content.
(struct newline-content () #:transparent)

;; Helper Functions

;; @brief Retrieves the operation type.
;; @param [op operation?] The operation.
;; @return [symbol?] The type of the operation.
(define (operation-type op)
  (operation-type op))

;; Predicates for message content items
(define message-content-item?
  (lambda (x)
    (or (text-content? x)
        (link? x)
        (image? x)
        (llm-md-command? x)
        (comment? x)
        (escaped-text? x)
        (newline-content? x))))

;; Predicates for agent elements
(define agent-element?
  (lambda (x)
    (or (agent? x)
        (terminator? x)
        (agent-chain? x)
        (fan-out-chain? x)
        (fan-in-chain? x)
        (sequential-chain? x)
        (parallel-chain? x))))
