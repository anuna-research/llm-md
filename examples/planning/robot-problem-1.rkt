#lang racket

;; Robot Navigation Problem 1
;; Goal: Move key from room1 to room2

(hash 'name
      "robot-problem-1"
      'description
      "Move key from room1 to room2"
      'objects
      '(robot key room1 room2)
      'initial-state
      (hash 'robot-at-room1
            #t
            'object-at-key-room1
            #t
            'robot-hands-free
            #t
            'connected-room1-room2
            #t
            'connected-room2-room1
            #t)
      'goal
      '(object-at key room2))
