#lang info
(define name "llm-md")
(define version "0.1.0-alpha")
(define pkg-desc "A domain-specific language for LLM conversations")
(define build-deps '("scribble-lib" "racket-doc"))
(define scribblings '(("scribblings/main.scrbl" ())))
(define pkg-authors '("Hugo O'Connor"))
(define deps '("rackunit"
               "html-parsing"
               "sxml"
               "http"
               "parser-tools-lib"
               "toml"
               "uri-old"
               ))
