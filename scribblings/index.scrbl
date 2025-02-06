#lang scribble/manual

@require[@for-label[racket/base
                    racket/contract
                   scribble/example]]

@title{LLM-MD: Large Language Model Markdown Documentation}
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