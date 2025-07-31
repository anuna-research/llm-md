#lang racket

;; Blocks World Domain
;; Classic AI planning domain for stacking blocks

(hash 'name
      "blocks-world"
      'description
      "Classic blocks world planning domain"
      'actions
      ;; Move block from one location to another
      (list (hash 'name
                  'move-block
                  'parameters
                  '(?block ?from ?to)
                  'preconditions
                  '(clear ?block clear ?to on ?block ?from)
                  'effects
                  '(on ?block ?to clear ?from not-clear ?to not-on ?block ?from))
            ;; Move block to table
            (hash 'name
                  'move-to-table
                  'parameters
                  '(?block ?from)
                  'preconditions
                  '(clear ?block on ?block ?from)
                  'effects
                  '(on-table ?block clear ?from not-on ?block ?from))
            ;; Stack one block on another
            (hash 'name
                  'stack
                  'parameters
                  '(?block1 ?block2)
                  'preconditions
                  '(clear ?block1 clear ?block2 on-table ?block1)
                  'effects
                  '(on ?block1 ?block2 not-clear ?block2 not-on-table ?block1))
            ;; Unstack block from another
            (hash 'name
                  'unstack
                  'parameters
                  '(?block1 ?block2)
                  'preconditions
                  '(clear ?block1 on ?block1 ?block2)
                  'effects
                  '(clear ?block2 on-table ?block1 not-on ?block1 ?block2))))
