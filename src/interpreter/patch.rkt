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
         "fix-diff.rkt")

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
 from LLM conversation files. It supports three types of patches:
 Update, Create, and Delete.
|#

;; Parameters
(define fuzzy-patch? (make-parameter #f))
(define patch-mode? (make-parameter #f))

;; Constants
(define PATCHES_CACHE_FILE (build-path (find-system-path 'pref-dir) "llm-md" "patches-cache.json"))

;; Regex patterns for patch extraction
(define PATCH_REGEX #px"#### *-- Begin Patch -- *\n(.*?)#### *-- End Patch --")
(define HEADER_REGEX #px"##### (Update|Create|Delete): ([^\n]+)")
(define CODE_BLOCK_REGEX #px"```\n([\\s\\S]*?)\n```")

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
  (map second (regexp-match* PATCH_REGEX text #:match-select values)))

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

;; @function convert-to-git-diff
;; @description Converts patch content to git diff format
;; @param patch-hash hash? Parsed patch information
;; @returns string? Git-compatible diff content
(define (convert-to-git-diff patch-hash)
  (let ([type (hash-ref patch-hash 'type)]
        [filepath (hash-ref patch-hash 'filepath)]
        [contents (hash-ref patch-hash 'contents)])
    (match type
      ; For updates, assume the content is already in diff format
      ["Update" (format "~a" contents)]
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
;; @description Applies a patch to a file using git apply, with retries for corrupt patches
;; @param diff string? The diff content
;; @param target-file path-string? The file to patch
;; @returns boolean? Success or failure
(define (apply-patch diff target-file)
  (log-info "Applying patch to ~a" target-file)

  (let ([patch-file (make-temporary-file "llm-md-patch-~a.patch")])
    (with-output-to-file patch-file (lambda () (display diff)) #:exists 'replace)

    ;; Try applying patch with progressively more lenient options
    (let* ([options ;; Standard options
                    (list (if (fuzzy-patch?) "--whitespace=fix --3way" "--whitespace=fix")
                          ;; Try with ignore whitespace
                          "--ignore-whitespace"
                          ;; Very lenient options
                          "--ignore-whitespace --ignore-space-change --reject")]
           [result (try-patch-options patch-file options target-file)])

      (when (file-exists? patch-file)
        (delete-file patch-file))

      result)))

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

  (let ([patch-file (make-temporary-file "llm-md-patch-~a.patch")])
    (with-output-to-file patch-file (lambda () (display diff)) #:exists 'replace)

    (let* ([cmd (if (fuzzy-patch?)
                    (format "git apply --ignore-whitespace --reverse --3way ~a"
                            (path->string patch-file))
                    (format "git apply --ignore-whitespace --reverse ~a" (path->string patch-file)))]
           [_ (log-debug "Executing: ~a" cmd)]
           [result (system/exit-code cmd)])

      (when (file-exists? patch-file)
        (delete-file patch-file))

      (= result 0))))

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
      (let* ([cache-data (file->string PATCHES_CACHE_FILE)]
             [json-data (string->jsexpr cache-data)])
        ;; Clear the existing cache before loading
        (set! applied-patches-cache (make-hash))
        (for ([entry (in-list json-data)])
          (let* ([conversation-file (hash-ref entry 'conversation)] ; Use string key
                 [target-files (hash-ref entry 'targets)] ; Use string key
                 [targets-hash (make-hash)])
            (for ([target (in-list target-files)])
              (hash-set! targets-hash
                         (hash-ref target 'file) ; Use string key
                         (hash-ref target 'diff))) ; Use string key
            ;; Store with the key as-is from the file
            (hash-set! applied-patches-cache conversation-file targets-hash)))))))

;; @function save-patches-cache
;; @description Saves the patches cache to disk
;; @returns void?
(define (save-patches-cache)
  (ensure-cache-dir)
  (with-handlers ([exn:fail? (lambda (e)
                               (log-error "Failed to save patches cache: ~a" (exn-message e)))])
    (let* ([json-data (for/vector ([(conversation-file targets-hash) (in-hash applied-patches-cache)])
                        (hash 'conversation
                              conversation-file
                              'targets
                              (for/vector ([(target-file diff) (in-hash targets-hash)])
                                (hash 'file target-file 'diff diff))))]
           [json-string (jsexpr->string json-data)])
      (with-output-to-file PATCHES_CACHE_FILE (lambda () (display json-string)) #:exists 'replace))))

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
                (log-info "Diffs: ~a" (pretty-format diffs))
                (for ([diff-pair diffs])
                  (let ([target-file (car diff-pair)]
                        [diff-content (fixdiff (cdr diff-pair))])
                    (log-info "Applying patch to ~a" target-file)
                    (log-info "Diff \n ~a" diff-content)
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

  ;; Test patch extraction
  (test-case "Extract patches from text"
    (define test-text
      #<<EOF
Some text before patches

#### -- Begin Patch --
##### Update: test.py
```
--- test.py    2024-01-01 12:00:00.000000000 +0000
+++ test.py    2024-01-01 12:00:01.000000000 +0000
@@ -1,4 +1,4 @@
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

  ;; Test patch parsing
  (test-case "Parse patch metadata"
    (define update-patch
      #<<EOF
##### Update: src/main.py
```
--- src/main.py    2024-01-01 12:00:00.000000000 +0000
+++ src/main.py    2024-01-01 12:00:01.000000000 +0000
@@ -10,4 +10,4 @@
 def process():
-    return old_value
+    return new_value
```
EOF
      )

    (define parsed (parse-patch update-patch))
    (check-equal? (hash-ref parsed 'type) "Update")
    (check-equal? (hash-ref parsed 'filepath) "src/main.py")
    (check-regexp-match #rx"return new_value" (hash-ref parsed 'contents)))

  ;; Test different patch types
  (test-case "Parse different patch types"
    ;; Create patch
    (define create-patch
      #<<EOF
##### Create: config.json
```
{
  "debug": true,
  "port": 8080
}
```
EOF
      )

    (define create-parsed (parse-patch create-patch))
    (check-equal? (hash-ref create-parsed 'type) "Create")
    (check-equal? (hash-ref create-parsed 'filepath) "config.json")
    (check-regexp-match #rx"debug.*true" (hash-ref create-parsed 'contents))

    ;; Delete patch
    (define delete-patch "##### Delete: old_file.py\n")
    (define delete-parsed (parse-patch delete-patch))
    (check-equal? (hash-ref delete-parsed 'type) "Delete")
    (check-equal? (hash-ref delete-parsed 'filepath) "old_file.py")
    (check-equal? (hash-ref delete-parsed 'contents) ""))

  ;; Test git diff conversion
  (test-case "Convert to git diff - Create"
    (define create-hash (hash 'type "Create" 'filepath "new.txt" 'contents "Line 1\nLine 2\nLine 3"))

    (define diff (convert-to-git-diff create-hash))
    (check-regexp-match #rx"new file mode" diff)
    (check-regexp-match #rx"\\+Line 1" diff)
    (check-regexp-match #rx"\\+Line 2" diff)
    (check-regexp-match #rx"\\+Line 3" diff)
    (check-regexp-match #rx"@@ -0,0 \\+1,3 @@" diff))

  ;; Test Update diff (already in diff format)
  (test-case "Convert to git diff - Update"
    (define update-hash
      (hash 'type
            "Update"
            'filepath
            "existing.py"
            'contents
            #<<EOF
@@ -1,3 +1,3 @@
 def func():
-    return 1
+    return 2
EOF
            ))

    (define diff (convert-to-git-diff update-hash))
    (check-regexp-match #rx"diff --git a/existing.py b/existing.py" diff)
    (check-regexp-match #rx"--- a/existing.py" diff)
    (check-regexp-match #rx"\\+\\+\\+ b/existing.py" diff))

  ;; Test Delete diff
  (test-case "Convert to git diff - Delete"
    (ensure-test-dir)
    (define test-file (build-path test-dir "to_delete.txt"))
    (with-output-to-file test-file
                         (lambda () (displayln "File to delete\nSecond line"))
                         #:exists 'replace)

    (define delete-hash (hash 'type "Delete" 'filepath (path->string test-file) 'contents ""))

    (define diff (convert-to-git-diff delete-hash))
    (check-regexp-match #rx"deleted file mode" diff)
    (check-regexp-match #rx"-File to delete" diff)
    (check-regexp-match #rx"-Second line" diff)

    (cleanup-test-dir))

  ;; Test extracting diffs from message
  (test-case "Extract diffs from message content"
    (define message
      #<<EOF
Here's the fix for your code:

#### -- Begin Patch --
##### Update: main.py
```
--- main.py    2024-01-01 12:00:00.000000000 +0000
+++ main.py    2024-01-01 12:00:01.000000000 +0000
@@ -1,2 +1,2 @@
-print("old")
+print("new")
```
#### -- End Patch --

And here's a new configuration file:

#### -- Begin Patch --
##### Create: config.yaml
```
server:
  port: 8080
```
#### -- End Patch --
EOF
      )

    (define diffs (extract-diffs-from-message message))
    (check-equal? (length diffs) 2)

    (define first-diff (car diffs))
    (check-equal? (car first-diff) "main.py")
    (check-regexp-match #rx"print.*new" (cdr first-diff))

    (define second-diff (cadr diffs))
    (check-equal? (car second-diff) "config.yaml")
    (check-regexp-match #rx"\\+server:" (cdr second-diff)))

  ;; Test cache operations
  (test-case "Cache save and load"
    ;; Clear existing cache using the helper function
    (clear-patches-cache!)

    ;; Ensure the cache directory exists
    (ensure-cache-dir)

    ;; Add test data directly using the save function
    (define test-conv-file "/tmp/test-conv.md")
    (save-applied-patch test-conv-file "/tmp/file1.txt" "diff content 1")
    (save-applied-patch test-conv-file "/tmp/file2.py" "diff content 2")

    ;; Debug: Check what's actually in the cache
    (printf "Cache contents after save:\n")
    (for ([(k v) (in-hash applied-patches-cache)])
      (printf "  Key: ~a\n" k)
      (for ([(fk fv) (in-hash v)])
        (printf "    File: ~a -> ~a\n" fk (substring fv 0 (min 20 (string-length fv))))))

    ;; Check if file exists
    (check-true (file-exists? PATCHES_CACHE_FILE))

    ;; Clear and reload
    (clear-patches-cache!)
    (load-patches-cache)

    ;; Debug: Check what's loaded
    (printf "Cache contents after load:\n")
    (for ([(k v) (in-hash applied-patches-cache)])
      (printf "  Key: ~a\n" k)
      (for ([(fk fv) (in-hash v)])
        (printf "    File: ~a -> ~a\n" fk (substring fv 0 (min 20 (string-length fv))))))

    ;; Debug: Check what key we're looking for
    (define lookup-key (path->string (simplify-path (path->complete-path test-conv-file))))
    (printf "Looking for key: ~a\n" lookup-key)

    ;; Verify loaded data
    (define loaded-patches (get-applied-patches test-conv-file))
    (printf "Loaded patches empty? ~a\n" (hash-empty? loaded-patches))

    (check-false (hash-empty? loaded-patches))

    ;; Use the same path normalization for checking
    (define expected-file-key (path->string (simplify-path (path->complete-path "/tmp/file1.txt"))))
    (printf "Expected file key: ~a\n" expected-file-key)

    (check-equal? (hash-ref loaded-patches expected-file-key #f) "diff content 1")

    (define expected-file-key2 (path->string (simplify-path (path->complete-path "/tmp/file2.py"))))
    (check-equal? (hash-ref loaded-patches expected-file-key2 #f) "diff content 2")

    ;; Clean up the cache file after test
    (when (file-exists? PATCHES_CACHE_FILE)
      (delete-file PATCHES_CACHE_FILE)))

  ;; Test get-last-message-content with the fixed implementation
  (test-case "Extract last assistant message"
    ;; Test with string content
    (define conv1
      (make-conversation (list (hash 'role "user" 'content "Hello")
                               (hash 'role "assistant" 'content "Hi there")
                               (hash 'role "user" 'content "How are you?")
                               (hash 'role "assistant" 'content "I'm doing well!"))
                         "System prompt"))

    (check-equal? (get-last-message-content conv1) "I'm doing well!")

    ;; Test with no assistant messages
    (define conv2 (make-conversation (list (hash 'role "user" 'content "Hello")) "System prompt"))

    (check-equal? (get-last-message-content conv2) "")

    ;; Test with mixed content (text and images)
    (define conv3
      (make-conversation (list (hash 'role
                                     "assistant"
                                     'content
                                     (list "Here's the answer:"
                                           (hash 'type "image" 'url "image.png")
                                           (hash 'type "text" 'text " And more text"))))
                         "System prompt"))

    (check-equal? (get-last-message-content conv3) "Here's the answer: And more text"))

  ;; Test patch application tracking
  (test-case "Save and retrieve applied patches"
    (ensure-test-dir)
    (define conv-file (build-path test-dir "conversation.md"))
    (define target-file (build-path test-dir "target.py"))

    ;; Create files
    (with-output-to-file conv-file (lambda () (display "test")) #:exists 'replace)
    (with-output-to-file target-file (lambda () (display "test")) #:exists 'replace)

    ;; Clear cache
    (clear-patches-cache!)

    ;; Save a patch
    (save-applied-patch conv-file target-file "test diff content")

    ;; Retrieve patches
    (define patches (get-applied-patches conv-file))
    (check-false (hash-empty? patches))
    (check-true (hash-has-key? patches
                               (path->string (simplify-path (path->complete-path target-file)))))

    (cleanup-test-dir))

  ;; Test error handling
  (test-case "Error handling for invalid patches"
    ;; Test parsing invalid patch
    (define invalid-patch "Invalid patch format")
    (define parsed (parse-patch invalid-patch))
    (check-false (hash-ref parsed 'type))
    (check-false (hash-ref parsed 'filepath))

    ;; Test converting patch with unknown type
    (define unknown-type-hash (hash 'type "Unknown" 'filepath "file.txt" 'contents "content"))

    (check-exn exn:fail? (lambda () (convert-to-git-diff unknown-type-hash)))

    ;; Test deleting non-existent file
    (define delete-nonexistent (hash 'type "Delete" 'filepath "/nonexistent/file.txt" 'contents ""))

    (check-exn exn:fail? (lambda () (convert-to-git-diff delete-nonexistent))))

  ;; Integration test for patch extraction workflow
  (test-case "Integration: Extract patches from conversation"
    (ensure-test-dir)

    ;; Create a mock conversation file with patches
    (define conv-file (build-path test-dir "test-conversation.md"))
    (define target-file (build-path test-dir "test-target.py"))

    ;; Create initial target file
    (with-output-to-file target-file
                         (lambda ()
                           (displayln "def hello():")
                           (displayln "    print('Hello')")
                           (displayln "    return 1"))
                         #:exists 'replace)

    ;; Create conversation file with patch
    (with-output-to-file
     conv-file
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
       (displayln "```")
       (displayln (format "--- ~a    2024-01-01 12:00:00.000000000 +0000" (path->string target-file)))
       (displayln (format "+++ ~a    2024-01-01 12:00:01.000000000 +0000" (path->string target-file)))
       (displayln "@@ -1,3 +1,3 @@")
       (displayln " def hello():")
       (displayln "-    print('Hello')")
       (displayln "+    print('Hello, World!')")
       (displayln "     return 1")
       (displayln "```")
       (displayln "#### -- End Patch --"))
     #:exists 'replace)

    ;; Test that we can extract the diff
    (define conv-content (file->string conv-file))
    (define assistant-part (second (string-split conv-content "### assistant >>>")))
    (define diffs (extract-diffs-from-message assistant-part))

    (check-equal? (length diffs) 1)
    (check-equal? (car (car diffs)) (path->string target-file))
    (check-regexp-match #rx"Hello, World!" (cdr (car diffs)))

    (cleanup-test-dir))

  ;; Clean up after all tests
  (test-case "Cleanup"
    (cleanup-test-dir)
    ;; Clear the cache
    (clear-patches-cache!)
    (save-patches-cache)))
