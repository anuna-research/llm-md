#lang racket

(require racket/contract
         racket/system
         racket/port
         racket/pretty
         racket/file
         racket/path
         racket/string
         racket/list
         json
         "../logging.rkt"
         "../llms/api.rkt"
         "../parser/ast.rkt"
         "../parser/parser.rkt"
         "interpreter.rkt"
         "evaluation.rkt"
         "constants.rkt"
         "environment.rkt"
         "fix-diff.rkt"
         "fuzzy-match.rkt") ; Add fuzzy-match requirement

(provide (contract-out [apply-changes-from-conversation (-> path-string? void?)]
                       [revert-changes-from-conversation
                        (->* (path-string?) ((or/c path-string? #f)) void?)]
                       [patch-mode? (parameter/c boolean?)]
                       [fuzzy-patch? (parameter/c boolean?)]
                       [clear-patches-cache! (-> void?)]
                       [set-patches-cache! (-> hash? void?)]
                       [ensure-cache-dir (-> void?)]))

#|
 @title{Patch Management Module}
 @author{Anuna Research}
 @date{2025}

 This module provides functionality for extracting and applying patches
 from LLM conversation files. It supports both simplified and unified diff formats,
 as well as three types of patches: Update, Create, and Delete.
|#

;; Parameters
(define fuzzy-patch? (make-parameter #f))
(define patch-mode? (make-parameter #f))

;; Constants
(define PATCHES_CACHE_FILE (build-path (find-system-path 'pref-dir) "llm-md" "patches-cache.json"))

;; Fuzzy matching thresholds
(define FUZZY_MATCH_MIN_SCORE 50) ; Minimum score for fuzzy match acceptance
(define FUZZY_MATCH_THRESHOLD 0.6) ; Minimum ratio for fuzzy match acceptance

;; Regex patterns for patch extraction
(define PATCH_REGEX #px"#### *-- Begin Patch -- *\n([\\s\\S]*?)#### *-- End Patch --")
(define HEADER_REGEX #px"##### (Update|Create|Delete): ([^\n]+)")
(define CODE_BLOCK_REGEX #px"```(?:diff)?\n([\\s\\S]*?)\n```")

;; Cache for tracking applied patches
(define applied-patches-cache (make-hash))

;; Helper functions for testing - add these after the cache definition
(define (clear-patches-cache!)
  (set! applied-patches-cache (make-hash)))

(define (set-patches-cache! new-cache)
  (set! applied-patches-cache new-cache))

;; @function ensure-cache-dir
;; @description Ensures the cache directory exists
;; @returns void?
(define (ensure-cache-dir)
  (define dir (path-only PATCHES_CACHE_FILE))
  (when dir
    (unless (directory-exists? dir)
      (log-debug "Creating cache directory: ~a" dir)
      (make-directory* dir))))

;; @function extract-patches
;; @description Extracts all patch blocks from text
;; @param text string? The text containing patches
;; @returns (listof string?) List of patch text blocks
(define (extract-patches text)
  (let ([matches (regexp-match* PATCH_REGEX text #:match-select values)])
    (log-debug "Found ~a patch blocks in text" (length matches))
    (for ([match matches]
          [i (in-naturals)])
      (log-debug "Patch ~a: ~a chars" i (string-length (second match))))
    (map second matches)))

;; @function parse-patch
;; @description Parses a single patch block to extract metadata
;; @param patch-text string? The patch text block
;; @returns hash? Hash containing type, filepath, and contents
(define (parse-patch patch-text)
  (let* ([header-match (regexp-match HEADER_REGEX patch-text)]
         [type (if header-match
                   (second header-match)
                   #f)]
         [filepath (if header-match
                       (string-trim (third header-match))
                       #f)]
         [code-match (regexp-match CODE_BLOCK_REGEX patch-text)]
         [contents (if code-match
                       (second code-match)
                       "")])
    (hash 'type type 'filepath filepath 'contents contents)))

;; @function is-simplified-diff?
;; @description Checks if content is in simplified diff format
;; @param content string? The content to check
;; @returns boolean? True if simplified diff, false otherwise
(define (is-simplified-diff? content)
  (let* ([lines (string-split content "\n")]
         ;; Check if all non-empty lines start with space, +, or -
         [all-lines-formatted (for/and ([line (in-list lines)])
                                (or (string=? line "")
                                    (string=? line "```diff")
                                    (string=? line "```")
                                    (string-prefix? line " ")
                                    (string-prefix? line "+")
                                    (string-prefix? line "-")))])
    ;; Return true if it looks like a simplified diff
    all-lines-formatted))

;; @function parse-simplified-diff
;; @description Parses a simplified diff and converts to a format suitable for patch application
;; @param simplified-diff string? The simplified diff content
;; @returns (listof (cons symbol? string?)) List of (type . line) pairs
(define (parse-simplified-diff simplified-diff)
  (let* ([lines (string-split simplified-diff "\n")]
         ;; Ignore the first line if it's "```diff" and the last line if it's "```"
         [clean-lines
          (cond
            [(and (> (length lines) 1) (string=? (car lines) "```diff") (string=? (last lines) "```"))
             (drop-right (cdr lines) 1)]
            [(and (> (length lines) 0) (string=? (car lines) "```diff")) (cdr lines)]
            [(and (> (length lines) 0) (string=? (last lines) "```")) (drop-right lines 1)]
            [else lines])])
    (filter-map (lambda (line)
                  (cond
                    [(string=? line "") #f] ; Skip empty lines
                    [(string-prefix? line " ") (cons 'context (substring line 1))]
                    [(string-prefix? line "+") (cons 'add (substring line 1))]
                    [(string-prefix? line "-") (cons 'remove (substring line 1))]
                    [else #f])) ; Ignore lines that don't start with space, +, or -
                clean-lines)))

;; @function calculate-line-similarity
;; @description Calculates similarity between two lines using fuzzy matching
;; @param line1 string? First line to compare
;; @param line2 string? Second line to compare
;; @returns number? Similarity score between 0 and 1
(define (calculate-line-similarity line1 line2)
  (let* ([line1-clean (string-trim line1)]
         [line2-clean (string-trim line2)])
    (cond
      ;; Exact match gets perfect score
      [(string=? line1-clean line2-clean) 1.0]
      ;; Empty lines
      [(and (string=? line1-clean "") (string=? line2-clean "")) 1.0]
      [(or (string=? line1-clean "") (string=? line2-clean "")) 0.0]
      ;; Use fuzzy matching - try both directions to get better results
      [else
       (let-values ([(found1? score1 matches1) (fuzzy-match line1-clean line2-clean)])
         (let-values ([(found2? score2 matches2) (fuzzy-match line2-clean line1-clean)])
           (let ([best-score (max (if found1? score1 0) (if found2? score2 0))])
             (if (> best-score 0)
                 ;; Normalize score to 0-1 range, with better scaling
                 (min 1.0 (/ best-score 150.0)) ; Adjusted scaling factor
                 0.0))))])))

;; @function find-context-in-file-fuzzy
;; @description Finds the best matching position for context lines using fuzzy matching
;; @param file-lines (listof string?) File lines
;; @param context-lines (listof string?) Context lines to match
;; @param min-score number? Minimum acceptable similarity score
;; @returns (or/c exact-positive-integer? #f) Line number or #f if not found
(define (find-context-in-file-fuzzy file-lines context-lines [min-score FUZZY_MATCH_THRESHOLD])
  (if (null? context-lines)
      #f
      (let* ([context-count (length context-lines)]
             [max-start (max 0 (- (length file-lines) context-count))]
             [best-match #f]
             [best-score 0.0])

        ;; Try each possible starting position
        (for ([start-idx (in-range 0 (+ max-start 1))])
          (let* ([available-lines (- (length file-lines) start-idx)]
                 [segment-size (min context-count available-lines)])
            (when (> segment-size 0)
              (let* ([file-segment (take (drop file-lines start-idx) segment-size)]
                     [context-segment (take context-lines segment-size)]
                     [total-score 0.0])

                ;; Calculate total similarity for this segment
                (for ([ctx-line (in-list context-segment)]
                      [file-line (in-list file-segment)])
                  (let ([similarity (calculate-line-similarity ctx-line file-line)])
                    (set! total-score (+ total-score similarity))))

                ;; Calculate average score
                (let ([avg-score (/ total-score segment-size)])
                  ;; Update best match if this is better
                  (when (and (>= avg-score min-score) (> avg-score best-score))
                    (set! best-score avg-score)
                    (set! best-match (+ start-idx 1)))))))) ; 1-based line number

        (when best-match
          (log-debug "Found fuzzy context match at line ~a with score ~a" best-match best-score))

        best-match)))

;; @function find-context-in-file
;; @description Enhanced version that tries exact matching first, then fuzzy matching
;; @param file-lines (listof string?) File lines
;; @param context-lines (listof string?) Context lines to match
;; @returns (or/c exact-positive-integer? #f) Line number or #f if not found
(define (find-context-in-file file-lines context-lines)
  (if (null? context-lines)
      #f
      ;; First try exact matching
      (let ([exact-match (find-context-exact file-lines context-lines)])
        (if exact-match
            (begin
              (log-debug "Found exact context match at line ~a" exact-match)
              exact-match)
            ;; If exact matching fails, try fuzzy matching
            (begin
              (log-debug "Exact match failed, trying fuzzy matching...")
              (find-context-in-file-fuzzy file-lines context-lines))))))

;; @function find-context-exact
;; @description Original exact matching implementation
;; @param file-lines (listof string?) File lines
;; @param context-lines (listof string?) Context lines to match
;; @returns (or/c exact-positive-integer? #f) Line number or #f if not found
(define (find-context-exact file-lines context-lines)
  (let loop ([i 0])
    (cond
      [(> (+ i (length context-lines)) (length file-lines)) #f]
      [(for/and ([ctx (in-list context-lines)]
                 [line (in-list (drop file-lines i))])
         (string=? ctx line))
       (add1 i)] ; 1-based line number
      [else (loop (add1 i))])))

;; @function generate-unified-diff
;; @description Generates a unified diff from a simplified diff
;; @param filepath string? Path to the original file
;; @param simplified-diff string? The simplified diff content
;; @returns string? A git-compatible unified diff
(define (generate-unified-diff filepath simplified-diff)
  (if (not (file-exists? filepath))
      (error 'generate-unified-diff "File does not exist: ~a" filepath)
      (let* ([file-content (file->string filepath)]
             [file-lines (string-split file-content "\n")]
             [parsed-diff (parse-simplified-diff simplified-diff)]
             [context-chunks (group-into-chunks parsed-diff)])
        (string-append (format "diff --git a/~a b/~a\n" filepath filepath)
                       (format "--- a/~a\n" filepath)
                       (format "+++ b/~a\n" filepath)
                       (string-join (map (lambda (chunk)
                                           (generate-chunk-diff file-lines chunk filepath))
                                         context-chunks)
                                    "\n")))))

;; @function group-into-chunks
;; @description Groups diff operations into chunks based on context
;; @param diff-ops (listof (cons symbol? string?)) Parsed diff operations
;; @returns (listof (listof (cons symbol? string?))) List of chunks
(define (group-into-chunks diff-ops)
  ;; This is a simplified version - in a real implementation, you'd
  ;; be smarter about how you split into chunks
  (if (null? diff-ops)
      '()
      (list diff-ops)))

;; @function generate-chunk-diff
;; @description Generates a unified diff chunk for a set of operations
;; @param file-lines (listof string?) Original file lines
;; @param chunk (listof (cons symbol? string?)) Chunk operations
;; @param filepath string? Path to the file
;; @returns string? Unified diff chunk
(define (generate-chunk-diff file-lines chunk filepath)
  ;; Find the start line in the file
  (let* ([context-lines (filter (lambda (op) (eq? (car op) 'context)) chunk)]
         [first-context-lines (take context-lines (min 3 (length context-lines)))]

         ;; Find match position in file for the context
         [context-pattern (map cdr first-context-lines)]
         [match-line (find-context-in-file file-lines context-pattern)]

         ;; Use found position or fall back to line 1
         [start-line (or match-line 1)]

         [removed-count (count (lambda (op) (eq? (car op) 'remove)) chunk)]
         [added-count (count (lambda (op) (eq? (car op) 'add)) chunk)]
         [context-count (count (lambda (op) (eq? (car op) 'context)) chunk)]

         [old-count (+ removed-count context-count)]
         [new-count (+ added-count context-count)]

         [header (format "@@ -~a,~a +~a,~a @@\n" start-line old-count start-line new-count)]
         [content (string-join (map (lambda (op)
                                      (case (car op)
                                        [(context) (string-append " " (cdr op))]
                                        [(add) (string-append "+" (cdr op))]
                                        [(remove) (string-append "-" (cdr op))]))
                                    chunk)
                               "\n")])
    (string-append header content)))

;; @function apply-simplified-diff
;; @description Directly applies a simplified diff to a file
;; @param target-file string? Path to the file
;; @param diff string? The simplified diff content
;; @returns boolean? Success or failure
(define (apply-simplified-diff target-file diff)
  (with-handlers ([exn:fail? (lambda (e)
                               (log-error "Failed to apply simplified diff: ~a" (exn-message e))
                               #f)])
    (let* ([file-content (if (file-exists? target-file)
                             (file->string target-file)
                             "")]
           [file-lines (string-split file-content "\n")]
           [parsed-diff (parse-simplified-diff diff)]
           [updated-lines (apply-diff-operations file-lines parsed-diff)])

      (when updated-lines
        (with-output-to-file target-file
                             (lambda ()
                               (display (string-join updated-lines "\n"))
                               (newline)) ; Always add a trailing newline
                             #:exists 'replace)
        #t))))

;; @function apply-diff-operations
;; @description Applies diff operations to file lines using fuzzy matching for context
;; @param file-lines (listof string?) Original file lines
;; @param diff-ops (listof (cons symbol? string?)) Parsed diff operations
;; @returns (or/c (listof string?) #f) Updated lines or #f on failure
(define (apply-diff-operations file-lines diff-ops)
  (let loop ([remaining-lines file-lines]
             [ops diff-ops]
             [result '()]
             [line-idx 0])
    (cond
      ;; No more operations, return the result with remaining lines
      [(null? ops) (append (reverse result) remaining-lines)]

      ;; No more lines but still have operations
      [(null? remaining-lines)
       (if (andmap (lambda (op) (eq? (car op) 'add)) ops)
           ;; Only additions remaining, add them all
           (append (reverse result) (map cdr ops))
           ;; Can't handle other operations with no more lines
           #f)]

      [else
       (let ([op (car ops)]
             [current-line (car remaining-lines)])
         (case (car op)
           [(context)
            ;; Try exact match first
            (if (string=? (cdr op) current-line)
                ;; Exact match, consume both
                (loop (cdr remaining-lines) (cdr ops) (cons current-line result) (add1 line-idx))
                ;; Try fuzzy matching for context
                (let ([fuzzy-match-pos (find-fuzzy-line-in-remaining remaining-lines (cdr op))])
                  (if fuzzy-match-pos
                      ;; Found fuzzy match, skip lines until the match
                      (let* ([lines-to-skip (take remaining-lines fuzzy-match-pos)]
                             [matched-line (list-ref remaining-lines fuzzy-match-pos)]
                             [new-result (append (reverse lines-to-skip) result)])
                        (log-debug "Using fuzzy match for context line: '~a' -> '~a'"
                                   (cdr op)
                                   matched-line)
                        (loop (drop remaining-lines (+ fuzzy-match-pos 1))
                              (cdr ops)
                              (cons matched-line (reverse new-result))
                              (+ line-idx fuzzy-match-pos 1)))
                      ;; No match found
                      #f)))]

           ;; Add new line without advancing in original file
           [(add) (loop remaining-lines (cdr ops) (cons (cdr op) result) line-idx)]

           [(remove)
            ;; Try exact match first, then fuzzy match for removal
            (if (string=? (cdr op) current-line)
                ;; Exact match, skip this line
                (loop (cdr remaining-lines) (cdr ops) result (add1 line-idx))
                ;; Try fuzzy matching for removal
                (let ([fuzzy-match-pos (find-fuzzy-line-in-remaining remaining-lines (cdr op))])
                  (if fuzzy-match-pos
                      (begin
                        (log-debug "Using fuzzy match for removal: '~a' -> '~a'"
                                   (cdr op)
                                   (list-ref remaining-lines fuzzy-match-pos))
                        ;; Skip lines up to and including the fuzzy match
                        (loop (drop remaining-lines (+ fuzzy-match-pos 1))
                              (cdr ops)
                              (append (reverse (take remaining-lines fuzzy-match-pos)) result)
                              (+ line-idx fuzzy-match-pos 1)))
                      ;; No fuzzy match found either
                      #f)))]))])))

;; @function find-fuzzy-line-in-remaining
;; @description Finds a line using fuzzy matching in remaining lines
;; @param lines (listof string?) Remaining lines
;; @param target string? Line to find
;; @param max-distance exact-nonnegative-integer? Maximum lines to search ahead
;; @returns (or/c exact-nonnegative-integer? #f) Position or #f
(define (find-fuzzy-line-in-remaining lines target [max-distance 10])
  (let ([search-range (min (length lines) max-distance)]
        [best-match #f]
        [best-score 0.0])

    (for ([i (in-range 0 search-range)])
      (let* ([candidate (list-ref lines i)]
             [similarity (calculate-line-similarity target candidate)])
        (when (and (>= similarity FUZZY_MATCH_THRESHOLD) (> similarity best-score))
          (set! best-score similarity)
          (set! best-match i))))

    (when best-match
      (log-debug "Found fuzzy line match at position ~a with score ~a" best-match best-score))

    best-match))

;; @function take-while
;; @description Takes elements from list while predicate is true
;; @param pred (-> any/c boolean?) Predicate function
;; @param lst list? Input list
;; @returns list? Elements taken while predicate is true
(define (take-while pred lst)
  (let loop ([lst lst]
             [result '()])
    (cond
      [(null? lst) (reverse result)]
      [(pred (car lst)) (loop (cdr lst) (cons (car lst) result))]
      [else (reverse result)])))

;; @function convert-to-git-diff
;; @description Converts patch content to git diff format
;; @param patch-hash hash? Parsed patch information
;; @returns string? Git-compatible diff content
(define (convert-to-git-diff patch-hash)
  (let ([type (hash-ref patch-hash 'type)]
        [filepath (hash-ref patch-hash 'filepath)]
        [contents (hash-ref patch-hash 'contents)])
    (match type
      ; For updates, check if it's a simplified diff or unified diff
      ["Update"
       (if (is-simplified-diff? contents)
           ; Return simplified diff as-is, it will be handled by apply-simplified-diff
           contents
           ; Use the existing unified diff format
           (fixdiff contents))]

      ["Create"
       ; For creates, generate a diff that adds all lines
       (let ([lines (string-split contents "\n")])
         (format
          "diff --git a/~a b/~a\nnew file mode 100644\n--- /dev/null\n+++ b/~a\n@@ -0,0 +1,~a @@\n~a"
          filepath
          filepath
          filepath
          (length lines)
          (string-join (map (lambda (line) (string-append "+" line)) lines) "\n")))]

      ["Delete"
       ; For deletes, we need to read the current file content
       (if (file-exists? filepath)
           (let* ([current-content (file->string filepath)]
                  [lines (string-split current-content "\n")])
             (format
              "diff --git a/~a b/~a\ndeleted file mode 100644\n--- a/~a\n+++ /dev/null\n@@ -1,~a +0,0 @@\n~a"
              filepath
              filepath
              filepath
              (length lines)
              (string-join (map (lambda (line) (string-append "-" line)) lines) "\n")))
           (error 'convert-to-git-diff "Cannot delete non-existent file: ~a" filepath))]

      [else (error 'convert-to-git-diff "Unknown patch type: ~a" type)])))

;; @function extract-diffs-from-message
;; @description Extracts and converts patches from message content
;; @param message-content string? The message content
;; @returns (listof (cons/c string? string?)) List of (filepath . diff) pairs
(define (extract-diffs-from-message message-content)
  (let* ([patches (extract-patches message-content)]
         [parsed-patches (map parse-patch patches)])
    (filter-map (lambda (patch-hash)
                  (with-handlers ([exn:fail? (lambda (e)
                                               (log-error "Failed to convert patch: ~a"
                                                          (exn-message e))
                                               #f)])
                    (let ([filepath (hash-ref patch-hash 'filepath)]
                          [diff (convert-to-git-diff patch-hash)])
                      (cons filepath diff))))
                parsed-patches)))

;; @function apply-patch
;; @description Applies a patch to a file, supporting both simplified and unified diffs
;; @param diff string? The diff content
;; @param target-file path-string? The file to patch
;; @returns boolean? Success or failure
(define (apply-patch diff target-file)
  (log-info "Applying patch to ~a" target-file)
  (log-debug "Diff content (~a chars): ~a..."
             (string-length diff)
             (substring diff 0 (min 100 (string-length diff))))

  ;; Check if this is a simplified diff
  (if (is-simplified-diff? diff)
      (begin
        (log-debug "Detected simplified diff format")
        ;; Try applying simplified diff directly
        (apply-simplified-diff target-file diff))

      (begin
        (log-debug "Using git apply for unified diff")
        ;; Use git apply for unified diffs
        (let ([patch-file (make-temporary-file "llm-md-patch-~a.patch")])
          (with-output-to-file patch-file (lambda () (display diff)) #:exists 'replace)

          ;; Try applying patch with progressively more lenient options
          (let* (;; Standard options
                 [options (list (if (fuzzy-patch?) "--whitespace=fix --3way" "--whitespace=fix")
                                ;; Try with ignore whitespace
                                "--ignore-whitespace"
                                ;; Very lenient options
                                "--ignore-whitespace --ignore-space-change --reject")]
                 [result (try-patch-options patch-file options target-file)])

            (when (file-exists? patch-file)
              (delete-file patch-file))

            result)))))

;; @function try-patch-options
;; @description Tries applying a patch with various options, from strict to lenient
;; @param patch-file path-string? Path to the patch file
;; @param options (listof string?) List of option strings to try in order
;; @param target-file path-string? The file being patched
;; @returns boolean? Success or failure of any attempt
(define (try-patch-options patch-file options target-file)
  (if (null? options)
      ;; All options failed
      #f
      (let* ([option (car options)]
             [cmd (format "git apply ~a ~a" option (path->string patch-file))]
             [_ (log-debug "Trying patch with options: ~a" cmd)]
             [result (system/exit-code cmd)])
        (if (= result 0)
            ;; Success!
            #t
            ;; Try next option
            (begin
              (log-warning "Patch failed with options: ~a. Trying next option..." option)
              (try-patch-options patch-file (cdr options) target-file))))))

;; @function revert-patch
;; @description Reverts a previously applied patch
;; @param diff string? The diff content
;; @param target-file path-string? The file to unpatch
;; @returns boolean? Success or failure
(define (revert-patch diff target-file)
  (log-info "Reverting patch to ~a" target-file)

  ;; Check if this is a simplified diff
  (if (is-simplified-diff? diff)
      ;; For simplified diffs, swap additions and removals
      (let* ([lines (string-split diff "\n")]
             [reversed-lines
              (map (lambda (line)
                     (cond
                       [(string-prefix? line "+") (string-append "-" (substring line 1))]
                       [(string-prefix? line "-") (string-append "+" (substring line 1))]
                       [else line]))
                   lines)]
             [reversed-diff (string-join reversed-lines "\n")])
        (apply-simplified-diff target-file reversed-diff))

      ;; Not a simplified diff, use git apply
      (let ([patch-file (make-temporary-file "llm-md-patch-~a.patch")])
        (with-output-to-file patch-file (lambda () (display diff)) #:exists 'replace)

        (let* ([cmd (if (fuzzy-patch?)
                        (format "git apply --ignore-whitespace --reverse --3way ~a"
                                (path->string patch-file))
                        (format "git apply --ignore-whitespace --reverse ~a"
                                (path->string patch-file)))]
               [_ (log-debug "Executing: ~a" cmd)]
               [result (system/exit-code cmd)])

          (when (file-exists? patch-file)
            (delete-file patch-file))

          (= result 0)))))

;; @function get-last-message-content
;; @description Extracts the content of the last assistant message from a convesation
;; @param conv conversation? The conversation object
;; @returns string? The message content
(define (get-last-message-content conv)
  (define messages (conversation-messages conv))
  (define assistant-messages
    (filter (lambda (msg) (equal? (hash-ref msg 'role) "assistant")) messages))

  (if (null? assistant-messages)
      ""
      (let ([last-msg (last assistant-messages)])
        (define content (hash-ref last-msg 'content))
        ;; Handle case where content might be a list (with images, etc)
        (cond
          [(string? content) content]
          [(list? content)
           (string-join (filter-map (lambda (item)
                                      (cond
                                        [(string? item) item]
                                        [(and (hash? item) (equal? (hash-ref item 'type #f) "text"))
                                         (hash-ref item 'text #f)]
                                        [else #f]))
                                    content)
                        "")]
          [else ""]))))

;; @function load-patches-cache
;; @description Loads the patches cache from disk
;; @returns void?
(define (load-patches-cache)
  (ensure-cache-dir)
  (when (file-exists? PATCHES_CACHE_FILE)
    (with-handlers ([exn:fail? (lambda (e)
                                 (log-error "Failed to load patches cache: ~a" (exn-message e)))])
      (let* ([json-data (with-input-from-file PATCHES_CACHE_FILE read-json)])
        ;; Clear the existing cache before loading
        (set! applied-patches-cache (make-hash))
        (for ([entry (in-list json-data)])
          (let* ([conversation-file (hash-ref entry 'conversation)]
                 [target-files (hash-ref entry 'targets)]
                 [targets-hash (make-hash)])
            (for ([target (in-list target-files)])
              (hash-set! targets-hash (hash-ref target 'file) (hash-ref target 'diff)))
            ;; Store with the key as-is from the file
            (hash-set! applied-patches-cache conversation-file targets-hash)))))))

;; @function save-patches-cache
;; @description Saves the patches cache to disk
;; @returns void?
(define (save-patches-cache)
  (ensure-cache-dir)
  (with-handlers ([exn:fail? (lambda (e)
                               (log-error "Failed to save patches cache: ~a" (exn-message e)))])
    (let* ([json-data (for/list ([(conversation-file targets-hash) (in-hash applied-patches-cache)])
                        (hasheq 'conversation
                                conversation-file
                                'targets
                                (for/list ([(target-file diff) (in-hash targets-hash)])
                                  (hasheq 'file target-file 'diff diff))))])
      (with-output-to-file PATCHES_CACHE_FILE (lambda () (write-json json-data)) #:exists 'replace))))

;; @function save-applied-patch
;; @description Saves an applied patch to the cache
;; @param conversation-file path-string? The conversation file
;; @param target-file path-string? The file that was patched
;; @param diff string? The diff content
;; @returns void?
(define (save-applied-patch conversation-file target-file diff)
  (let* ([key (path->string (simplify-path (path->complete-path conversation-file)))]
         [target-key (path->string (simplify-path (path->complete-path target-file)))]
         [patches (hash-ref applied-patches-cache key (lambda () (make-hash)))])

    (hash-set! patches target-key diff)
    (hash-set! applied-patches-cache key patches)
    (save-patches-cache)))

;; @function get-applied-patches
;; @description Retrieves applied patches for a conversation
;; @param conversation-file path-string? The conversation file
;; @returns hash? Hash of target files to diffs
(define (get-applied-patches conversation-file)
  (let* ([key (path->string (simplify-path (path->complete-path conversation-file)))])
    ;; First try with the normalized key
    (define result (hash-ref applied-patches-cache key #f))
    (if result
        result
        ;; If not found, try all keys to see if any match when normalized
        (let ([normalized-input (simplify-path (path->complete-path conversation-file))])
          (for/or ([(k v) (in-hash applied-patches-cache)])
            (if (equal? (simplify-path (path->complete-path k)) normalized-input) v #f))
          ;; If still not found, return empty hash
          (make-hash)))))

;; @function apply-changes-from-conversation
;; @description Extracts and applies patches from the first message with patch delimiters,
;;              starting from the last message and walking backwards
;; @param file-path path-string? The conversation file
;; @returns void?
(define (apply-changes-from-conversation file-path)
  (log-info "Applying changes from conversation: ~a" file-path)

  ;; Parse and evaluate the file to get the conversation
  (with-handlers ([exn:fail? (lambda (e)
                               (log-error "Failed to parse conversation file: ~a" (exn-message e))
                               (raise e))])
    ;; Parse the LLM-MD file
    (define-values (ast start-pos end-pos)
      (with-input-from-file file-path (lambda () (parse-llm-md (current-input-port)))))

    (log-info "Apply changes!")

    ;; Get messages from AST, filtering out context messages
    (define messages (filter (lambda (msg) (not (context-message? msg))) (llm-md-file-messages ast)))

    ;; Reverse messages to walk backwards from the end
    (define reversed-messages (reverse messages))

    ;; Helper to extract text content from a message
    (define (extract-text-from-message msg)
      (cond
        [(agent-message? msg)
         ;; Concatenate all text-content items in the message
         (string-join (filter-map (lambda (item)
                                    (cond
                                      [(text-content? item) (text-content-text item)]
                                      [(string-text? item) (string-text-text item)]
                                      [else #f]))
                                  (agent-message-content msg))
                      "")]
        [else ""]))

    ;; Find the first message with patch delimiters
    (define patch-message-text
      (for/first ([msg reversed-messages]
                  #:when (let ([text (extract-text-from-message msg)])
                           (regexp-match? PATCH_REGEX text)))
        (extract-text-from-message msg)))

    (if patch-message-text
        (let ([diffs (extract-diffs-from-message patch-message-text)])
          (if (null? diffs)
              (log-error "No valid patches found in message with delimiters")
              (begin
                (log-info "Found ~a patches in the message" (length diffs))
                (log-debug "Diffs: ~a" (pretty-format diffs))
                (for ([diff-pair diffs])
                  (let ([target-file (car diff-pair)]
                        [diff-content (cdr diff-pair)])
                    (log-info "Applying patch to ~a" target-file)
                    (log-debug "Diff content:\n~a" diff-content)
                    (if (apply-patch diff-content target-file)
                        (begin
                          (log-info "Successfully applied patch to ~a" target-file)
                          (save-applied-patch file-path target-file diff-content))
                        (log-error "Failed to apply patch to ~a" target-file)))))))
        (log-error "No messages with patch delimiters found in ~a" file-path))))

;; @function revert-changes-from-conversation
;; @description Reverts patches applied from a conversation
;; @param file-path path-string? The conversation file
;; @param target-file (or/c path-string? #f) Optional specific file to revert
;; @returns void?
(define (revert-changes-from-conversation file-path [target-file #f])
  (log-info "Reverting changes from conversation: ~a" file-path)

  (let ([patches (get-applied-patches file-path)])
    (if (hash-empty? patches)
        (log-error "No patches found for ~a" file-path)
        (let ([files-to-revert
               (if target-file
                   (list (path->string (simplify-path (path->complete-path target-file))))
                   (hash-keys patches))])

          (for ([file files-to-revert])
            (when (hash-has-key? patches file)
              (let ([diff (hash-ref patches file)])
                (log-info "Reverting patch for ~a" file)
                (if (revert-patch diff file)
                    (begin
                      (log-info "Successfully reverted patch for ~a" file)
                      (hash-remove! patches file))
                    (log-error "Failed to revert patch for ~a" file)))))

          (let ([conversation-key (path->string (simplify-path (path->complete-path file-path)))])
            (if (hash-empty? patches)
                (hash-remove! applied-patches-cache conversation-key)
                (hash-set! applied-patches-cache conversation-key patches)))

          (save-patches-cache)))))

;; Load cache at startup
(load-patches-cache)

(module+ test
  (require rackunit
           racket/runtime-path)

  ;; Define runtime paths for test files
  (define-runtime-path test-dir "test-patches")

  ;; Helper to create a test directory
  (define (ensure-test-dir)
    (unless (directory-exists? test-dir)
      (make-directory test-dir)))

  ;; Helper to clean up test directory
  (define (cleanup-test-dir)
    (when (directory-exists? test-dir)
      (for ([file (directory-list test-dir #:build? #t)])
        (when (file-exists? file)
          (delete-file file)))
      (delete-directory test-dir)))

  ;; Test fuzzy context matching
  (test-case "Fuzzy context matching with whitespace differences"
    (define file-lines '("def hello():" "    print('Hello')" "    return 1"))
    (define context-lines '("def hello():" "  print('Hello')" "    return 1")) ; Different indentation

    (define match-line (find-context-in-file file-lines context-lines))
    (check-equal? match-line 1)) ; Should find fuzzy match

  ;; Test fuzzy line similarity calculation - Fixed test
  (test-case "Calculate line similarity"
    (check-equal? (calculate-line-similarity "hello world" "hello world") 1.0)
    (check-equal? (calculate-line-similarity "  hello  " "hello") 1.0) ; Trimmed match
    ;; Use a more realistic fuzzy match test
    (check-true (> (calculate-line-similarity "hello world" "helo world") 0.4)) ; Fuzzy match
    (check-equal? (calculate-line-similarity "" "") 1.0)
    (check-equal? (calculate-line-similarity "hello" "") 0.0))

  ;; Test fuzzy context in file with minor differences
  (test-case "Fuzzy context with minor formatting differences"
    (define file-lines '("function test() {" "  console.log('test');" "  return true;" "}"))
    (define context-lines
      '("function test(){" "    console.log('test');" "  return true;")) ; Spacing differences

    (define match-line (find-context-in-file-fuzzy file-lines context-lines))
    (check-equal? match-line 1))

  ;; Test simplified diff detection
  (test-case "Detect simplified diff format"
    (check-true (is-simplified-diff? "```diff\n context line\n-removed line\n+added line\n```"))
    (check-true (is-simplified-diff? " context line\n-removed line\n+added line"))
    (check-false (is-simplified-diff? "--- a/file.txt\n+++ b/file.txt\n@@ -1,3 +1,3 @@")))

  ;; Test parsing simplified diff
  (test-case "Parse simplified diff"
    (define diff-content "```diff\n context line\n-removed line\n+added line\n```")
    (define parsed (parse-simplified-diff diff-content))
    (check-equal? (length parsed) 3)
    (check-equal? (car parsed) (cons 'context "context line"))
    (check-equal? (cadr parsed) (cons 'remove "removed line"))
    (check-equal? (caddr parsed) (cons 'add "added line")))

  ;; Test simplified diff application with fuzzy matching
  (test-case "Apply simplified diff with fuzzy context matching"
    (ensure-test-dir)
    (define test-file (build-path test-dir "test-fuzzy.txt"))

    (with-output-to-file test-file
                         (lambda ()
                           (displayln "line 1")
                           (displayln "  line 2") ; Extra spaces
                           (displayln "line 3"))
                         #:exists 'replace)

    ;; Diff with different spacing in context
    (define diff-content "```diff\nline 2\n-line 3\n+modified line 3\n```")

    (check-true (apply-simplified-diff test-file diff-content))

    (define updated-content (file->string test-file))
    (check-equal? updated-content "line 1\n  line 2\nmodified line 3\n")

    (cleanup-test-dir))

  ;; Test original patch extraction functions
  (test-case "Extract patches from text"
    (define test-text
      #<<EOF
Some text before patches

#### -- Begin Patch --
##### Update: test.py
```diff
 def hello():
-    print("Hello")
+    print("Hello, World!")
     return
```
#### -- End Patch --

Some text between patches

#### -- Begin Patch --
##### Create: new_file.txt
```
This is a new file
with multiple lines
```
#### -- End Patch --

Text after patches
EOF
      )

    (define patches (extract-patches test-text))
    (check-equal? (length patches) 2)
    (check-regexp-match #rx"Update: test.py" (first patches))
    (check-regexp-match #rx"Create: new_file.txt" (second patches)))

  ;; Test integration with fuzzy matching - Fixed test with proper diff format
  (test-case "Integration: Extract and apply simplified diff with fuzzy matching"
    (ensure-test-dir)

    ;; Create a mock conversation file with simplified diff patch
    (define conv-file (build-path test-dir "test-conversation-fuzzy.md"))
    (define target-file (build-path test-dir "test-target-fuzzy.py"))

    ;; Create initial target file
    (with-output-to-file target-file
                         (lambda ()
                           (displayln "def hello():")
                           (displayln "    print('Hello')")
                           (displayln "    return 1"))
                         #:exists 'replace)

    ;; Create conversation file with properly formatted simplified diff
    (with-output-to-file conv-file
                         (lambda ()
                           (displayln "### context >>>")
                           (displayln "system = \"Test system\"")
                           (displayln "")
                           (displayln "### user >>>")
                           (displayln "Fix the function")
                           (displayln "")
                           (displayln "### assistant >>>")
                           (displayln "Here's the fix:")
                           (displayln "")
                           (displayln "#### -- Begin Patch --")
                           (displayln (format "##### Update: ~a" (path->string target-file)))
                           (displayln "```diff")
                           (displayln " def hello():") ; Context line: space + content
                           (displayln "-    print('Hello')") ; Remove line: - + content
                           (displayln "+    print('Hello, World!')") ; Add line: + + content
                           (displayln "     return 1") ; Context line: space + 4 spaces + content
                           (displayln "```")
                           (displayln "#### -- End Patch --"))
                         #:exists 'replace)

    ;; Test that we can extract and apply the diff
    (apply-changes-from-conversation conv-file)

    ;; Check the file was updated correctly
    (define updated-content (file->string target-file))
    (check-regexp-match #rx"Hello, World!" updated-content)

    ;; Test reversion
    (revert-changes-from-conversation conv-file)

    ;; Check the file was reverted correctly
    (define reverted-content (file->string target-file))
    (check-regexp-match #rx"Hello" reverted-content)
    (check-false (regexp-match? #rx"World" reverted-content))

    (cleanup-test-dir)))
