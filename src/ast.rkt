#lang racket

(provide (all-defined-out))

(struct llm-md-file (messages) #:transparent)
(struct agent-message (chain content) #:transparent)
(struct context-message (yaml-content) #:transparent)
(struct agent-chain (agents) #:transparent)
(struct ai-content (text) #:transparent)
(struct yaml-item (key value) #:transparent)
(struct link (text url title) #:transparent)
(struct image (alt-text url title) #:transparent)
(struct simple-file-insertion (filename) #:transparent)
(struct recursive-file-insertion (filename) #:transparent)
(struct shell-command (shell command) #:transparent)
(struct comment (text) #:transparent)
(struct escaped-text (text) #:transparent)
(struct future-response-command (command) #:transparent)
