#lang info
(define collection "llm-md")
(define version "0.1.2")
(define pkg-desc "A domain-specific language for LLM conversations")
(define build-deps '("scribble-lib" "racket-doc" "fmt" "pollen"))
(define scribblings '(("scribblings/index.scrbl" ())))
(define license 'Apache-2.0)
(define pkg-authors '("Anuna Research"))
(define deps
  '("rackunit" "html-parsing" "sxml" "http" "parser-tools-lib" "toml" "uri-old" "goblins" "rsound"))
