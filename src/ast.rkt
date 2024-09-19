#lang racket

(provide (all-defined-out))

(require racket/contract
         racket/hash)

;; LLM-MD file structure
(struct llm-md-file (messages) #:transparent)

;; Message structures
(struct message (content) #:transparent)
(struct agent-message (chain content) #:transparent)
(struct context-message (toml-content) #:transparent)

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

;; TOML-related structures
(struct toml-content (expressions) #:transparent)
(struct toml-table (key entries) #:transparent)
(struct toml-array (items) #:transparent)
(struct toml-array-table (key items) #:transparent)
(struct toml-key-value (key value) #:transparent)
(struct toml-string (value) #:transparent)
(struct toml-integer (value) #:transparent)
(struct toml-float (value) #:transparent)
(struct toml-boolean (value) #:transparent)
(struct toml-datetime (value) #:transparent)

;; @brief Converts a TOML node to a Racket value
;; @param node A TOML node (string, integer, float, boolean, datetime, array, or table)
;; @return A Racket value representing the TOML node
(define/contract (toml-node->racket-value node)
  (-> (or/c toml-string? toml-integer? toml-float? toml-boolean? toml-datetime? toml-array? toml-table?)
      any/c)
  (cond
    [(toml-string? node) (toml-string-value node)]
    [(toml-integer? node) (toml-integer-value node)]
    [(toml-float? node) (toml-float-value node)]
    [(toml-boolean? node) (toml-boolean-value node)]
    [(toml-datetime? node) (toml-datetime-value node)]
    [(toml-array? node)
     (map toml-node->racket-value (toml-array-items node))]
    [(toml-table? node)
     (for/hash ([(key value) (in-dict (toml-table->hash node))])
       (values key (toml-node->racket-value value)))]
    [else (error "Unknown TOML node type")]))

;; @brief Converts a TOML table to a hash table
;; @param table A TOML table structure
;; @return A hash table representing the TOML table
(define/contract (toml-table->hash table)
  (-> toml-table? hash?)
  (for/hash ([entry (toml-table-entries table)])
    (values (toml-key-value-key entry)
            (toml-key-value-value entry))))

;; @brief Converts a Racket value to a TOML node
;; @param value A Racket value
;; @return A TOML node representing the Racket value
(define/contract (racket-value->toml-node value)
  (-> any/c (or/c toml-string? toml-integer? toml-float? toml-boolean? toml-datetime? toml-array? toml-table?))
  (cond
    [(string? value) (toml-string value)]
    [(integer? value) (toml-integer value)]
    [(flonum? value) (toml-float value)]
    [(boolean? value) (toml-boolean value)]
    [(date? value) (toml-datetime value)]
    [(list? value)
     (toml-array (map racket-value->toml-node value))]
    [(hash? value)
     (toml-table #f
      (for/list ([(key value) (in-hash value)])
        (toml-key-value (symbol->string key) (racket-value->toml-node value))))]
    [else (toml-string (format "~a" value))]))

;; @brief Retrieves a value from a TOML table by key
;; @param table The TOML table to search
;; @param key The key to look up
;; @return The corresponding value if found, or #f if not found
(define/contract (toml-table-ref table key)
  (-> toml-table? string? (or/c #f any/c))
  (hash-ref (toml-table->hash table) key #f))

;; @brief Sets a value in a TOML table
;; @param table The TOML table to modify
;; @param key The key to set
;; @param value The value to set
;; @return A new TOML table with the updated key-value pair
(define/contract (toml-table-set table key value)
  (-> toml-table? string? any/c toml-table?)
  (define new-entries
    (cons (toml-key-value key (racket-value->toml-node value))
          (filter (lambda (kv) (not (equal? (toml-key-value-key kv) key)))
                  (toml-table-entries table))))
  (toml-table (toml-table-key table) new-entries))

;; @brief Merges two TOML tables
;; @param table1 The first TOML table
;; @param table2 The second TOML table
;; @return A new TOML table containing the merged key-value pairs
(define/contract (merge-toml-tables table1 table2)
  (-> toml-table? toml-table? toml-table?)
  (define merged-entries
    (for/fold ([entries (toml-table-entries table1)])
              ([(key value) (in-dict (toml-table->hash table2))])
      (toml-table-set (toml-table #f entries) key value)))
  (toml-table #f merged-entries))
