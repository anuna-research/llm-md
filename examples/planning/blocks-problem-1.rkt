#lang racket

;; Blocks World Problem 1
;; Goal: Stack block A on block B

(hash
 'name
 "blocks-problem-1"
 'description
 "Stack block A on block B"
 'objects
 '(block-a block-b table)
 'initial-state
 (hash 'clear-block-a #t 'clear-block-b #t 'clear-table #t 'on-table-block-a #t 'on-table-block-b #t)
 'goal
 '(on block-a block-b))
