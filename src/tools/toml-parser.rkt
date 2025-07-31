#lang racket

(require racket/contract
         racket/string
         racket/match
         toml
         "../logging.rkt")

(provide (contract-out
  [parse-toml-string (-> string? hash?)]
  [parse-toml-file (-> path-string? hash?)]
  [parse-tool-from-toml (-> hash? string? custom-tool?)]
  [parse-operations-from-toml (-> hash? hash?)]))

(require "../parser/ast.rkt")

;; TOML parsing using the official toml package

(define (parse-toml-string content)
  "Parse TOML string into hash table structure using official toml library"
  (with-handlers ([exn:fail? (λ (e) 
                               (log-error "TOML parsing error: ~a" (exn-message e))
                               (error 'parse-toml-string "Invalid TOML content: ~a" (exn-message e)))])
    (parse-toml content)))

(define (parse-toml-file file-path)
  "Parse TOML file into hash table structure"
  (with-handlers ([exn:fail:filesystem? (λ (e) 
                                           (log-error "File error reading ~a: ~a" file-path (exn-message e))
                                           (error 'parse-toml-file "Cannot read file ~a: ~a" file-path (exn-message e)))]
                  [exn:fail? (λ (e) 
                               (log-error "TOML parsing error in ~a: ~a" file-path (exn-message e))
                               (error 'parse-toml-file "Invalid TOML in ~a: ~a" file-path (exn-message e)))])
    (define content (file->string file-path))
    (parse-toml-string content)))

;; Parse tool definition from TOML hash
(define (parse-tool-from-toml toml-data source-path)
  "Parse a custom tool from TOML hash structure"
  (define tool-section (hash-ref toml-data 'tool #f))
  (unless tool-section
    (error 'parse-tool "Missing [tool] section in ~a" source-path))
  
  (define name (hash-ref tool-section 'name))
  (define description (hash-ref tool-section 'description ""))
  (define version (hash-ref tool-section 'version "1.0.0"))
  (define tool-type (hash-ref tool-section 'type "shell"))
  (define safe-mode (hash-ref tool-section 'safe_mode #t))
  
  ;; Get operations section - navigate nested structure
  (define operations-hash 
    (or (and (hash-has-key? tool-section 'operations)
             (hash-ref tool-section 'operations))
        (make-hash)))
  (define parsed-operations (parse-operations-from-toml operations-hash))
  
  (custom-tool name description tool-type safe-mode parsed-operations))

;; Parse operations from TOML
(define (parse-operations-from-toml operations-hash)
  "Parse operations hash from TOML into custom-operation structs"
  (define result (make-hash))
  
  (for ([(op-name op-config) (in-hash operations-hash)])
    (hash-set! result (string->symbol (symbol->string op-name))
               (parse-custom-operation op-config)))
  
  result)

(define (parse-custom-operation op-config)
  "Parse a single operation config into custom-operation struct"
  (define command (hash-ref op-config 'command ""))
  (define args (hash-ref op-config 'args '()))
  (define flags (hash-ref op-config 'flags '()))
  (define config (hash-copy op-config))
  
  ;; Remove standard fields from config
  (hash-remove! config 'command)
  (hash-remove! config 'args)
  (hash-remove! config 'flags)
  
  (custom-operation command args flags config))

;; Parse tools from context message format
(define (parse-tools-from-context context-hash)
  "Parse tools from context message TOML format"
  (define tools-section (hash-ref context-hash 'tools (make-hash)))
  (define result '())
  
  (for ([(tool-name tool-config) (in-hash tools-section)])
    (define tool (parse-tool-from-context-config (symbol->string tool-name) tool-config))
    (set! result (cons tool result)))
  
  result)

(define (parse-tool-from-context-config tool-name config)
  "Parse tool from context message config format"
  (define description (hash-ref config 'description "Custom tool"))
  (define tool-type (hash-ref config 'type "shell"))
  (define safe-mode (hash-ref config 'safe_mode #t))
  (define operations (hash-ref config 'operations (make-hash)))
  
  (custom-tool tool-name description tool-type safe-mode
               (parse-operations-from-toml operations)))

(provide parse-tools-from-context)
