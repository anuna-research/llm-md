#lang racket

#|
 @title{Tool Registry System}
 @author{LLM-MD Development Team}
 @date{2025-01-31}

 This module provides a comprehensive tool registry system with versioning,
 metadata management, and tool discovery capabilities for the LLM-MD tools system.
|#

(require racket/contract
         racket/logging
         racket/string
         racket/set
         "../parser/ast.rkt")

(provide (contract-out [register-tool!
                        (->* (string? hash?) (#:version string? #:force? boolean?) void?)]
                       [unregister-tool! (-> string? void?)]
                       [lookup-tool (->* (string? string?) (#:version string?) (or/c procedure? #f))]
                       [resolve-tool-version (-> string? string? string?)]
                       [get-tool-metadata (-> string? boolean? hash?)]
                       [get-all-registered-tools (-> (listof string?))]
                       [filter-tools-by-category (-> string? (listof string?))]
                       [format-tool-with-version (-> string? string?)]
                       [tool-exists? (-> string? boolean?)]
                       [list-tool-operations (-> string? (listof string?))]
                       [semver-compare (-> string? string? number?)]))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Registry Storage
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Global registry: tool-name -> versions-hash
(define TOOLS (make-hash))

;; Metadata storage: (tool-name . version) -> metadata-hash
(define TOOL-METADATA (make-hash))

;; Tool effects and categories for security model
(define TOOL-EFFECTS
  '(read-fs write-fs delete-fs exec-shell net-in net-out env-read env-write process-spawn))

(define TOOL-CATEGORIES '(file-system network process security development diagnostics))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tool Registration
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (register-tool! tool-name operations #:version [version "1.0.0"] #:force? [force? #f])
  "Register a tool with the given operations and version."
  (define versions-hash (hash-ref TOOLS tool-name (make-hash)))

  ;; Check for shadowing unless forced
  (when (and (hash-has-key? versions-hash version) (not force?))
    (log-warning "Tool ~a@~a already registered, use #:force? #t to override" tool-name version))

  ;; Register tool version
  (hash-set! versions-hash version operations)
  (hash-set! TOOLS tool-name versions-hash)

  ;; Create default metadata if not exists
  (define metadata-key (cons tool-name version))
  (unless (hash-has-key? TOOL-METADATA metadata-key)
    (hash-set! TOOL-METADATA
               metadata-key
               (make-hash `((name . ,tool-name) (version . ,version)
                                                (description . ,(format "~a tool operations"
                                                                        tool-name))
                                                (operations . ,(hash-keys operations))
                                                (effects . ())
                                                (category . development)
                                                (safe-mode-compatible . #t)
                                                (idempotent . #t)))))

  (log-info "Registered tool: ~a@~a with ~a operations"
            tool-name
            version
            (length (hash-keys operations))))

;; @function{unregister-tool!}
;; @description{Unregister a tool and all its versions}
;; @param[tool-name]{string?} The name of the tool to unregister
;; @returns{void?} Removes tool from registry
;; @example{(unregister-tool! "obsolete-tool")}
(define (unregister-tool! tool-name)
  "Unregister a tool and all its versions."
  (when (hash-has-key? TOOLS tool-name)
    (define versions-hash (hash-ref TOOLS tool-name))
    
    ;; Remove metadata for all versions
    (for ([version (hash-keys versions-hash)])
      (define metadata-key (cons tool-name version))
      (hash-remove! TOOL-METADATA metadata-key))
    
    ;; Remove tool from registry
    (hash-remove! TOOLS tool-name)
    
    (log-info "Unregistered tool: ~a" tool-name)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tool Lookup and Resolution
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; @function{lookup-tool}
;; @description{Look up a tool operation procedure by name and version}
;; @param[tool-name]{string?} The name of the tool to look up
;; @param[operation-name]{string?} The operation name within the tool
;; @param[version]{string?} The specific version (default: latest compatible)
;; @returns{(or/c procedure? #f)} The operation procedure or #f if not found
;; @example{(lookup-tool "file" "read" #:version "1.0.0")}
(define (lookup-tool tool-name operation-name #:version [version ""])
  (define resolved-version (resolve-tool-version tool-name version))
  (if resolved-version
      (let* ([versions-hash (hash-ref TOOLS tool-name #f)]
             [operations (hash-ref versions-hash resolved-version #f)])
        (if operations
            (hash-ref operations (string->symbol operation-name) #f)
            #f))
      #f))

(define (resolve-tool-version tool-name version-spec)
  "Resolve a version specification to an actual version."
  (define versions-hash (hash-ref TOOLS tool-name #f))
  (unless versions-hash
    (error 'resolve-tool "Unknown tool: ~a" tool-name))

  (cond
    ; No version specified, use latest
    [(string=? version-spec "") (find-latest-compatible-version versions-hash)]
    [(string=? version-spec "latest") (find-latest-version versions-hash)]
    [(hash-has-key? versions-hash version-spec) version-spec]
    [else (find-compatible-version versions-hash version-spec)]))

(define (find-latest-compatible-version versions-hash)
  "Find the latest compatible version."
  (define sorted-versions (sort (hash-keys versions-hash) (lambda (a b) (< (semver-compare a b) 0))))
  (if (null? sorted-versions)
      #f
      (last sorted-versions)))

(define (find-latest-version versions-hash)
  "Find the latest version."
  (find-latest-compatible-version versions-hash))

(define (find-compatible-version versions-hash version-spec)
  "Find a compatible version for the given spec."
  ;; For now, just return exact match or latest
  (if (hash-has-key? versions-hash version-spec)
      version-spec
      (find-latest-version versions-hash)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Metadata and Introspection
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (get-tool-metadata tool-name include-examples?)
  "Get metadata for a tool, optionally including examples."
  (define versions-hash (hash-ref TOOLS tool-name #f))
  (unless versions-hash
    (error 'get-tool-metadata "Unknown tool: ~a" tool-name))

  (define latest-version (find-latest-version versions-hash))
  (define metadata-key (cons tool-name latest-version))
  (define metadata (hash-ref TOOL-METADATA metadata-key (make-hash)))

  (if include-examples?
      (hash-set metadata 'examples (generate-tool-examples tool-name))
      metadata))

(define (generate-tool-examples tool-name)
  "Generate usage examples for a tool."
  (define operations (list-tool-operations tool-name))
  (for/list ([op operations])
    (format "@~a:~a $ arg1 arg2 --flag=value" tool-name op)))

(define (get-all-registered-tools)
  "Get list of all registered tool names."
  (hash-keys TOOLS))

(define (filter-tools-by-category category)
  "Filter tools by category."
  (filter (lambda (tool-name)
            (define metadata (get-tool-metadata tool-name #f))
            (eq? (hash-ref metadata 'category 'development) (string->symbol category)))
          (get-all-registered-tools)))

(define (format-tool-with-version tool-name)
  "Format tool name with its latest version."
  (define versions-hash (hash-ref TOOLS tool-name #f))
  (if versions-hash
      (let ([latest-version (find-latest-version versions-hash)])
        (format "~a@~a" tool-name latest-version))
      tool-name))

(define (tool-exists? tool-name)
  "Check if a tool is registered."
  (hash-has-key? TOOLS tool-name))

(define (list-tool-operations tool-name)
  "List all operations for a tool."
  (define versions-hash (hash-ref TOOLS tool-name (make-hash)))
  (if (hash-empty? versions-hash)
      '()
      (let* ([latest-version (find-latest-version versions-hash)]
             [operations (hash-ref versions-hash latest-version (make-hash))])
        (map symbol->string (hash-keys operations)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Version Utilities
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (semver-compare v1 v2)
  "Compare two semantic version strings. Returns -1, 0, or 1."
  (define (parse-version v)
    (map string->number (string-split v ".")))

  (define parts1 (parse-version v1))
  (define parts2 (parse-version v2))

  (let loop ([p1 parts1]
             [p2 parts2])
    (cond
      [(and (null? p1) (null? p2)) 0]
      [(null? p1) -1]
      [(null? p2) 1]
      [(< (car p1) (car p2)) -1]
      [(> (car p1) (car p2)) 1]
      [else (loop (cdr p1) (cdr p2))])))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit)

  (test-case "Tool registration and lookup"
    (define test-ops
      (hash 'read
            (lambda (path) (format "Reading ~a" path))
            'write
            (lambda (path content) (format "Writing to ~a" path))))

    (register-tool! "file" test-ops #:version "1.0.0")

    (check-true (tool-exists? "file"))
    (check-true (set=? (list->set (list-tool-operations "file")) (list->set '("write" "read"))))

    (define read-op (lookup-tool "file" "read"))
    (check-true (procedure? read-op))
    (check-equal? (read-op "test.txt") "Reading test.txt"))

  (test-case "Version resolution"
    (define ops-v1 (hash 'test (lambda () "v1")))
    (define ops-v2 (hash 'test (lambda () "v2")))

    (register-tool! "versioned" ops-v1 #:version "1.0.0")
    (register-tool! "versioned" ops-v2 #:version "2.0.0")

    (check-equal? (resolve-tool-version "versioned" "") "2.0.0")
    (check-equal? (resolve-tool-version "versioned" "1.0.0") "1.0.0"))

  (test-case "Semver comparison"
    (check-equal? (semver-compare "1.0.0" "1.0.0") 0)
    (check-equal? (semver-compare "1.0.0" "2.0.0") -1)
    (check-equal? (semver-compare "2.0.0" "1.0.0") 1)
    (check-equal? (semver-compare "1.2.3" "1.2.4") -1))

  (test-case "Tool metadata"
    (register-tool! "meta-test" (hash 'op1 void) #:version "1.0.0")
    (define metadata (get-tool-metadata "meta-test" #f))
    (check-equal? (hash-ref metadata 'name) "meta-test")
    (check-equal? (hash-ref metadata 'version) "1.0.0")))
