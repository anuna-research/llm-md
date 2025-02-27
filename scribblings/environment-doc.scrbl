#lang scribble/manual

@title[#:tag "environment"]{Environment}

@section{Overview}

The environment module provides a structured way to manage variable bindings in the interpreter. It implements a hierarchical environment system where variables can be defined, looked up, and modified across different scopes.

@section{Data Structures}

@defstruct[environment ([bindings hash?] [parent (or/c environment? #f)])]{
  Represents an environment for variable bindings.
  
  @itemlist[
    @item{@bold{bindings} - A hash table mapping variable names to values}
    @item{@bold{parent} - The parent environment or #f if this is a root environment}
  ]
}

@section{Environment Creation}

@defproc[(make-environment [parent (or/c environment? #f) #f]) environment?]{
  Creates a new environment with an optional parent.
  
  The new environment includes metadata like a unique ID, timestamp of creation, and a generated name that reflects its relationship to any parent environment.
  
  @codeblock{
    (define global-env (make-environment))
    (define local-env (make-environment global-env))
  }
}

@defproc[(make-global-environment) environment?]{
  Creates or returns the global environment singleton.
  
  This function ensures there is only one global environment instance. Subsequent calls return the same instance.
  
  @codeblock{
    (define global-env (make-global-environment))
  }
}

@section{Variable Operations}

@defproc[(lookup-variable [name string?] [env environment?]) any/c]{
  Looks up a variable in the environment chain, starting from the given environment and proceeding up through parent environments until the variable is found or the chain ends.
  
  Returns the variable's value or #f if not found.
  
  @codeblock{
    (lookup-variable "x" my-env)
  }
}

@defproc[(lookup-variable/default [name string?] [env environment?] [default any/c]) any/c]{
  Looks up a variable with a default value if not found in the environment chain.
  
  Returns the variable's value or the provided default if not found.
  
  @codeblock{
    (lookup-variable/default "x" my-env 0)
  }
}

@defproc[(set-variable! [name string?] [value any/c] [env environment?]) void?]{
  Sets a variable's value in the environment chain.
  
  If the variable is already defined in the environment chain, updates its value in the defining environment. 
  Otherwise, adds the variable to the current environment.
  
  @codeblock{
    (set-variable! "x" 42 my-env)
  }
}

@defproc[(define-variable! [var string?] [val any/c] [env environment?]) void?]{
  Defines a new variable in the current environment.
  
  This always creates or updates the variable in the specified environment, regardless of whether it exists in parent environments.
  
  @codeblock{
    (define-variable! "x" 42 my-env)
  }
}

@defproc[(find-defining-environment [name string?] [env environment?]) (or/c environment? #f)]{
  Finds the environment where a variable is defined.
  
  Returns the environment containing the variable definition or #f if not found in the environment chain.
  
  @codeblock{
    (define defining-env (find-defining-environment "x" my-env))
  }
}

@defproc[(delete-variable! [name string?] [env environment?]) boolean?]{
  Removes a variable from its defining environment.
  
  Returns #t if the variable was found and deleted, #f otherwise.
  
  @codeblock{
    (delete-variable! "x" my-env)
  }
}

@defproc[(variable-exists? [name string?] [env environment?]) boolean?]{
  Checks if a variable exists in the environment chain.
  
  Returns #t if the variable exists, #f otherwise.
  
  @codeblock{
    (variable-exists? "x" my-env)
  }
}

@section{Environment Manipulation}

@defproc[(extend-environment [vars (listof string?)] [vals (listof any/c)] [base-env environment?]) environment?]{
  Creates a new environment with given bindings and parent.
  
  The number of variables must match the number of values. Returns a new environment that extends the base environment with the specified bindings.
  
  @codeblock{
    (define extended-env (extend-environment '("x" "y") '(1 2) base-env))
  }
}

@defproc[(with-extended-environment [base-env environment?] [vars (listof string?)] [vals (listof any/c)] [thunk (-> environment? any)]) any]{
  Executes a function in an extended environment.
  
  Creates a new environment extending the base environment with the specified variables and values, then calls the given function with that environment and returns its result.
  
  @codeblock{
    (with-extended-environment base-env '("x" "y") '(1 2)
      (lambda (env) (+ (lookup-variable "x" env) (lookup-variable "y" env))))
  }
}

@defproc[(get-environment-chain [env environment?]) (listof environment?)]{
  Gets a list of environments in the chain from current to root.
  
  Returns a list starting with the given environment, followed by its parent, and so on up to the root environment.
  
  @codeblock{
    (define env-chain (get-environment-chain my-env))
  }
}

@defproc[(get-all-bindings [env environment?]) (hash/c string? any/c)]{
  Gets all bindings visible from the current environment.
  
  Returns a hash table containing all variables accessible from the given environment, with proper shadowing (variables in child environments override those with the same name in parent environments).
  
  @codeblock{
    (define all-vars (get-all-bindings my-env))
  }
}

@defproc[(merge-environments! [target environment?] [source environment?] [shadow? boolean?]) void?]{
  Merges all bindings from source into target environment.
  
  When shadow? is #t, variables from the source environment will override those with the same name in the target. When #f, only variables not present in the target will be added.
  
  @codeblock{
    (merge-environments! target-env source-env #t)
  }
}