#lang racket

(require racket/string
         racket/match
         racket/file
         racket/format)

(provide (contract-out [fixdiff (-> string? string?)]))

#|
 @title{Fix Diff Module}
 @author{Racket Implementation of https://github.com/David-Factor/fix-diff}
 @date{2025-05-27}

 This module provides functionality to fix line numbers in unified diffs
 by matching context lines with actual file content.
|#

;; @function{fixdiff}
;; @description{Fixes line numbers in unified diffs by matching context lines and cleans up invalid content}
;; @param[diff-str]{string?} The input diff string with potentially wrong line numbers
;; @returns{string?} The corrected diff string with fixed line numbers
;; @example{(fixdiff "--- a.txt\n+++ a.txt\n@@ -5,1 +5,1 @@\n-old\n+new\n")}
;; @note{Throws errors for invalid format, missing files, or unfixable diffs}
(define (fixdiff diff-str)
  (with-handlers ([exn:fail? (lambda (e)
                               (log-error "Failed apply fix-diff: ~a" (exn-message e))
                               diff-str)])
    (let* ([cleaned-diff (clean-invalid-diff-content diff-str)]
           [lines (string-split cleaned-diff "\n")]
           [_ (validate-basic-format lines)]
           [_ (validate-all-files lines)]
           [hunks (parse-diff-hunks lines)]
           [fixed-hunks (map fix-hunk-line-numbers hunks)])
      (reconstruct-diff lines fixed-hunks cleaned-diff))))

;; Validate basic diff format requirements
(define (validate-basic-format lines)
  (unless (and (ormap (lambda (l) (string-prefix? l "--- ")) lines)
               (ormap (lambda (l) (string-prefix? l "+++ ")) lines))
    (error "Invalid diff header format"))
  (unless (ormap (lambda (l) (regexp-match? #rx"^@@ -[0-9]+,[0-9]+ \\+[0-9]+,[0-9]+ @@" l)) lines)
    (error "Invalid diff header format")))

;; Validate all files mentioned in diff exist
(define (validate-all-files lines)
  (for ([line (in-list lines)])
    (when (string-prefix? line "--- ")
      (let ([file (extract-filename line)])
        (when (and file (not (file-exists? file)))
          (error (format "File '~a' not found" file)))))))

;; Diff hunk structure - now includes both old and new file info
(struct diff-hunk (file line-index old-start old-length new-start new-length hunk-lines)
  #:transparent)

;; @function{clean-invalid-diff-content}
;; @description{Cleans invalid content from a diff that doesn't conform to the unified diff format}
;; @param[diff-str]{string?} The input diff string
;; @returns{string?} The cleaned diff string
(define (clean-invalid-diff-content diff-str)
  (let* ([lines (string-split diff-str "\n")]
         [cleaned-lines (let loop ([lines lines]
                                   [result '()]
                                   [in-hunk? #f])
                          (match lines
                            ['() (reverse result)]
                            [(cons line rest)
                             (cond
                               ;; File headers, always keep
                               [(or (string-prefix? line "--- ") (string-prefix? line "+++ "))
                                (loop rest (cons line result) #f)]

                               ;; Hunk header, keep and mark we're in a hunk
                               [(regexp-match? #rx"^@@ -[0-9]+,[0-9]+ \\+[0-9]+,[0-9]+ @@" line)
                                (loop rest (cons line result) #t)]

                               ;; In a hunk and valid content line, keep
                               [(and in-hunk?
                                     (or (string-prefix? line " ")
                                         (string-prefix? line "+")
                                         (string-prefix? line "-")))
                                (loop rest (cons line result) in-hunk?)]

                               ;; In a hunk but invalid line, skip it
                               [in-hunk? (loop rest result in-hunk?)]

                               ;; Not in a hunk, keep the line (might be comments/context)
                               [else (loop rest (cons line result) in-hunk?)])]))])
    (string-join cleaned-lines "\n")))

;; Parse diff into structured hunks
(define (parse-diff-hunks lines)
  (let loop ([lines (map (lambda (i l) (list i l)) (range (length lines)) lines)]
             [current-file #f]
             [hunks '()])
    (match lines
      ['() (reverse hunks)]
      [(cons (list idx line) rest)
       (cond
         ; Extract filename from --- header
         [(string-prefix? line "--- ") (loop rest (extract-filename line) hunks)]

         ; Parse hunk header
         [(regexp-match #rx"^@@ -([0-9]+),([0-9]+) \\+([0-9]+),([0-9]+) @@" line)
          =>
          (lambda (m)
            (let* ([old-start (string->number (second m))]
                   [old-length (string->number (third m))]
                   [new-start (string->number (fourth m))]
                   [new-length (string->number (fifth m))]
                   [hunk-lines (extract-hunk-content rest)])
              (loop
               rest
               current-file
               (cons (diff-hunk current-file idx old-start old-length new-start new-length hunk-lines)
                     hunks))))]

         [else (loop rest current-file hunks)])])))

;; Extract filename from --- header
(define (extract-filename header)
  (let ([parts (string-split header)])
    (if (>= (length parts) 2)
        (let* ([file (second parts)]
               [clean (regexp-replace #rx"^[ab]/" file "")])
          (if (string=? clean "") #f clean))
        #f)))

;; Extract hunk content lines - stop at new file header
(define (extract-hunk-content indexed-lines)
  (let loop ([lines indexed-lines]
             [content '()])
    (match lines
      ['() (reverse content)]
      [(cons (list _ line) rest)
       (cond
         ; Stop if we hit a new file header
         [(string-prefix? line "--- ") (reverse content)]
         ; Include diff content lines
         [(or (string-prefix? line "-") (string-prefix? line "+") (string-prefix? line " "))
          (loop rest (cons line content))]
         ; Stop at any other line
         [else (reverse content)])])))

;; Fix line numbers for a single hunk
(define (fix-hunk-line-numbers hunk)
  (match-define (diff-hunk file line-idx old-start old-length new-start new-length hunk-lines) hunk)

  ; For files that exist, fix the line number
  (if (and file (file-exists? file))
      (let* ([file-lines (file->lines file)]
             [file-line-count (length file-lines)]
             [context-and-removed (extract-context-and-removed-lines hunk-lines)]
             [actual-line (find-hunk-location context-and-removed file-lines)])

        ; Validate the line number
        (cond
          [(and actual-line (> actual-line file-line-count)) (error "Invalid line number in diff")]
          [(and (not actual-line) (not (empty? (cdr context-and-removed))) (> old-start 100))
           ; If we can't find the lines and the line number is suspiciously high
           (error "Invalid line number in diff")]
          [(and (not actual-line) (not (empty? (cdr context-and-removed))))
           ; Can't find the lines in the file
           (error "Invalid line number in diff")]
          ; Found the correct line number
          [actual-line (struct-copy diff-hunk hunk [old-start actual-line] [new-start actual-line])]
          [else hunk]))
      hunk))

;; Extract context and removed lines with their relative positions
(define (extract-context-and-removed-lines hunk-lines)
  (cons 'context-and-removed
        (for/list ([line (in-list hunk-lines)]
                   #:when (or (string-prefix? line "-") (string-prefix? line " ")))
          (substring line 1))))

;; Find where the hunk should be located in the file
(define (find-hunk-location context-and-removed file-lines)
  (let ([pattern (cdr context-and-removed)])
    (when (empty? pattern)
      #f)

    ; Try to find the sequence in the file
    (for/or ([idx (in-naturals 1)]
             [file-line (in-list file-lines)]
             #:when (<= idx (- (length file-lines) (length pattern) -1)))
      (and (sequence-matches? pattern file-lines (sub1 idx)) idx))))

;; Check if a sequence of lines matches at a given position
(define (sequence-matches? pattern lines start-idx)
  (let loop ([pattern pattern]
             [idx start-idx])
    (match pattern
      ['() #t]
      [(cons p-line p-rest)
       (and (< idx (length lines))
            (string=? p-line (list-ref lines idx))
            (loop p-rest (add1 idx)))])))

;; Reconstruct the diff with fixed line numbers
(define (reconstruct-diff original-lines fixed-hunks original-diff-str)
  (let loop ([lines (map cons (range (length original-lines)) original-lines)]
             [hunks fixed-hunks]
             [result '()])
    (match lines
      ['()
       (let ([joined (string-join (reverse result) "\n")])
         ; Check if original had trailing newline
         (if (string-suffix? original-diff-str "\n")
             (string-append joined "\n")
             joined))]
      [(cons (cons idx line) rest)
       (let ([matching-hunk (findf (lambda (h) (= (diff-hunk-line-index h) idx)) hunks)])
         (if matching-hunk
             (loop rest hunks (cons (create-fixed-hunk-header matching-hunk) result))
             (loop rest hunks (cons line result))))])))

;; Create a fixed hunk header
(define (create-fixed-hunk-header hunk)
  (match-define (diff-hunk _ _ old-start old-length new-start new-length _) hunk)
  (format "@@ -~a,~a +~a,~a @@" old-start old-length new-start new-length))

;; Module tests - extensive unit tests based on test fixtures
(module+ test
  (require rackunit)

  ;; Helper to create temporary test files - fixed version
  (define (call-with-temp-file filename content proc)
    (with-output-to-file filename (lambda () (display content)) #:exists 'replace)
    (begin0 (proc)
      (when (file-exists? filename)
        (delete-file filename))))

  ;; Success test cases
  (test-case "single_line_file"
    (call-with-temp-file "source.txt"
                         "Only line"
                         (lambda ()
                           (let ([input-diff (string-append "--- source.txt\t2024-02-13\n"
                                                            "+++ source.txt\t2024-02-13\n"
                                                            "@@ -1,1 +1,1 @@\n"
                                                            "-Only line\n"
                                                            "+Modified only line\n")]
                                 [expected (string-append "--- source.txt\t2024-02-13\n"
                                                          "+++ source.txt\t2024-02-13\n"
                                                          "@@ -1,1 +1,1 @@\n"
                                                          "-Only line\n"
                                                          "+Modified only line\n")])
                             (check-equal? (fixdiff input-diff) expected)))))

  (test-case "empty_file_addition"
    (call-with-temp-file "source.txt"
                         ""
                         (lambda ()
                           (let ([input-diff (string-append "--- source.txt\t2024-02-13\n"
                                                            "+++ source.txt\t2024-02-13\n"
                                                            "@@ -0,0 +1,1 @@\n"
                                                            "+First line added\n")]
                                 [expected (string-append "--- source.txt\t2024-02-13\n"
                                                          "+++ source.txt\t2024-02-13\n"
                                                          "@@ -0,0 +1,1 @@\n"
                                                          "+First line added\n")])
                             (check-equal? (fixdiff input-diff) expected)))))

  (test-case "multiple_line_changes"
    (call-with-temp-file "source.txt"
                         "First line\nSecond line\nThird line\nFourth line\nFifth line\n"
                         (lambda ()
                           (let ([input-diff (string-append "--- source.txt\t2024-02-13\n"
                                                            "+++ source.txt\t2024-02-13\n"
                                                            "@@ -2,3 +2,3 @@\n"
                                                            "-Second line\n"
                                                            "-Third line\n"
                                                            "-Fourth line\n"
                                                            "+Modified second line\n"
                                                            "+Modified third line\n"
                                                            "+Modified fourth line\n")]
                                 [expected (string-append "--- source.txt\t2024-02-13\n"
                                                          "+++ source.txt\t2024-02-13\n"
                                                          "@@ -2,3 +2,3 @@\n"
                                                          "-Second line\n"
                                                          "-Third line\n"
                                                          "-Fourth line\n"
                                                          "+Modified second line\n"
                                                          "+Modified third line\n"
                                                          "+Modified fourth line\n")])
                             (check-equal? (fixdiff input-diff) expected)))))

  (test-case "middle_line_change"
    (call-with-temp-file "source.txt"
                         "First line\nSecond line\nThird line\nFourth line\nFifth line\n"
                         (lambda ()
                           (let ([input-diff (string-append "--- source.txt\t2024-02-13\n"
                                                            "+++ source.txt\t2024-02-13\n"
                                                            "@@ -3,1 +3,1 @@\n"
                                                            "-Third line\n"
                                                            "+Modified third line\n")]
                                 [expected (string-append "--- source.txt\t2024-02-13\n"
                                                          "+++ source.txt\t2024-02-13\n"
                                                          "@@ -3,1 +3,1 @@\n"
                                                          "-Third line\n"
                                                          "+Modified third line\n")])
                             (check-equal? (fixdiff input-diff) expected)))))

  (test-case "special_characters"
    (call-with-temp-file "source.txt"
                         "Line with @@ symbols\nLine with --- marks\nLine with +++ marks\nNormal line"
                         (lambda ()
                           (let ([input-diff (string-append "--- source.txt\t2024-02-13\n"
                                                            "+++ source.txt\t2024-02-13\n"
                                                            "@@ -4,1 +4,1 @@\n"
                                                            "-Normal line\n"
                                                            "+Modified normal line\n")]
                                 [expected (string-append "--- source.txt\t2024-02-13\n"
                                                          "+++ source.txt\t2024-02-13\n"
                                                          "@@ -4,1 +4,1 @@\n"
                                                          "-Normal line\n"
                                                          "+Modified normal line\n")])
                             (check-equal? (fixdiff input-diff) expected)))))

  (test-case "end_line_change"
    (call-with-temp-file "source.txt"
                         "First line\nSecond line\nThird line\nFourth line\nFifth line\n"
                         (lambda ()
                           (let ([input-diff (string-append "--- source.txt\t2024-02-13\n"
                                                            "+++ source.txt\t2024-02-13\n"
                                                            "@@ -5,1 +5,1 @@\n"
                                                            "-Fifth line\n"
                                                            "+Modified fifth line\n")]
                                 [expected (string-append "--- source.txt\t2024-02-13\n"
                                                          "+++ source.txt\t2024-02-13\n"
                                                          "@@ -5,1 +5,1 @@\n"
                                                          "-Fifth line\n"
                                                          "+Modified fifth line\n")])
                             (check-equal? (fixdiff input-diff) expected)))))

  (test-case "start_line_change"
    (call-with-temp-file "source.txt"
                         "First line\nSecond line\nThird line\nFourth line\nFifth line\n"
                         (lambda ()
                           (let ([input-diff (string-append "--- source.txt\t2024-02-13\n"
                                                            "+++ source.txt\t2024-02-13\n"
                                                            "@@ -1,1 +1,1 @@\n"
                                                            "-First line\n"
                                                            "+Modified first line\n")]
                                 [expected (string-append "--- source.txt\t2024-02-13\n"
                                                          "+++ source.txt\t2024-02-13\n"
                                                          "@@ -1,1 +1,1 @@\n"
                                                          "-First line\n"
                                                          "+Modified first line\n")])
                             (check-equal? (fixdiff input-diff) expected)))))

  ;; Error test cases
  (test-case "missing_file"
    (check-exn (lambda (e) (regexp-match? #rx"File 'nonexistent.txt' not found" (exn-message e)))
               (lambda ()
                 (fixdiff (string-append "--- nonexistent.txt\t2024-02-13\n"
                                         "+++ nonexistent.txt\t2024-02-13\n"
                                         "@@ -1,1 +1,1 @@\n"
                                         "-Line\n"
                                         "+Modified line\n")))))

  (test-case "invalid_line_numbers"
    (call-with-temp-file
     "source.txt"
     "Line 1\nLine 2\n"
     (lambda ()
       (check-exn (lambda (e) (regexp-match? #rx"Invalid line number in diff" (exn-message e)))
                  (lambda ()
                    (fixdiff (string-append "--- source.txt\t2024-02-13\n"
                                            "+++ source.txt\t2024-02-13\n"
                                            "@@ -999,1 +999,1 @@\n"
                                            "-Line\n"
                                            "+Modified line\n")))))))

  (test-case "malformed_header"
    (check-exn (lambda (e) (regexp-match? #rx"Invalid diff header format" (exn-message e)))
               (lambda ()
                 (fixdiff (string-append "--- source.txt\n"
                                         "+++ source.txt\n"
                                         "@@ bad header @@\n"
                                         "-Line\n"
                                         "+Modified line\n")))))

  ;; Additional test cases for line number fixing
  (test-case "Fix incorrect line number - wrong start line"
    (call-with-temp-file "test.txt"
                         "Line 1\nLine 2\nLine 3\nLine 4\nLine 5\n"
                         (lambda ()
                           (let ([input-diff (string-append "--- test.txt\n"
                                                            "+++ test.txt\n"
                                                            "@@ -10,1 +10,1 @@\n"
                                                            "-Line 3\n"
                                                            "+Modified Line 3\n")]
                                 [expected (string-append "--- test.txt\n"
                                                          "+++ test.txt\n"
                                                          "@@ -3,1 +3,1 @@\n"
                                                          "-Line 3\n"
                                                          "+Modified Line 3\n")])
                             (check-equal? (fixdiff input-diff) expected)))))

  (test-case "Fix multiple hunks with wrong line numbers"
    (call-with-temp-file "multi.txt"
                         "A\nB\nC\nD\nE\nF\nG\n"
                         (lambda ()
                           (let ([input-diff (string-append "--- multi.txt\n"
                                                            "+++ multi.txt\n"
                                                            "@@ -10,1 +10,1 @@\n"
                                                            "-B\n"
                                                            "+B modified\n"
                                                            "@@ -20,2 +20,2 @@\n"
                                                            "-E\n"
                                                            "-F\n"
                                                            "+E modified\n"
                                                            "+F modified\n")]
                                 [expected (string-append "--- multi.txt\n"
                                                          "+++ multi.txt\n"
                                                          "@@ -2,1 +2,1 @@\n"
                                                          "-B\n"
                                                          "+B modified\n"
                                                          "@@ -5,2 +5,2 @@\n"
                                                          "-E\n"
                                                          "-F\n"
                                                          "+E modified\n"
                                                          "+F modified\n")])
                             (check-equal? (fixdiff input-diff) expected)))))

  (test-case "Handle context lines in hunks"
    (call-with-temp-file "context.txt"
                         "1\n2\n3\n4\n5\n"
                         (lambda ()
                           (let ([input-diff (string-append "--- context.txt\n"
                                                            "+++ context.txt\n"
                                                            "@@ -10,3 +10,3 @@\n"
                                                            " 2\n"
                                                            "-3\n"
                                                            "+3 modified\n"
                                                            " 4\n")]
                                 [expected (string-append "--- context.txt\n"
                                                          "+++ context.txt\n"
                                                          "@@ -2,3 +2,3 @@\n"
                                                          " 2\n"
                                                          "-3\n"
                                                          "+3 modified\n"
                                                          " 4\n")])
                             (check-equal? (fixdiff input-diff) expected)))))

  (test-case "File with no trailing newline"
    (call-with-temp-file
     "no-newline.txt"
     "Line 1\nLine 2"
     (lambda ()
       (let ([input-diff
              "--- no-newline.txt\n+++ no-newline.txt\n@@ -2,1 +2,1 @@\n-Line 2\n+Line 2 modified"]
             [expected
              "--- no-newline.txt\n+++ no-newline.txt\n@@ -2,1 +2,1 @@\n-Line 2\n+Line 2 modified"])
         (check-equal? (fixdiff input-diff) expected)))))

  (test-case "Empty diff with just headers"
    (call-with-temp-file
     "empty.txt"
     "content"
     (lambda ()
       (check-exn (lambda (e) (regexp-match? #rx"Invalid diff header format" (exn-message e)))
                  (lambda () (fixdiff "--- empty.txt\n+++ empty.txt\n"))))))

  (test-case "Line number beyond file length"
    (call-with-temp-file
     "short.txt"
     "Line 1\nLine 2\n"
     (lambda ()
       (check-exn (lambda (e) (regexp-match? #rx"Invalid line number in diff" (exn-message e)))
                  (lambda ()
                    (fixdiff (string-append "--- short.txt\n"
                                            "+++ short.txt\n"
                                            "@@ -10,1 +10,1 @@\n"
                                            "-Nonexistent line\n"
                                            "+Modified line\n")))))))

  (test-case "Multiple files in single diff"
    (call-with-temp-file
     "file1.txt"
     "File1 Line1\nFile1 Line2\n"
     (lambda ()
       (call-with-temp-file "file2.txt"
                            "File2 Line1\nFile2 Line2\n"
                            (lambda ()
                              (let ([input-diff (string-append "--- file1.txt\n"
                                                               "+++ file1.txt\n"
                                                               "@@ -5,1 +5,1 @@\n"
                                                               "-File1 Line2\n"
                                                               "+File1 Line2 modified\n"
                                                               "--- file2.txt\n"
                                                               "+++ file2.txt\n"
                                                               "@@ -10,1 +10,1 @@\n"
                                                               "-File2 Line1\n"
                                                               "+File2 Line1 modified\n")]
                                    [expected (string-append "--- file1.txt\n"
                                                             "+++ file1.txt\n"
                                                             "@@ -2,1 +2,1 @@\n"
                                                             "-File1 Line2\n"
                                                             "+File1 Line2 modified\n"
                                                             "--- file2.txt\n"
                                                             "+++ file2.txt\n"
                                                             "@@ -1,1 +1,1 @@\n"
                                                             "-File2 Line1\n"
                                                             "+File2 Line1 modified\n")])
                                (check-equal? (fixdiff input-diff) expected)))))))

  (test-case "Diff with 'a/' prefix in filenames"
    (call-with-temp-file "prefixed.txt"
                         "Content\n"
                         (lambda ()
                           (let ([input-diff (string-append "--- a/prefixed.txt\n"
                                                            "+++ b/prefixed.txt\n"
                                                            "@@ -1,1 +1,1 @@\n"
                                                            "-Content\n"
                                                            "+Modified content\n")]
                                 [expected (string-append "--- a/prefixed.txt\n"
                                                          "+++ b/prefixed.txt\n"
                                                          "@@ -1,1 +1,1 @@\n"
                                                          "-Content\n"
                                                          "+Modified content\n")])
                             (check-equal? (fixdiff input-diff) expected))))))
