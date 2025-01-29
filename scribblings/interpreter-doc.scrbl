#lang scribble/manual

@title[#:tag "interpreter"]{Interpreter}

@section{Overview}

The interpreter module provides functionality for executing LLM-MD files and strings, processing messages, and managing the interpretation environment.

@section{Main Interface}

@defproc[(interpret-file [path path-string?]
                        [#:debug? debug? boolean? #f]
                        [#:profile? profile? boolean? #f])
         any/c]{
 Interprets an LLM-MD file from the given path.
 
 Arguments:
 @itemlist[
   @item{@bold{path} - Path to the LLM-MD file to interpret}
   @item{@bold{debug?} - When true, enables debug output}
   @item{@bold{profile?} - When true, enables performance profiling}
 ]
}

@defproc[(interpret-content-item [_item any/c]
                                [env environment?])
         any/c]{
 Interprets a single content item within a message.
 
 Supports these content types:
 @itemlist[
   @item{@bold{Text content:} Plain text content}
   @item{@bold{Links:} Hyperlinks with optional titles}
   @item{@bold{Images:} Images with alt text and optional titles}
   @item{@bold{Commands:} LLM-MD commands}
   @item{@bold{Comments:} Comments in the content}
   @item{@bold{Escaped text:} Escaped text content}
   @item{@bold{Newlines:} Explicit newlines}
 ]
}

@section{Initialization and Cleanup}

@defproc[(initialize-interpreter!) void?]{
 Initializes the interpreter by clearing caches and agent states.
 Should be called before starting interpretation.
}

@defproc[(shutdown-interpreter!) void?]{
 Performs cleanup operations including cache clearing and agent state cleanup.
 Should be called when finished with interpretation.
}

@section{Helper Functions}

@defproc[(process-link [text string?]
                       [url string?]
                       [title (or/c string? #f)]
                       [env environment?])
         list?]{
 Processes a link, optionally fetching its content if configured in the environment.
 Returns a link structure with text, URL, title, and optionally fetched content.
}

@defproc[(fetch-url-content [url-string string?])
         (or/c string? #f)]{
 Fetches and processes content from a URL.
 Returns the processed text content (the text of the <body />) or #f if fetching fails.
}