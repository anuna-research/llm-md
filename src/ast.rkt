#lang racket

(provide (all-defined-out))

(require racket/contract
         racket/hash)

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

;; Other LLM-MD structures
(struct agent-identifier (name) #:transparent)
(struct message-terminator () #:transparent)
(struct link (text url title) #:transparent)
(struct image (alt-text url title) #:transparent)
(struct llm-md-command (force-modifier? content) #:transparent)
(struct shell-command (shell command) #:transparent)
(struct variable-operation (name value) #:transparent)
(struct pending-response () #:transparent)
(struct comment (text) #:transparent)
(struct escaped-text (text) #:transparent)

;; YAML-related structures
(struct yaml-content (document) #:transparent)
(struct yaml-string (value) #:transparent
  #:property prop:custom-write
  (lambda (obj port mode)
    (fprintf port "#<yaml-string ~s>" (yaml-string-value obj))))
(struct yaml-number (value) #:transparent)
(struct yaml-boolean (value) #:transparent)
(struct yaml-null () #:transparent)
(struct yaml-multi-line-string (style lines) #:transparent
  #:property prop:custom-write
  (lambda (obj port mode)
    (fprintf port "#<yaml-multi-line-string ~a ~s>"
             (yaml-multi-line-string-style obj)
             (yaml-multi-line-string-lines obj))))
(struct yaml-mapping (entries) #:transparent)
(struct yaml-map-entry (key value) #:transparent)
(struct yaml-sequence (items) #:transparent)
(struct yaml-key (value) #:transparent)

;; helper function to join multi-line string lines
(define (join-multi-line-string mls)
  (string-join (yaml-multi-line-string-lines mls)
               (if (eq? (yaml-multi-line-string-style mls) 'literal) "\n" " ")))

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

;; @brief Converts a YAML node to a Racket value
;; @param node A YAML node (scalar, mapping, or sequence)
;; @return A Racket value representing the YAML node
(define/contract (yaml-node->racket-value node)
  (-> (or/c yaml-string? yaml-number? yaml-boolean? yaml-null?
            yaml-multi-line-string? yaml-mapping? yaml-sequence?)
      any/c)
   (cond
    [(yaml-string? node) (yaml-string-value node)]
    [(yaml-number? node) (yaml-number-value node)]
    [(yaml-boolean? node) (yaml-boolean-value node)]
    [(yaml-null? node) null]
    [(yaml-multi-line-string? node) (join-multi-line-string node)]
    [(yaml-mapping? node)
     (for/hash ([(key value) (in-dict (yaml-mapping->hash node))])
       (values (yaml-key-value key) (yaml-node->racket-value value)))]
    [(yaml-sequence? node)
     (map yaml-node->racket-value (yaml-sequence-items node))]
    [else (error "Unknown YAML node type")]))

;; @brief Converts a YAML mapping to a hash table
;; @param mapping A YAML mapping structure
;; @return A hash table representing the YAML mapping
(define/contract (yaml-mapping->hash mapping)
  (-> yaml-mapping? hash?)
  (for/hash ([entry (yaml-mapping-entries mapping)])
    (values (yaml-key-value (yaml-map-entry-key entry))
            (yaml-map-entry-value entry))))

;; @brief Converts a Racket value to a YAML node
;; @param value A Racket value
;; @return A YAML node representing the Racket value
(define/contract (racket-value->yaml-node value)
  (-> any/c (or/c yaml-string? yaml-number? yaml-boolean? yaml-null?
                  yaml-mapping? yaml-sequence?))
  (cond
    [(string? value) (yaml-string value)]
    [(number? value) (yaml-number value)]
    [(boolean? value) (yaml-boolean value)]
    [(null? value) (yaml-null)]
    [(hash? value)
     (yaml-mapping
      (for/list ([(key value) (in-hash value)])
        (yaml-map-entry (yaml-key (format "~a" key))
                        (racket-value->yaml-node value))))]
    [(list? value)
     (yaml-sequence (map racket-value->yaml-node value))]
    [else (yaml-string (format "~a" value))]))

;; @brief Merges two YAML mappings
;; @param mapping1 The first YAML mapping
;; @param mapping2 The second YAML mapping
;; @return A new YAML mapping containing the merged key-value pairs
(define/contract (merge-yaml-mappings mapping1 mapping2)
  (-> yaml-mapping? yaml-mapping? yaml-mapping?)
  (define merged-hash (hash-union (yaml-mapping->hash mapping1)
                                  (yaml-mapping->hash mapping2)
                                  #:combine (lambda (v1 v2) v2)))
  (yaml-mapping
   (for/list ([(key value) (in-hash merged-hash)])
     (yaml-map-entry (yaml-key key) value))))

;; @brief Retrieves a value from a YAML mapping by key
;; @param mapping The YAML mapping to search
;; @param key The key to look up
;; @return The corresponding value if found, or #f if not found
(define/contract (yaml-mapping-ref mapping key)
  (-> yaml-mapping? string? (or/c #f any/c))
  (hash-ref (yaml-mapping->hash mapping) key #f))

;; handle YAML scalar values
(define (create-yaml-scalar value)
  (cond
    [(string? value) (yaml-string value)]
    [(number? value) (yaml-number value)]
    [(boolean? value) (yaml-boolean value)]
    [(null? value) (yaml-null)]
    [else (yaml-string (format "~a" value))]))

;; Update the yaml-mapping-set function
(define/contract (yaml-mapping-set mapping key value)
  (-> yaml-mapping? string? any/c yaml-mapping?)
  (define new-hash (hash-set (yaml-mapping->hash mapping) key (create-yaml-scalar value)))
  (yaml-mapping
   (for/list ([(k v) (in-hash new-hash)])
     (yaml-map-entry (yaml-key k) v))))
