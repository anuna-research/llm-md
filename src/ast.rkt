#lang racket

(provide (all-defined-out))

(require racket/contract
         racket/hash)

;; LLM-MD file structure
(struct llm-md-file (messages) #:transparent)

;; Message structures
(struct message (content) #:transparent)
(struct agent-message (chain content) #:transparent)
(struct context-message (toml-data) #:transparent)

;; Chain-related structures
(struct sequential-chain (agents) #:transparent)
(struct fan-out-chain (source targets destination) #:transparent)
(struct parallel-chain (agent sub-chains) #:transparent)
(struct agent-identifier (name) #:transparent)
(struct message-terminator () #:transparent)

;; Other LLM-MD structures
(struct link (text url title) #:transparent)
(struct image (alt-text url title) #:transparent)
(struct llm-md-command (force-modifier? content) #:transparent)
(struct shell-command (shell command) #:transparent)
(struct variable-operation (name value) #:transparent)
(struct pending-response () #:transparent)
(struct comment (text) #:transparent)
(struct escaped-text (text) #:transparent)

;; TOML content
(struct toml-content (data) #:transparent)
