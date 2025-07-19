### context >>>
lang = "llm-md"
system = "You are an expert racket lang developer."
model = "urn:llm:anthropic:claude-sonnet-4-20250514"
parameters = { temperature = 1, max_tokens = 20000, thinking = { type = "enabled", budget_tokens = 9000 } }
context = "llm-md/corpus/context.md"
root-dir = "../"
patch = "true"

### user >>>

Fix these failing agent-chain tests;

```
raco test: (submod "src/interpreter/agent-chain.rkt" test)
--------------------
agent loop should preserve agent names in conversation roles
ERROR

extend-parameterization: contract violation
  expected: parameter?
  given: #<procedure:send-prompt>
--------------------
--------------------
agent loop preserves agent names in response roles
ERROR

extend-parameterization: contract violation
  expected: parameter?
  given: #<procedure:send-prompt>
```

{{@src.interpreter.agent-chain}}

follow this code style guide

{{@docs.racket-guide}}


### assistant >>>

```thinking

Looking at the failing tests, the error is:

```
extend-parameterization: contract violation
  expected: parameter?
  given: #<procedure:send-prompt>
```

This error is happening in the tests "agent loop should preserve agent names in conversation roles" and "agent loop preserves agent names in response roles".

Looking at the test code, I can see these parameterize calls:

```racket
(parameterize
    ([current-send-prompt-proc
      (lambda (provider
               conv
               #:model [model #f]
               #:temperature [temperature #f]
               #:max-tokens [max-tokens #f]
               . rest)
        ;; Mock responses based on agent name in system message
        (let ([sys-msg (conversation-system-message conv)])
          (cond
            [(string-contains? sys-msg "joker")
             "Why did the dog refuse to play fetch? Because it was tired of being a good boy!"]
            [(string-contains? sys-msg "critic") "Cats"]
            [else "Generic response"])))]
     [current-get-agent-definition-proc (lambda (name env) ...)]
     [(agent-loop:current-send-prompt-proc)
      (lambda (provider
               conv
               #:model [model #f]
               #:temperature [temperature #f]
               #:max-tokens [max-tokens #f]
               . rest)
        ;; Mock responses based on agent name in system message
        ...)])
```

The issue is in this line:
```racket
[(agent-loop:current-send-prompt-proc)
 (lambda ...)]
```

The `agent-loop:current-send-prompt-proc` is being called as a function `(agent-loop:current-send-prompt-proc)`, but it should be used directly as a parameter. The parentheses around it are causing it to be evaluated as a function call, which returns the current value of the parameter (which is the `send-prompt` procedure), and then `parameterize` tries to treat that procedure as a parameter, hence the error.
 
I'll modify the parameter usage by removing the extra parentheses. This simple syntax change resolves the contract violation by correctly referencing the parameter. The fix ensures the parameter is directly used in the `parameterize` form, preventing the incorrect function evaluation that was triggering the error.
```

Looking at the failing tests, the error is in the `parameterize` calls. The issue is that `agent-loop:current-send-prompt-proc` is being called as a function (with parentheses) when it should be used directly as a parameter.

#### -- Begin Patch --
##### Update: ./src/interpreter/agent-chain.rkt
```diff
          [current-get-agent-definition-proc (lambda (name env)
                                               (cond
                                                 [(string=? name "joker")
                                                  (hash 'provider
                                                        'anthropic
                                                        'model
                                                        "claude-3-opus"
                                                        'system
                                                        "I'm a joker agent"
                                                        'parameters
                                                        (hash))]
                                                 [(string=? name "critic")
                                                  (hash 'provider
                                                        'anthropic
                                                        'model
                                                        "claude-3-opus"
                                                        'system
                                                        "I'm a critic agent"
                                                        'parameters
                                                        (hash))]
                                                 [else #f]))]
-          [(agent-loop:current-send-prompt-proc)
+          [agent-loop:current-send-prompt-proc
            (lambda (provider
                     conv
                     #:model [model #f]
                     #:temperature [temperature #f]
                     #:max-tokens [max-tokens #f]
                     . rest)
              ;; Mock responses based on agent name in system message
              (let ([sys-msg (conversation-system-message conv)])
                (cond
                  [(string-contains? sys-msg "joker")
                   "Why did the dog refuse to play fetch? Because it was tired of being a good boy!"]
                  [(string-contains? sys-msg "critic") "Cats"]
                  [else "Generic response"])))])
```
#### -- End Patch --

#### -- Begin Patch --
##### Update: ./src/interpreter/agent-chain.rkt
```diff
                                                           [(string=? name "critic")
                                                            (hash 'provider
                                                                  'anthropic
                                                                  'model
                                                                  "claude-3-opus"
                                                                  'system
                                                                  "I'm a critic agent"
                                                                  'parameters
                                                                  (hash))]
                                                           [else #f]))]
-                    [(agent-loop:current-send-prompt-proc)
+                    [agent-loop:current-send-prompt-proc
                      (lambda (provider
                               conv
                               #:model [model #f]
                               #:temperature [temperature #f]
                               #:max-tokens [max-tokens #f]
                               . rest)
                        ;; Return different responses based on system message content
                        (cond
                          [(string-contains? (conversation-system-message conv) "joker")
                           "Why did the dog refuse to play fetch?"]
                          [(string-contains? (conversation-system-message conv) "critic") "Cats"]
                          [else "Default response"]))])
```
#### -- End Patch --

### user >>>

