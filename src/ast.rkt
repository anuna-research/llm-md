#lang racket

(provide (all-defined-out))

(require racket/contract)

;; @brief Represents an LLM-MD file
(struct llm-md-file (messages) #:transparent)

;; @brief Represents a generic message
(struct message (content) #:transparent)

;; @brief Represents an agent message with a chain and content
(struct agent-message (chain content) #:transparent)

;; @brief Represents a context message with YAML content
(struct context-message (yaml-content) #:transparent)

;; Chain-related structures
(struct agent-chain (agents) #:transparent)
(struct fan-out-chain (source targets destination) #:transparent)
(struct sequential-chain (agents) #:transparent)
(struct agent-list (agents) #:transparent)
(struct balanced-target-list (targets) #:transparent)
(struct parallel-chain (agent sub-chains) #:transparent)

;; Other AST structures
(struct agent-identifier (name) #:transparent)
(struct message-terminator () #:transparent)
(struct yaml-content (items) #:transparent)
(struct yaml-item (key value) #:transparent)
(struct yaml-block (items) #:transparent)
(struct yaml-list (items) #:transparent)
(struct link (text url title) #:transparent)
(struct image (alt-text url title) #:transparent)
(struct llm-md-command (force-modifier? content) #:transparent)
(struct shell-command (shell command) #:transparent)
(struct variable-operation (name value) #:transparent)
(struct pending-response () #:transparent)
(struct comment (text) #:transparent)
(struct escaped-text (text) #:transparent)

;; @brief Retrieves agents from different chain types
;; @param chain The chain structure to extract agents from
;; @return A list of agents
(define/contract (get-chain-agents chain)
  (-> (or/c agent-chain? sequential-chain? fan-out-chain?) list?)
  (cond
    [(agent-chain? chain) (agent-chain-agents chain)]
    [(sequential-chain? chain) (sequential-chain-agents chain)]
    [(fan-out-chain? chain) (list (fan-out-chain-source chain)
                                  (fan-out-chain-targets chain)
                                  (fan-out-chain-destination chain))]
    [else (error "Unknown chain type")]))
