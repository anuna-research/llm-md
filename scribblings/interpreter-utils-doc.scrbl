#lang scribble/manual

@require[racket/sandbox
         scribble/eval]

@title[#:tag "interpreter-utils"]{Interpreter Utilities}

@section{Overview}

This module provides utility functions used throughout the interpreter implementation including error handling, logging, profiling, and AST visualization.

@section{Error Handling Functions}

@defproc[(format-error-message [error (or/c exn? string?)]
                              [include-stack? boolean?])
         string?]{
  Formats error messages with improved readability. 
  
  Handles specialized formatting for different error types:
  @itemlist[
    @item{LLM provider errors (rate limiting, authentication, context length)}
    @item{Parser errors with line and column information}
    @item{Generic errors}
  ]
  
  If @racket[include-stack?] is true and @racket[error] is an exception, the formatted message includes a stack trace.
  
  @examples[
    #:eval (make-base-eval)
    (require racket/exn)
    (eval:alts
     (format-error-message "Parse error at line 10, column 5: Unexpected token" #f)
     "Parse Error: at line 10, column 5\n\nUnexpected token")
    (eval:alts
     (format-error-message (exn:fail:read "Read error" (current-continuation-marks)) #t)
     "Error: Read error\n\nStack Trace:\n...")
  ]
}

@defproc[(display-error [error (or/c exn? string?)]
                       [include-stack? boolean?])
         void?]{
  Displays a formatted error message to stderr.
  
  @examples[
    #:eval (make-base-eval)
    (eval:alts
     (display-error "API request failed" #f)
     (void))
  ]
}

@defproc[(with-error-handling [thunk thunk?] [debug-mode? boolean?])
         any?]{
  Executes a thunk with basic error handling, boolean (debug-mode?). Logs errors and passes them through.
  
  @examples[
    #:eval (make-base-eval)
    (eval:alts
     (with-error-handling (λ () (+ 1 2)) \#f)
     3)
  ]
}

@defproc[(colored-text [text string?]
                      [color symbol?])
         string?]{
  Formats text with ANSI color codes if supported by the terminal.
  
  Supported colors: 'red, 'green, 'yellow, 'blue, 'magenta, 'cyan, 'bold.
  
  @examples[
    #:eval (make-base-eval)
    (eval:alts
     (colored-text "Error message" 'red)
     "\033[31mError message\033[0m")
  ]
}

@section{Logging Functions}

@defproc[(log-debug [fmt string?] 
                   [arg any/c] ...)
         void?]{
  Logs a debug-level message using the interpreter's logger.
  
  @examples[
    #:eval (make-base-eval)
    (eval:alts
     (log-debug "Processing item ~a" 42)
     (void))
  ]
}

@defproc[(log-info [fmt string?] 
                  [arg any/c] ...)
         void?]{
  Logs an info-level message using the interpreter's logger.
  
  @examples[
    #:eval (make-base-eval)
    (eval:alts
     (log-info "Operation completed in ~a ms" 150)
     (void))
  ]
}

@defproc[(log-error [fmt string?] 
                   [arg any/c] ...)
         void?]{
  Logs an error-level message using the interpreter's logger.
  
  @examples[
    #:eval (make-base-eval)
    (eval:alts
     (log-error "Failed to process: ~a" "invalid input")
     (void))
  ]
}

@defproc[(debug-print [fmt string?] 
                     [arg any/c] ...)
         void?]{
  Conditionally prints debug information to current output port when debug output is enabled.
  
  @examples[
    #:eval (make-base-eval)
    (eval:alts
     (parameterize ([enable-debug-output? #t])
       (debug-print "Value: ~a" 42))
     (void))
  ]
}

@deftogether[(
  @defparam[enable-debug-output? enabled? boolean? #:value #f]
  @defparam[enable-profiling? enabled? boolean? #:value #f]
)]{
  Parameters that control debug output and profiling, respectively.
}

@section{Profiling Utilities}

@defform[(with-profiling name body ...)]{
  Executes the body expressions with profiling enabled if @racket[enable-profiling?] is true.
  Records execution time under the given name.
  
  @examples[
    #:eval (make-base-eval)
    (eval:alts
     (parameterize ([enable-profiling? #t])
       (with-profiling parse-operation
         (sleep 0.1)
         'result))
     'result)
  ]
}

@defproc[(print-profile-report) void?]{
  Prints a summary of profiling data collected through @racket[with-profiling].
  Shows calls, average time, maximum time, and minimum time for each operation.
  
  @examples[
    #:eval (make-base-eval)
    (eval:alts
     (parameterize ([enable-profiling? #t])
       (print-profile-report))
     (void))
  ]
}

@section{AST Visualization}

@defproc[(pretty-print-ast [ast llm-md-file?]) void?]{
  Pretty prints an LLM-MD AST for debugging purposes.
  
  @examples[
    #:eval (make-base-eval)
    (eval:alts
     (pretty-print-ast some-ast)
     (void))
  ]
}

@section{Cache Management}

@defproc[(clear-caches!) void?]{
  Clears the variable and expression caches used by the interpreter.
  
  @examples[
    #:eval (make-base-eval)
    (eval:alts
     (clear-caches!)
     (void))
  ]
}

@defproc[(with-clean-caches [thunk (-> any)]) any]{
  Executes a thunk with fresh caches, clearing them before and after execution.
  
  @examples[
    #:eval (make-base-eval)
    (eval:alts
     (with-clean-caches
      (λ () (perform-operation)))
     'result)
  ]
}

@section{Memory Management}

@defproc[(cleanup-agent-states!) void?]{
  Removes agent states that haven't been accessed for more than an hour.
  
  @examples[
    #:eval (make-base-eval)
    (eval:alts
     (cleanup-agent-states!)
     (void))
  ]
}

@defproc[(touch-agent-state! [state agent-state?]) void?]{
  Updates the last access timestamp of an agent state to prevent it from being cleaned up.
  
  @examples[
    #:eval (make-base-eval)
    (eval:alts
     (touch-agent-state! some-agent-state)
     (void))
  ]
}

@section{Environment Utilities}

@defproc[(make-scope [parent-env environment?]) environment?]{
  Creates a new environment with the given parent, establishing a lexical scope for variable bindings.
  
  @examples[
    #:eval (make-base-eval)
    (eval:alts
     (define child-scope (make-scope parent-env))
     (void))
  ]
}