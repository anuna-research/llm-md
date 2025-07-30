#lang racket

(require racket/contract
         racket/match
         racket/format
         racket/string)

(provide (contract-out
          [fuzzy-match
           (-> string? string? (values boolean? number? (listof exact-nonnegative-integer?)))]
          [fuzzy-match-simple (-> string? string? boolean?)]))

#|
 @title{Fuzzy Match}
 @author{Anuna Research}
 @date{2025}

 This module provides fuzzy string matching functionality based on the
 fts_fuzzy_match algorithm by Forrest Smith. It scores matches based on
 character positions, adjacency, and other heuristics.
|#

;; Score constants
(define SEQUENTIAL_BONUS 15) ; bonus for adjacent matches
(define SEPARATOR_BONUS 30) ; bonus if match occurs after a separator
(define CAMEL_BONUS 30) ; bonus if match is uppercase and prev is lower
(define FIRST_LETTER_BONUS 15) ; bonus if the first letter is matched

(define LEADING_LETTER_PENALTY -5) ; penalty applied for every letter in str before the first match
(define MAX_LEADING_LETTER_PENALTY -15) ; maximum penalty for leading letters
(define UNMATCHED_LETTER_PENALTY -1) ; penalty for every letter that doesn't matter

(define MAX_RECURSION_DEPTH 10) ; maximum recursion depth to prevent infinite loops

