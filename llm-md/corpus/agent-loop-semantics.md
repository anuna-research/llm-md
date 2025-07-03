───────────────────────────────────────────────────────────
Semantics of the loop-operator  !>>  and the built-in agent  eval! 
────────────────────────────────────────────────────────────

A.  Informal intuition
----------------------
•  !>>   introduces a *bounded while-loop* inside an agent chain.  
•  eval! is a special agent that *runs* every deferred command that
   earlier agents in the same iteration wrapped in  {{ eval! … }}.

B.  Precise operational semantics
---------------------------------
Given an execution environment 𝔈 and an *agent chain*

        HEAD  !>>  TAIL

1.  Initialisation  
    – A fresh **loop environment** L is created; parent = 𝔈.  
    – Variable  loop_budget  in L (default 100) limits iterations.  
    – For each iteration k, a fresh **iteration environment** Ik is
      created; parent = L.

2.  One iteration  
    i.   HEAD is executed in Ik → value vₖ.  
    ii.  If vₖ ∈ { 'break, 'return, eof } the loop terminates and
         that value becomes the result of the whole !>> form.  
    iii. Otherwise TAIL is executed (left-to-right) in the *same*
         Ik, after which the next iteration begins with HEAD in
         Ik+1.  
    iv.  If k reaches loop_budget the loop terminates and returns
         'budget-exhausted.

3.  Interaction with other operations  
    The operator is **right-associative** and has higher precedence
    than >>= , >>> , =>>.  
    Example:       a !>> b >>> c     means  (a !>> b) >>> c

C.  Grammar additions (excerpt)
-------------------------------
6.2.4 User and Agent Messages

    >operation< ::=  >>=            (Fan-Out)
                 |   >>>            (Sequential-Flow)
                 |   =>>            (Fan-In)
                 |   !>>            (Loop)          ;; NEW  (right-assoc)

6.2.8 Commands

    >llm-md-command< ::=  {{ [>force-modifier<] >command-content< }}
                       |  {{ eval!  >command-content< }}

D.  The eval! mechanics
-----------------------
1.  **Deferred command creation**  
    Whenever the interpreter meets content of the form

        {{ eval!  CMD }}

    inside an agent that is executing within an iteration environment
    Ik, it does *not* execute CMD immediately.  
    Instead Ik’s list variable  __eval_queue  is updated:

        __eval_queue := (__eval_queue ++ (CMD , SRC))

    where SRC is the id of the emitting agent.

2.  **Built-in agent “eval!”**  
    When the scheduler reaches an agent whose *identifier literal* is
    "eval!" the following happens:

    a.  Read and clear Ik.__eval_queue   (empty list → no-op).  
    b.  Execute each queued CMD *sequentially* with the “force” flag
        set (identical to {{!! CMD}}).  
    c.  Collect each returned value or exception and return the list
        `(values*)` as eval!’s own result.

    All commands are executed **inside Ik**, so variables they bind or
    mutate are visible to subsequent agents in the same iteration but
    disappear when Ik is discarded.

3.  **Error propagation**  
    – An exception raised by any CMD aborts the current iteration and
      bubbles up; the loop is *not* resumed.  
    – If loop_budget > 1 the entire !>> construct may be retried by
      surrounding control flow (user’s responsibility).

E.  Reserved identifiers & keywords
-----------------------------------
•  !>>          New binary loop operator in agent chains.  
•  eval!        (a) keyword that starts a deferred command when used
                   inside {{ … }} blocks;  
                (b) reserved agent name that materialises the queue.  

F.  Example end-to-end
----------------------
```
### agents >>>
think:
  "Analyse todos."
  {{ eval! {patch README.md "Updated intro"} }}
  {{ eval! {set-variable! "done" #t} }}
  {{ @continue }}     ;; ask for another loop pass

observe:
  "…gathers context…"

decide:
  "If work complete {{ @break }} else {{ @continue }}"

eval!:                          ;; built-in queue runner
  ;; (no body required)

user >>> think !>> observe >>> decide >>> eval!
```
•  Each iteration:  
  – think produces a few deferred actions then requests “continue”.  
  – observe and decide run.  
  – eval! executes the queued patch / variable mutation.  
•  When decide eventually returns "break" the !>> loop ends.

G.  Backwards compatibility
---------------------------
Files without !>> or {{ eval! … }} are parsed and executed exactly as
before.  The new tokens are unambiguous and do not clash with existing
syntax.
