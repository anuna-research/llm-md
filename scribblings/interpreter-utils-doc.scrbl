#lang scribble/manual

@title[#:tag "interpreter-utils"]{Interpreter Utilities}

@section{Overview}

This module provides utility functions used throughout the interpreter implementation for handling common operations like caching, profiling, and data manipulation.

@section{Caching Functions}

@defproc[(cache-get [key any/c]) (or/c any/c #f)]{ 
 Retrieves a value from the interpreter cache using the provided key.
 Returns #f if the key is not found.
 
 @codeblock|{
 (define result (cache-get 'example-key))
 }|
}

@defproc[(cache-set! [key any/c] 
                     [value any/c]) 
         void?]{ 
 Stores a value in the interpreter cache with the specified key.
 
 @codeblock|{
 (cache-set! 'example-key "cached value")
 }|
}

@defproc[(clear-cache!) void?]{ 
 Removes all entries from the interpreter cache.
 
 @codeblock|{
 (clear-cache!)
 }|
}

@section{Profiling Utilities}

@defproc[(start-profile!) void?]{ 
 Begins performance profiling of interpreter operations.
 
 @codeblock|{
 (start-profile!)
 }|
}

@defproc[(stop-profile!) void?]{ 
 Stops performance profiling and returns collected metrics.
 
 @codeblock|{
 (stop-profile!)
 }|
}

@defproc[(with-profiling [thunk (-> any/c)]) 
         any/c]{ 
 Executes the provided thunk with profiling enabled.
 Returns the result of the thunk.
 
 @codeblock|{
 (with-profiling
  (λ () 
    (perform-operation)))
 }|
}

@section{Debug Utilities}

@defproc[(debug-log [message string?] 
                    [#:level level (or/c 'info 'warning 'error) 'info])
         void?]{ 
 Logs a debug message at the specified level.
 
 @codeblock|{
 (debug-log "Processing started" #:level 'info)
 }|
}

@defproc[(with-debug [thunk (-> any/c)]) 
         any/c]{ 
 Executes the provided thunk with debug logging enabled.
 Returns the result of the thunk.
 
 @codeblock|{
 (with-debug
  (λ () 
    (process-content)))
 }|
}

@section{Data Manipulation}

@defproc[(deep-copy [value any/c]) 
         any/c]{ 
 Creates a deep copy of the provided value.
 Handles nested structures including lists, vectors, and hash tables.
 
 @codeblock|{
 (define original (hash 'a 1 'b (list 1 2 3)))
 (define copy (deep-copy original))
 }|
}

@defproc[(merge-environments [env1 environment?] 
                            [env2 environment?])
         environment?]{ 
 Merges two environments, with env2 taking precedence for overlapping bindings.
 
 @codeblock|{
 (define merged 
   (merge-environments base-env override-env))
 }|
}

@defproc[(sanitize-string [input string?]) 
         string?]{ 
 Sanitizes a string by removing or escaping unsafe characters.
 
 @codeblock|{
 (define safe-string 
   (sanitize-string "input<with>special&chars"))
 }|
}

@section{File Operations}

@defproc[(ensure-directory! [path path-string?]) 
         void?]{ 
 Ensures that the specified directory exists, creating it if necessary.
 
 @codeblock|{
 (ensure-directory! "cache/data")
 }|
}

@defproc[(safe-file-write [content any/c]
                          [path path-string?])
         void?]{ 
 Safely writes content to a file with atomic operations.
 
 @codeblock|{
 (safe-file-write 
  '(data structure) 
  "output.dat")
 }|
}

@defproc[(read-file-content [path path-string?])
         (or/c string? #f)]{ 
 Reads the content of a file, returning #f if the file cannot be read.
 
 @codeblock|{
 (define content 
   (read-file-content "input.txt"))
 }|
}

@section{Error Handling}

@defproc[(with-error-handling [thunk (-> any/c)]
                             [#:on-error handler (-> exn? any/c) raise])
         any/c]{ 
 Executes a thunk with error handling, using the provided error handler.
 
 @codeblock|{
 (with-error-handling
  (λ () (risky-operation))
  #:on-error (λ (e) 
               (log-error e)
               'default-value))
 }|
}

@defproc[(format-error-message [msg string?]
                              [#:details details (or/c string? #f) #f])
         string?]{ 
 Formats an error message with optional details.
 
 @codeblock|{
 (define error-msg
   (format-error-message 
    "Operation failed"
    #:details "Invalid input"))
 }|
}

@defstruct[(exn:fail:interpreter exn:fail) 
           ([message string?]
            [continuation-marks continuation-mark-set?])]{ 
 Represents an interpreter-specific exception.
 
 @codeblock|{
 (raise (exn:fail:interpreter 
         "Interpretation failed"
         (current-continuation-marks)))
 }|
}