;; @function{fuzzy-match}
;; @description{Performs fuzzy string matching between a pattern and a string}
;; @param[pattern]{string?} The pattern to search for
;; @param[str]{string?} The string to search in
;; @returns{(values boolean? number? (listof exact-nonnegative-integer?))}
;;   Returns three values: whether a match was found, the match score, and the list of match positions
;; @example{(fuzzy-match "fb" "FooBar")} => (values #t 137 '(0 3))
;; @note{The algorithm is case-insensitive and rewards certain match patterns}
(define (fuzzy-match pattern str)
  (search (string->list pattern) (string->list str) 0 (string->list str) 1 #f))

;; @function{fuzzy-match-simple}
;; @description{Simple version that only returns whether a match was found}
;; @param[pattern]{string?} The pattern to search for
;; @param[str]{string?} The string to search in
;; @returns{boolean?} Whether a match was found
;; @example{(fuzzy-match-simple "fb" "FooBar")} => #t
(define (fuzzy-match-simple pattern str)
  (let-values ([(found? score matches) (fuzzy-match pattern str)])
    found?))

;; Main search function
(define (search pattern str score str-begin rec-count src-matches)
  (cond
    ;; Recursion limit reached
    [(>= rec-count MAX_RECURSION_DEPTH) (values #f score '())]
    ;; Pattern or string empty
    [(or (null? pattern) (null? str)) (values #f score '())]
    ;; Perform the search
    [else
     (let ([result (search-loop pattern str str-begin rec-count src-matches '() #t #f '() 0)])
       (match result
         [(list matches first-match? rec-match? best-rec-matches best-rec-score remaining-pattern)
          (if (null? remaining-pattern)
              (let* ([matches (reverse matches)]
                     [final-score (calculate-final-score matches str-begin score)])
                (cond
                  [(and rec-match? (> best-rec-score final-score))
                   (values #t best-rec-score best-rec-matches)]
                  [else (values #t final-score matches)]))
              (if rec-match?
                  (values #t best-rec-score best-rec-matches)
                  (values #f score matches)))]
         [#f (values #f score '())]))]))

;; Main search loop
(define (search-loop pattern
                     str
                     str-begin
                     rec-count
                     src-matches
                     matches
                     first-match?
                     rec-match?
                     best-rec-matches
                     best-rec-score)
  (match* (pattern str)
    ;; Pattern exhausted - success
    [('() _) (list matches first-match? rec-match? best-rec-matches best-rec-score '())]
    ;; String exhausted but pattern remains - partial match
    [(_ '()) (list matches first-match? rec-match? best-rec-matches best-rec-score pattern)]
    ;; Continue searching
    [((cons pat-head pat-tail) (cons str-head str-tail))
     (if (char-ci=? pat-head str-head)
         ;; Character matches
         (let* ([curr-pos (- (length str-begin) (length str))]
                ;; Handle first match
                [matches (if (and first-match? src-matches) src-matches matches)]
                [first-match? #f])
           ;; Check for recursive match - properly handle multiple values
           (let-values ([(rec-found? rec-score rec-matches)
                         (search pat-tail str-tail 0 str-begin (+ rec-count 1) matches)])
             (let* ([rec-match? (or rec-match? rec-found?)]
                    [best-rec-matches (if (and rec-found?
                                               (or (not rec-match?) (> rec-score best-rec-score)))
                                          rec-matches
                                          best-rec-matches)]
                    [best-rec-score (if (and rec-found?
                                             (or (not rec-match?) (> rec-score best-rec-score)))
                                        rec-score
                                        best-rec-score)])
               ;; Continue with next character in pattern
               (search-loop pat-tail
                            str-tail
                            str-begin
                            rec-count
                            src-matches
                            (cons curr-pos matches)
                            first-match?
                            rec-match?
                            best-rec-matches
                            best-rec-score))))
         ;; Character doesn't match - continue with next character in string
         (search-loop pattern
                      str-tail
                      str-begin
                      rec-count
                      src-matches
                      matches
                      first-match?
                      rec-match?
                      best-rec-matches
                      best-rec-score))]))

;; Calculate the final score for a match
(define (calculate-final-score matches str-begin base-score)
  (let* ([penalty (calculate-leading-penalty matches)]
         [unmatched-penalty (* UNMATCHED_LETTER_PENALTY (- (length str-begin) (length matches)))]
         [bonus (calculate-match-bonuses matches str-begin)])
    (+ 100 penalty unmatched-penalty bonus)))

;; Calculate penalty for leading letters
(define (calculate-leading-penalty matches)
  (if (null? matches)
      0
      (let ([penalty (* LEADING_LETTER_PENALTY (car matches))])
        (max penalty MAX_LEADING_LETTER_PENALTY))))

;; Calculate bonuses for match positions
(define (calculate-match-bonuses matches str-begin)
  (let loop ([matches matches]
             [prev-match #f]
             [idx 0]
             [total-bonus 0])
    (if (null? matches)
        total-bonus
        (let* ([curr-match (car matches)]
               [sequential-bonus
                (if (and prev-match (= curr-match (+ prev-match 1))) SEQUENTIAL_BONUS 0)]
               [position-bonus (calculate-position-bonus curr-match str-begin)])
          (loop (cdr matches)
                curr-match
                (+ idx 1)
                (+ total-bonus sequential-bonus position-bonus))))))

;; Calculate bonus for a specific position
(define (calculate-position-bonus pos str-begin)
  (cond
    ;; First letter bonus
    [(= pos 0) FIRST_LETTER_BONUS]
    ;; Check for separator or camel case
    [else
     (let ([prev-char (list-ref str-begin (- pos 1))]
           [curr-char (list-ref str-begin pos)])
       (+ (if (or (char=? prev-char #\_) (char=? prev-char #\space)) SEPARATOR_BONUS 0)
          (if (and (not (char=? prev-char #\space))
                   (char-lower-case? prev-char)
                   (not (char=? curr-char #\space))
                   (char-upper-case? curr-char))
              CAMEL_BONUS
              0)))]))

;; Test submodule
(module+ test
  (require rackunit)

  (test-case "Basic fuzzy matching"
    (let-values ([(found? score matches) (fuzzy-match "fb" "FooBar")])
      (check-true found?)
      (check-equal? matches '(0 3))))

  (test-case "Case insensitive matching"
    (let-values ([(found? score matches) (fuzzy-match "FB" "foobar")])
      (check-true found?)
      (check-equal? matches '(0 3))))

  (test-case "Sequential bonus"
    ;; Test sequential matches vs non-sequential without separators
    (let-values ([(found1? score1 matches1) (fuzzy-match "abc" "abc")])
      (let-values ([(found2? score2 matches2) (fuzzy-match "abc" "aXbXc")])
        (check-true (> score1 score2)))))

  (test-case "Camel case bonus"
    (let-values ([(found1? score1 matches1) (fuzzy-match "fb" "FooBar")])
      (let-values ([(found2? score2 matches2) (fuzzy-match "fb" "foobar")])
        (check-true (> score1 score2)))))

  (test-case "No match"
    (let-values ([(found? score matches) (fuzzy-match "xyz" "abcdef")])
      (check-false found?)))

  (test-case "Empty pattern"
    (let-values ([(found? score matches) (fuzzy-match "" "foobar")])
      (check-false found?)))

  (test-case "Empty string"
    (let-values ([(found? score matches) (fuzzy-match "foo" "")])
      (check-false found?)))

  (test-case "Separator bonus"
    (let-values ([(found1? score1 matches1) (fuzzy-match "fb" "foo_bar")])
      (let-values ([(found2? score2 matches2) (fuzzy-match "fb" "foobar")])
        (check-true (> score1 score2)))))

  (test-case "Simple match function"
    (check-true (fuzzy-match-simple "fb" "FooBar"))
    (check-false (fuzzy-match-simple "xyz" "FooBar"))))
