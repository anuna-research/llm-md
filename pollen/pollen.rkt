#lang racket/base
(require pollen/decode
         txexpr
         pollen/tag
         pollen/template)
(provide (all-defined-out))

(define (h1 . xs)
  `(h1 ,@xs))
(define (h2 . xs)
  `(h2 ,@xs))
(define (h3 . xs)
  `(h3 ,@xs))
(define (margin . xs)
  `(div ((class "margin-note")) ,@xs))
(define (codeblock . xs)
  `(pre ((class "code")) ,@xs))

(define (root . elements)
  (txexpr 'root empty elements))
