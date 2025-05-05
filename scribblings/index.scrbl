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
                       #:description "llm-md - a simple, powerful tool to use AI."
                       #:keywords "LLM, Markdown, Grammar, BNF"
                       #:author "Hugo O'Connor"
                       #:og-title "llm-md - Large Language Model Markdown"
                       #:og-type "documentation"
                       #:og-url "https://llm.md"
                       #:og-image "https://imagedelivery.net/O-SJhBv1S1zUZFvTxrBOhQ/c2b1aa50-0938-4721-178f-da2109c93100/public"
                       #:og-image-type "image/avif"
                       #:og-image-width "1200"
                       #:og-image-height "630"))
      ]{llm-md: Large Language Model Markdown Documentation}
@author{Hugo O'Connor}

@nested[#:style 'inset]{
  @italic{This is an alpha release. The API may change significantly.}
  
  @bold{Modern Command Usage:} @tt{llm-md <command> [ <option> ... ] [<file>]}
  
  @bold{Commands:}
  
  @nested{
    @tt{parse}
    @linebreak{}
    @hspace[2]Parse an LLM-MD file and print its AST
    
    @tt{evaluate}
    @linebreak{}
    @hspace[2]Process an LLM-MD file (default if command omitted)
    
    @tt{run}
    @linebreak{}
    @hspace[2]Alias for 'evaluate'

    @tt{create}
    @linebreak{}
    @hspace[2]Wizard to generate a new llm-md file

    @tt{create context}
    @linebreak{}
    @hspace[2]Generate context variables for files and folders in a given directory.

    @tt{validate}
    @linebreak{}
    @hspace[2]Check syntax without executing the file
    
    @tt{update}
    @linebreak{}
    @hspace[2]Update to the latest version
    
    @tt{version}
    @linebreak{}
    @hspace[2]Display the current version
    
    @tt{help}
    @linebreak{}
    @hspace[2]Show this help message
  }
  
  @bold{Legacy Usage:} @tt{llm-md [ <option> ... ] [<file>]}
  
  @bold{Options:}
  
  @nested{
    @tt{-i <file-path>, --input <file-path>}
    @linebreak{}
    @hspace[2]Input llm-md file to process
    
    @tt{-p, --parse}
    @linebreak{}
    @hspace[2]Only parse and print AST (don't evaluate)
    
    @tt{-o <file-path>, --output <file-path>}
    @linebreak{}
    @hspace[2]Save output to specified file
    
    @tt{--no-append}
    @linebreak{}
    @hspace[2]Don't append response to input file (responses are appended by default)
    
    @tt{-d, --debug}
    @linebreak{}
    @hspace[2]Show detailed error information including stack traces
    
    @tt{--provider <provider-name>}
    @linebreak{}
    @hspace[2]LLM provider to use (anthropic, openai)
    
    @tt{--model <model-name>}
    @linebreak{}
    @hspace[2]Model to use (defaults to provider's default model)
    
    @tt{-v, --version}
    @linebreak{}
    @hspace[2]Display the current version
    
    @tt{-u, --update}
    @linebreak{}
    @hspace[2]Update to the latest version
    
    @tt{--check-update}
    @linebreak{}
    @hspace[2]Check if a new version is available

    @tt{--splice <file-or-text>}
    @linebreak{}
    @hspace[2]Content to splice into input tags in the LLM-MD file

    @tt{--help, -h}
    @linebreak{}
    @hspace[2]Show this help
  }
  
  @para{Examples:}
  
  @nested{
    @tt{llm-md parse file.md}
    @linebreak{}
    @hspace[2]Parse an LLM-MD file and print its AST
    
    @tt{llm-md evaluate file.md}
    @linebreak{}
    @hspace[2]Process an LLM-MD file with default behavior
    
    @tt{llm-md run file.md -o output.json}
    @linebreak{}
    @hspace[2]Process a file and save to JSON

    @tt{llm-md create myfile.md}
    @linebreak{}
    @hspace[2]Create a new file with interactive wizard

    @tt{llm-md create myfile.md --template coding}
    @linebreak{}
    @hspace[2]Create a new file with the coding template

    @tt{llm-md create context ./src}
    @linebreak{}   
    @hspace[2]Create context variables for the src folder and its contents.

    @tt{llm-md validate file.md}
    @linebreak{}  
    @hspace[2]Check syntax without executing the file

    @tt{llm-md evaluate file.md --splice content.txt}
    @linebreak{}
    @hspace[2]Splice content from file into input tags

    @tt{echo "hello world" | llm-md evaluate file.md}
    @linebreak{}
    @hspace[2]Pipe content from stdin into input tags

    @tt{llm-md version}
    @linebreak{}
    @hspace[2]Display version information
  }
  
  @para{Multiple single-letter switches can be combined after one @tt{-}. For example, @tt{-h-} is the same as @tt{-h --}.}
  
  @bold{Build Instructions:}
  
  @para{To build the executable from source:}
  
  @codeblock|{
    raco pkg update -a && raco pkg install --auto --no-docs
    raco exe -o llm-md main.rkt
  }|

 @bold{Git repo:}
 @linebreak{}
 @hyperlink["https://codeberg.org/anuna/llm-md"]{https://codeberg.org/anuna/llm-md}
}

@table-of-contents[]

@section{Overview}

LLM-MD is a domain-specific language for defining and managing conversations with Large Language Models (LLMs). It provides a structured framework for creating, orchestrating, and analyzing complex LLM interactions through a markdown-inspired syntax.

@itemlist[
  @item{Define agent-based conversations with multiple participants and personas}
  @item{Orchestrate a directed graph of messages between agents using sequential, fan-out, and fan-in operations}
  @item{Manage context, state, and variables throughout conversation lifecycles}
  @item{Process embedded commands, shell operations, and control flow structures}
  @item{Configure and interact with any RESTful LLM provider (OpenAI, Anthropic, Google, Mistral)}
  @item{Parse and transform conversation structures with a comprehensive AST}
  @item{Stream responses for real-time interaction and feedback}
  @item{Maintain conversation history as flat files with automatic response appending}
  @item{Extend functionality through custom provider configurations}
]

LLM-MD combines the readability of markdown with the power of a programming language, enabling both simple conversational prototyping and sophisticated multi-agent systems development in a single, expressive format.

@para{For user-friendly documentation, tutorials, and practical examples, please visit @hyperlink["http://llm.md"]{the llm-md user guide}.}

@subsection{Separation of Concerns}

LLM-MD provides a clean separation of concerns that makes it flexible and powerful:

@itemlist[
  @item{@bold{Content vs. Structure} - Separate the conversation content from the structural flow and agent relationships}
  @item{@bold{Logic vs. Presentation} - Distinguish between the logical flow of interactions and their textual presentation}
  @item{@bold{Configuration vs. Execution} - Decouple provider/model configuration from the actual conversation execution}
  @item{@bold{Plain Text Advantage} - Works with any text editor, enabling seamless integration with existing workflows}
  @item{@bold{File-Based Interface} - Conversations are stored as readable, versionable text files that can be managed with standard version control tools}
  @item{@bold{Tool Independence} - Process and execute conversations from the command line without requiring specialized IDEs or interfaces. Avoid vendor lock-in}
]

This separation makes LLM-MD both accessible to beginners and powerful for experts, allowing conversations to be created, edited, and shared using standard tools while maintaining the full expressive power of a purpose-built conversational programming language.

@section{Version History}

@itemlist[
  @item{@bold{Glossolalia - 0.1.0-alpha} (March 2025)
    @itemlist[
      @item{Initial alpha release}
      @item{Complete parser implementation with lexer and abstract syntax tree (AST) structures}
      @item{Interpreter with environment, agent, and execution context management}
      @item{Support for multiple LLM providers including OpenAI, Anthropic, Google, and Mistral}
      @item{Command processing system with shell commands, variable operations, and control flow}
      @item{Agent-based conversation modeling with sequential, fan-out, and fan-in operations}
      @item{Context management with TOML configuration}
      @item{Streaming response support for compatible providers}
      @item{Custom provider configuration API}
      @item{Cost estimation and token counting utilities}
      @item{Error handling and logging infrastructure}
    ]
  }
]


@include-section["parser-module.scrbl"]
@include-section["interpreter-module.scrbl"]
@include-section["llms-module.scrbl"] 
@include-section["llm-md-bnf.scrbl"] 

@section{License}

This documentation and the associated software are provided under the Apache License Version 2.0 @~cite[bib-OConnor2024]


@(require scriblib/autobib)

@(define-cite ~cite citet generate-bibliography #:style author+date-style)

@(define bib-OConnor2024
   (make-bib
    #:title    "llm-md: A Domain-Specific Language for Large Language Model Conversations"
    #:author   (authors "Hugo O'Connor")
    #:date     "2024"
    #:location (techrpt-location #:institution "Anuna Research"
                                 #:number "AR-2024-01")
    #:url      "https://llm.md"
    #:note     "Version 0.1.0-alpha \"Glossolalia\""))


@(generate-bibliography #:sec-title "Citation")