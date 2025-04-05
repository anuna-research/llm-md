#lang racket

;; @title LLM-MD Patch Utilities
;; @description Functions for applying and reverting code changes from LLM responses
;; @author Anuna Research

(require racket/contract
         racket/file
         racket/path
         racket/string
         racket/system
         racket/port
         racket/pretty
         racket/match
         "../llms/api.rkt"
         "../parser/parser.rkt"
         "../parser/ast.rkt"
         "evaluation.rkt"
         "environment.rkt"
         "utils.rkt")

(provide (contract-out [add-line-numbers-to-file (-> string? string?)]
                       [code-file? (-> path-string? boolean?)]
                       [patch-mode? (parameter/c boolean?)]
                       [fuzzy-patch? (parameter/c boolean?)]
                       [apply-changes-from-conversation (-> path-string? void?)]
                       [revert-changes-from-conversation
                        (-> path-string? (or/c path-string? #f) void?)]))

;; Parameter to control patch mode
(define patch-mode? (make-parameter #f))

;; Parameter to control fuzzy patch application (for better line number handling)
(define fuzzy-patch? (make-parameter #f))

;; @function string-pad-right
;; @description Pads a string on the right to reach a specified width
;; @param str [string?] The string to pad
;; @param width [exact-nonnegative-integer?] The desired width
;; @param pad-char [char?] Optional character used for padding (default: space)
;; @return [string?] The padded string
(define (string-pad-right str width [pad-char #\space])
  (let* ([str-len (string-length str)]
         [pad-len (max 0 (- width str-len))])
    (if (> pad-len 0)
        (string-append str (make-string pad-len pad-char))
        str)))

;; @function extract-last-assistant-message
;; @description Extracts the last assistant message from a conversation
;; @param conv [conversation?] The conversation to extract from
;; @return [or/c hash? #f] The last assistant message or #f if none exists
(define (extract-last-assistant-message conv)
  (last (conversation-messages conv)))

;; @function extract-code-blocks
;; @description Extracts code blocks from a message
;; @param message [hash?] The message to extract from
;; @return [listof string?] List of code blocks found in the message content
(define (extract-code-blocks message)
  (printf "message ~a \n\n" message)
  (if (not message)
      '() ; Return empty list if message is #f
      (let* ([content (hash-ref message 'content)]
             ;; Handle both string content and mixed content (with images)
             [text-content (if (list? content)
                               (string-join (filter string?
                                                    (map (lambda (item)
                                                           (if (and (hash? item)
                                                                    (hash-has-key? item 'type)
                                                                    (equal? (hash-ref item 'type)
                                                                            "text"))
                                                               (hash-ref item 'text)
                                                               (if (string? item) item "")))
                                                         content))
                                            "\n")
                               content)])
        ;; Extract code blocks using PCRE regex with (?s) flag to match across multiple lines
        (define code-block-pattern #px"```(?:[a-zA-Z0-9]*)?(?:[[:space:]]*\n)?((?:.|\n)*?)```")
        (let ([matches (regexp-match* code-block-pattern text-content #:match-select cadr)])
          (printf "!! matches ~a \n\n" matches)
          matches))))

;; @function extract-file-name-from-code-block
;; @description Attempts to extract a target file name from a code block or its surrounding context
;; @param code-block [string?] The code block to analyze
;; @param context-file [path-string?] Path to the conversation file for context
;; @return [or/c string? #f] Extracted file name or #f if none found
(define (extract-file-name-from-code-block code-block context-file)
  ;; First, look for filename comments or annotations at the start of the code block
  (define filename-pattern #rx".")
  (define comment-match (regexp-match filename-pattern code-block))

  (if comment-match
      (cadr comment-match) ; Return the captured filename
      ;; Try to guess from file extension and shebang
      (let* ([lines (string-split code-block "\n")]
             [first-line (if (null? lines)
                             ""
                             (car lines))]
             [shebang-match (regexp-match #rx"^#!.*/(\\w+)$" first-line)])
        (cond
          ;; If we have a shebang, use that as extension
          [shebang-match
           (let ([ext (cadr shebang-match)])
             (string-append "code."
                            (cond
                              [(member ext '("python" "python2" "python3")) "py"]
                              [(equal? ext "node") "js"]
                              [(equal? ext "bash") "sh"]
                              [else ext])))]

          ;; Try to detect language from first line or common patterns
          [(regexp-match? #rx"^package\\s+[\\w\\.]+;" code-block) "code.java"]
          [(regexp-match? #rx"^import\\s+[\\w\\.]+;" code-block) "code.java"]
          [(regexp-match? #rx"^using\\s+[\\w\\.]+;" code-block) "code.cs"]
          [(regexp-match? #rx"^#lang" code-block) "code.rkt"]
          [(regexp-match? #rx"^\\(define" code-block) "code.rkt"]
          [(regexp-match? #rx"^function" code-block) "code.js"]
          [(regexp-match? #rx"^def\\s+\\w+" code-block) "code.py"]
          [(regexp-match? #rx"^class\\s+\\w+" code-block) "code.py"]
          [(regexp-match? #rx"^pub fn" code-block) "code.rs"]
          [(regexp-match? #rx"^#include" code-block) "code.c"]
          [else
           ;; Get basename of conversation file and use it as reference
           (let ([base-name (path->string (file-name-from-path context-file))]
                 [ext (cond
                        [(regexp-match? #rx"^\\s*<\\?php" code-block) ".php"]
                        [(regexp-match? #rx"^\\s*<html>" code-block) ".html"]
                        [(regexp-match? #rx"\\bfunc\\b.*{" code-block) ".go"]
                        [(regexp-match? #rx"\\bval\\b|\\bdef\\b|\\bclass\\b.*{" code-block) ".scala"]
                        [(regexp-match? #rx"^\\s*\\(.*\\)" code-block) ".rkt"]
                        [else ".txt"])])
             (string-append (substring base-name
                                       0
                                       (- (string-length base-name)
                                          (string-length (path-get-extension base-name))))
                            "-code"
                            ext))]))))

;; @function add-line-numbers-to-file
;; @description Adds line numbers to file content
;; @param content [string?] The file content to add line numbers to
;; @return [string?] The file content with line numbers added
(define (add-line-numbers-to-file content)
  (define lines (string-split content "\n"))
  (define max-line-number (length lines))
  (define line-number-width (max 3 (string-length (number->string max-line-number))))

  (string-join (for/list ([line lines]
                          [i (in-naturals 1)])
                 (format "~a | ~a" (string-pad-right (number->string i) line-number-width) line))
               "\n"))

;; @function code-file?
;; @description Determines if a file is a code file based on its extension
;; @param file-path [path-string?] The file to check
;; @return [boolean?] Whether the file is a code file
(define (code-file? file-path)
  (define code-extensions
    '(".rkt" ".racket"
             ".scm"
             ".ss"
             ".py"
             ".js"
             ".ts"
             ".c"
             ".cpp"
             ".h"
             ".hpp"
             ".java"
             ".cs"
             ".go"
             ".rs"
             ".rb"
             ".php"
             ".html"
             ".css"
             ".swift"
             ".kt"
             ".scala"
             ".hs"
             ".ml"
             ".lua"
             ".sh"
             ".ps1"
             ".sql"
             ".clj"
             ".erl"
             ".ex"
             ".fs"
             ".jl"
             ".m"
             ".pl"
             ".r"
             ".dart"
             ".json"
             ".xml"
             ".yaml"
             ".yml"))

  (define ext (path-get-extension file-path))
  (when ext
    (member (string-downcase (if (bytes? ext)
                                 (bytes->string/utf-8 ext)
                                 ext))
            code-extensions)))

;; Function implementations remain the same...

;; @function generate-patch
;; @description Generates a patch from original and new content with improved line matching
;; @param original [string?] Original file content
;; @param new [string?] New file content
;; @param file-path [path-string?] Path to the file
;; @return [string?] The generated patch
(define (generate-patch original new file-path)
  (define temp-dir (make-temporary-file "llm-md-patch-~a" 'directory))
  (define original-file (build-path temp-dir "original"))
  (define new-file (build-path temp-dir "new"))

  (call-with-output-file original-file (lambda (port) (display original port)))
  (call-with-output-file new-file (lambda (port) (display new port)))

  ;; Use improved diff options for better line matching
  (define patch-output
    (with-output-to-string
     (lambda ()
       ;; -u: unified format (already used)
       ;; -N: treat absent files as empty
       (system (format "diff -u -N ~a ~a" (path->string original-file) (path->string new-file))))))

  (delete-file original-file)
  (delete-file new-file)
  (delete-directory temp-dir)

  patch-output)

;; @function apply-patch
;; @description Applies a patch to a file with optional fuzzy matching
;; @param patch [string?] The patch to apply
;; @param file-path [path-string?] The file to apply the patch to
;; @return [boolean?] Whether the patch was applied successfully
(define (apply-patch patch file-path)
  (define temp-patch-file (make-temporary-file "llm-md-patch-~a"))

  (call-with-output-file temp-patch-file (lambda (port) (display patch port)))

  ;; Build patch command with options
  (define patch-options
    (string-join (filter values
                         ;; Add fuzzy matching for better line number handling if enabled
                         (list (and (fuzzy-patch?) "-F 3")))
                 " "))

  (define command
    (format "patch ~a ~a < ~a" patch-options (path->string file-path) (path->string temp-patch-file)))

  (define result (with-output-to-string (lambda () (system command))))

  (delete-file temp-patch-file)

  ;; Check if patch was successful
  (not (regexp-match? #rx"(failed|error)" result)))

;; @function save-patch
;; @description Saves a patch for future reversion
;; @param patch [string?] The patch to save
;; @param file-path [path-string?] The file the patch is for
;; @param conversation-file [path-string?] The conversation file that created this patch
;; @return [void]
(define (save-patch patch file-path conversation-file)
  (define patch-dir (build-path (find-system-path 'home-dir) ".llm-md" "patches"))
  (make-directory* patch-dir)

  ;; Create a directory for this conversation's patches
  (define conv-basename (path->string (file-name-from-path conversation-file)))
  (define conv-dir (build-path patch-dir conv-basename))
  (make-directory* conv-dir)

  ;; Save the patch with the target filename
  (define file-basename (path->string (file-name-from-path file-path)))
  (define patch-file (build-path conv-dir (format "~a.patch" file-basename)))

  (call-with-output-file patch-file
                         (lambda (port)
                           ;; Include metadata for easier reversion
                           (fprintf port "# Patch generated from: ~a\n" conversation-file)
                           (fprintf port "# Target file: ~a\n" file-path)
                           (fprintf port "# Created: ~a\n\n" (current-seconds))
                           (display patch port))
                         #:exists 'replace)

  ;; Update the patch registry for this conversation
  (define registry-file (build-path conv-dir "patch-registry.txt"))
  (define existing-entries
    (if (file-exists? registry-file)
        (file->lines registry-file)
        '()))

  (define file-path-str (path->string file-path))
  (unless (member file-path-str existing-entries)
    (call-with-output-file registry-file
                           (lambda (port)
                             (for ([entry existing-entries])
                               (fprintf port "~a\n" entry))
                             (fprintf port "~a\n" file-path-str))
                           #:exists 'replace)))

;; @function apply-changes-from-conversation
;; @description Applies code changes from the last assistant message in a conversation
;; @param conversation-file [path-string?] The LLM-MD conversation file
;; @return [void]
(define (apply-changes-from-conversation conversation-file)
  (unless (file-exists? conversation-file)
    (displayln (format "Conversation file not found: ~a" conversation-file))
    (exit 1))

  (displayln (format "Processing conversation: ~a" conversation-file))

  (define-values (ast start-pos end-pos)
    (with-input-from-file conversation-file (lambda () (parse-llm-md (current-input-port)))))

  (define env (make-environment))
  (define conv (evaluate-llm-md ast env))

  (define last-message (extract-last-assistant-message conv))
  (define code-blocks (extract-code-blocks last-message))

  (if (null? code-blocks)
      (displayln "No code blocks found in the last assistant message")
      (begin
        (displayln (format "Found ~a code blocks in the last message" (length code-blocks)))

        ;; Process each code block
        (for ([code-block code-blocks]
              [index (in-naturals 1)])
          (displayln (format "\nProcessing code block ~a:" index))

          ;; Try to determine the target file
          (define target-file (extract-file-name-from-code-block code-block conversation-file))

          ;; If we found a target file, confirm and apply the patch
          (if target-file
              (begin
                (displayln (format "Detected target file: ~a" target-file))

                ;; Using let* instead of define for file paths and path resolution
                (let* ([file-paths (list target-file
                                         (build-path (path-only conversation-file) target-file)
                                         (build-path (current-directory) target-file))]
                       [file-path (for/first ([path file-paths]
                                              #:when (file-exists? path))
                                    path)])

                  (if file-path
                      (let* ([original-content (file->string file-path)]
                             [new-content code-block]
                             [patch (generate-patch original-content new-content file-path)])
                        (if (string=? patch "")
                            (displayln "No changes needed - code is identical")
                            (begin
                              (displayln "Generated patch:")
                              (displayln "----------------------------------------")
                              (displayln patch)
                              (displayln "----------------------------------------")
                              (displayln "Apply this patch? (y/n)")
                              (let ([response (read-line)])
                                (if (member response '("y" "Y" "yes" "Yes"))
                                    (if (apply-patch patch file-path)
                                        (begin
                                          (save-patch patch file-path conversation-file)
                                          (displayln "Patch applied successfully"))
                                        (displayln "Failed to apply patch"))
                                    (displayln "Patch not applied"))))))
                      (begin
                        (displayln "Could not find target file. Here's the code block:")
                        (displayln "----------------------------------------")
                        (displayln code-block)
                        (displayln "----------------------------------------")
                        (displayln "Would you like to specify a file path manually? (y/n)")
                        (let ([response (read-line)])
                          (when (member response '("y" "Y" "yes" "Yes"))
                            (displayln "Enter file path:")
                            (let ([manual-path (read-line)])
                              (if (file-exists? manual-path)
                                  (let* ([original-content (file->string manual-path)]
                                         [new-content code-block]
                                         [patch
                                          (generate-patch original-content new-content manual-path)])
                                    (if (string=? patch "")
                                        (displayln "No changes needed - code is identical")
                                        (begin
                                          (displayln "Generated patch:")
                                          (displayln "----------------------------------------")
                                          (displayln patch)
                                          (displayln "----------------------------------------")
                                          (displayln "Apply this patch? (y/n)")
                                          (let ([patch-response (read-line)])
                                            (if (member patch-response '("y" "Y" "yes" "Yes"))
                                                (if (apply-patch patch manual-path)
                                                    (begin
                                                      (save-patch patch manual-path conversation-file)
                                                      (displayln "Patch applied successfully"))
                                                    (displayln "Failed to apply patch"))
                                                (displayln "Patch not applied"))))))
                                  (displayln "File not found, skipping this code block")))))))))

              ;; No target file detected, ask user
              (begin
                (displayln "Could not determine target file. Here's the code block:")
                (displayln "----------------------------------------")
                (displayln code-block)
                (displayln "----------------------------------------")
                (displayln "Would you like to specify a file path manually? (y/n)")
                (let ([response (read-line)])
                  (when (member response '("y" "Y" "yes" "Yes"))
                    (displayln "Enter file path:")
                    (let ([manual-path (read-line)])
                      (if (file-exists? manual-path)
                          (let* ([original-content (file->string manual-path)]
                                 [new-content code-block]
                                 [patch (generate-patch original-content new-content manual-path)])
                            (if (string=? patch "")
                                (displayln "No changes needed - code is identical")
                                (begin
                                  (displayln "Generated patch:")
                                  (displayln "----------------------------------------")
                                  (displayln patch)
                                  (displayln "----------------------------------------")
                                  (displayln "Apply this patch? (y/n)")
                                  (let ([patch-response (read-line)])
                                    (if (member patch-response '("y" "Y" "yes" "Yes"))
                                        (if (apply-patch patch manual-path)
                                            (begin
                                              (save-patch patch manual-path conversation-file)
                                              (displayln "Patch applied successfully"))
                                            (displayln "Failed to apply patch"))
                                        (displayln "Patch not applied"))))))
                          (displayln "File not found, skipping this code block")))))))))))

;; @function revert-changes-from-conversation
;; @description Reverts changes applied from a conversation
;; @param conversation-file [path-string?] The LLM-MD conversation file
;; @param specific-file [or/c path-string? #f] Optional specific file to revert
;; @return [void]
(define (revert-changes-from-conversation conversation-file [specific-file #f])
  (unless (file-exists? conversation-file)
    (displayln (format "Conversation file not found: ~a" conversation-file))
    (exit 1))

  (define patch-dir (build-path (find-system-path 'home-dir) ".llm-md" "patches"))
  (define conv-basename (path->string (file-name-from-path conversation-file)))
  (define conv-dir (build-path patch-dir conv-basename))

  (unless (directory-exists? conv-dir)
    (displayln "No patches found for this conversation")
    (exit 1))

  (define registry-file (build-path conv-dir "patch-registry.txt"))

  (if (file-exists? registry-file)
      (let ([file-entries (file->lines registry-file)])
        (if (null? file-entries)
            (displayln "No patches registered for this conversation")
            (if specific-file
                ;; Revert a specific file
                (let ([file-path (path->string specific-file)])
                  (if (member file-path file-entries)
                      (revert-file-patch file-path conv-dir)
                      (displayln (format "No patch found for file: ~a" file-path))))
                ;; Revert all files
                (begin
                  (displayln "Reverting all patches from this conversation:")
                  (for ([file-path file-entries])
                    (revert-file-patch file-path conv-dir))))))

      ;; No registry file, try to find patches directly
      (let ([patch-files (filter (λ (f) (regexp-match? #rx"\\.patch$" (path->string f)))
                                 (directory-list conv-dir))])
        (if (null? patch-files)
            (displayln "No patches found for this conversation")
            (if specific-file
                ;; Revert a specific file
                (let* ([file-basename (path->string (file-name-from-path specific-file))]
                       [patch-file (build-path conv-dir (format "~a.patch" file-basename))])
                  (if (file-exists? patch-file)
                      (revert-file-patch specific-file conv-dir)
                      (displayln (format "No patch found for file: ~a" specific-file))))
                ;; Revert all files
                (begin
                  (displayln "Reverting all patches from this conversation:")
                  (for ([patch-file patch-files])
                    (define file-basename (path->string (path-replace-extension patch-file "")))
                    ;; Extract target file from patch metadata
                    (define target-file
                      (call-with-input-file
                       (build-path conv-dir patch-file)
                       (λ (port)
                         (define lines
                           (for/list ([i (in-range 5)])
                             (read-line port 'any)))
                         (define target-line
                           (for/first ([line lines]
                                       #:when (regexp-match? #rx"^# Target file:" line))
                             line))
                         (and target-line
                              (cadr (regexp-match #rx"^# Target file: (.+)$" target-line))))))

                    (when target-file
                      (revert-file-patch target-file conv-dir)))))))))

;; @function revert-file-patch
;; @description Reverts a patch for a specific file
;; @param file-path [path-string?] Path to the file
;; @param conv-dir [path-string?] Path to the conversation's patch directory
;; @return [void]
(define (revert-file-patch file-path conv-dir)
  (define file-basename (path->string (file-name-from-path file-path)))
  (define patch-file (build-path conv-dir (format "~a.patch" file-basename)))

  (displayln (format "Reverting: ~a" file-path))

  (if (and (file-exists? patch-file) (file-exists? file-path))
      (let ([result
             (system (format "patch -R ~a < ~a" (path->string file-path) (path->string patch-file)))])
        (if result
            (begin
              (delete-file patch-file)
              (displayln "  Reversion successful"))
            (displayln "  Failed to revert patch")))
      (displayln "  File or patch not found")))
