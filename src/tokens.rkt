#lang racket

(provide (struct-out token-info))  ; Provide the struct and all associated functions

;; Struct definitions for token information
(struct token-info (token start-pos end-pos) #:transparent)
