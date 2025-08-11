#lang racket

;; Test the empty string case
(define (test-is-simplified-diff? content)
  (let* ([lines (string-split content "\n")]
         [diff-prefixed-lines (count (lambda (line)
                                       (or (string-prefix? line "+")
                                           (string-prefix? line "-")))
                                     lines)]
         [context-like-lines (count (lambda (line)
                                      (or (string=? line "")
                                          (string=? line "```diff")
                                          (string=? line "```")
                                          (string-prefix? line " ")))
                                    lines)]
         [possible-context-lines (count (lambda (line)
                                          (and (not (string=? line ""))
                                               (not (string=? line "```diff"))
                                               (not (string=? line "```"))
                                               (not (string-prefix? line " "))
                                               (not (string-prefix? line "+"))
                                               (not (string-prefix? line "-"))
                                               (or (string-prefix? line "#")
                                                   (string-prefix? line "*")
                                                   (string-prefix? line "- ")
                                                   (< (string-length line) 100))))
                                        lines)]
         [total-lines (length lines)]
         [properly-formatted-lines (+ diff-prefixed-lines context-like-lines)]
         [total-acceptable-lines (+ properly-formatted-lines possible-context-lines)])
    
    (displayln (format "Testing: ~s" content))
    (displayln (format "Lines: ~s" lines))
    (displayln (format "diff-prefixed: ~a, context-like: ~a, possible-context: ~a" 
                       diff-prefixed-lines context-like-lines possible-context-lines))
    (displayln (format "total: ~a, acceptable: ~a, ratio: ~a"
                       total-lines total-acceptable-lines 
                       (if (> total-lines 0) (/ total-acceptable-lines total-lines) 0)))
    (displayln (format "Conditions: total-acceptable > 0? ~a, ratio >= 0.8? ~a, (diff > 0 OR context > 0)? ~a"
                       (> total-acceptable-lines 0)
                       (if (> total-lines 0) (>= (/ total-acceptable-lines total-lines) 0.8) #f)
                       (or (> diff-prefixed-lines 0) (> context-like-lines 0))))
    
    (and (> total-acceptable-lines 0)
         (if (> total-lines 0) (>= (/ total-acceptable-lines total-lines) 0.8) #f)
         (or (> diff-prefixed-lines 0)
             (> context-like-lines 0)))))

(displayln "Testing empty string:")
(displayln (format "Result: ~a" (test-is-simplified-diff? "")))