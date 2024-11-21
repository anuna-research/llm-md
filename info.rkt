#lang info
(define name "llm-md")
(define version "0.0.0")
(define pkg-authors '("Hugo O'Connor"))
(define pkg-desc "A parser for LLM Markdown files")
(define deps '("rackunit"
               "html-parsing"
               "sxml"
               "http"
               "parser-tools-lib"
               "toml"
               "uri-old"
               ))
