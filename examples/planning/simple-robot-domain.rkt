#lang racket

;; Simple Robot Navigation Domain
;; Robot can move between rooms and pick up objects

(hash 'name
      "robot-navigation"
      'description
      "Simple robot navigation and object manipulation"
      'actions
      ;; Move robot between rooms
      (list (hash 'name
                  'move-robot
                  'parameters
                  '(?from ?to)
                  'preconditions
                  '(robot-at ?from connected ?from ?to)
                  'effects
                  '(robot-at ?to not-robot-at ?from))
            ;; Pick up object
            (hash 'name
                  'pickup
                  'parameters
                  '(?object ?location)
                  'preconditions
                  '(robot-at ?location object-at ?object ?location robot-hands-free)
                  'effects
                  '(holding ?object not-object-at ?object ?location not-robot-hands-free))
            ;; Drop object
            (hash 'name
                  'drop
                  'parameters
                  '(?object ?location)
                  'preconditions
                  '(robot-at ?location holding ?object)
                  'effects
                  '(object-at ?object ?location robot-hands-free not-holding ?object))))
