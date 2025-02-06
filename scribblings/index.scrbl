#lang scribble/manual

@require[@for-label[racket/base
                    racket/contract
                    scribble/example]]

@(require scribble/html-properties
          scribble/core
          (prefix-in xml: xml))

@(define (make-meta-tags #:description [desc ""]
                        #:keywords [keys ""]
                        #:author [author ""]
                        #:og-title [og-title ""]
                        #:og-desc [og-desc desc]
                        #:og-type [og-type "website"]
                        #:og-url [og-url ""]
                        #:og-image [og-image ""]
                        #:og-image-type [og-image-type "image/png"]
                        #:og-image-width [og-image-width "1200"]
                        #:og-image-height [og-image-height "630"])
   (list
    (make-head-extra (xml:string->xexpr (format "<meta name=\"description\" content=\"~a\" />" desc)))
    (make-head-extra (xml:string->xexpr (format "<meta name=\"keywords\" content=\"~a\" />" keys)))
    (make-head-extra (xml:string->xexpr (format "<meta name=\"author\" content=\"~a\" />" author)))
    (make-head-extra (xml:string->xexpr (format "<meta property=\"og:title\" content=\"~a\" />" og-title)))
    (make-head-extra (xml:string->xexpr (format "<meta property=\"og:description\" content=\"~a\" />" og-desc)))
    (make-head-extra (xml:string->xexpr (format "<meta property=\"og:type\" content=\"~a\" />" og-type)))
    (make-head-extra (xml:string->xexpr (format "<meta property=\"og:url\" content=\"~a\" />" og-url)))
    (make-head-extra (xml:string->xexpr (format "<meta property=\"og:image\" content=\"~a\" />" og-image)))
    (make-head-extra (xml:string->xexpr (format "<meta property=\"og:image:type\" content=\"~a\" />" og-image-type)))
    (make-head-extra (xml:string->xexpr (format "<meta property=\"og:image:width\" content=\"~a\" />" og-image-width)))
    (make-head-extra (xml:string->xexpr (format "<meta property=\"og:image:height\" content=\"~a\" />" og-image-height)))
    (make-head-extra (xml:string->xexpr "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\" />"))))

@title[#:style (style #f 
                     (make-meta-tags
                       #:description "LLM-MD - a simple, powerful tool to use AI."
                       #:keywords "LLM, Markdown, Grammar, BNF"
                       #:author "Hugo O'Connor"
                       #:og-title "LLM-MD - Large Language Model Markdown"
                       #:og-type "documentation"
                       #:og-url "https://llm.md"
                       #:og-image "https://imagedelivery.net/O-SJhBv1S1zUZFvTxrBOhQ/c2b1aa50-0938-4721-178f-da2109c93100/public"
                       #:og-image-type "image/avif"
                       #:og-image-width "1200"
                       #:og-image-height "630"))
      ]{LLM-MD: Large Language Model Markdown Documentation}
@author{Hugo O'Connor}

@nested[#:style 'inset]{
  @italic{This is an alpha release. The API may change significantly.}
  @codeblock|{
     llm-md -i ./input.md
  }|
  @hyperlink["https://gitlab.com/anuna/llm-md"]{llm-md git repo}        
}

@table-of-contents[]

@section{Overview}

LLM-MD is a domain-specific language for defining and managing conversations with Large Language Models (LLMs). 
It provides a structured way to:

@itemlist[
  @item{Define agent-based conversations}
  @item{Manage message flows between agents}
  @item{Handle context and state}
  @item{Process commands and operations}
]

@section{Version History}

@itemlist[
  @item{@bold{0.1.0-alpha} (2024)
    @itemlist[
      @item{Initial alpha release}
      @item{Basic AST structure implementation}
      @item{Core message and agent types}
      @item{Basic command processing}
    ]
  }
]


@include-section["parser-module.scrbl"]
@include-section["interpreter-module.scrbl"]
@include-section["llms-module.scrbl"] 

@include-section["llm-md-bnf.scrbl"] 

@section{License}

This documentation and the associated software are provided under the Apache License Version 2.0