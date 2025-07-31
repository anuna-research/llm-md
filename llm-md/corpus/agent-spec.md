 ====================================================================
A.  Semantics in plain English
--------------------------------------------------------------------
1.  Syntax  
    head-agent !>> tail-chain

2.  Meaning  
   • head-agent is executed once.  
   • The value it returns must be one of  
       – continue   →  run tail-chain once and then
                       re-run head-agent (new iteration).  
       – break / return / eof   →  loop terminates and the
                       whole  !>>  form yields that value.  
   • The loop stops automatically when either  
       – an explicit @break / @return is emitted by head-agent, or  
       – the loop-budget / iteration-budget is exhausted.

3.  Scopes automatically created each iteration  
   • “agent state”     – already exists per agent.  
   • “loop state”      – created once when the loop starts,
                         visible to ALL agents in the loop.  
   • “iteration state” – fresh child environment of loop state,
                         discarded after every iteration.

4.  Reserved command  act!{ <llm-md-command> }  
   May appear in any agent in the loop.  
   It is parsed as a normal llm-md command but is executed in the
   “iteration state”.

====================================================================
B.  Changes to the grammar / parser
--------------------------------------------------------------------
1. Lexer (src/parser/lexer.rkt)
   Add one syntax token just after the SEQUENTIAL-FLOW rule:

      (LOOP-START   "!>>")

2. AST (src/parser/ast.rkt)
   a. Add a new operation-constructor:

      (struct loop-op () #:extra-constructor-name make-loop-op)

   b. Extend agent-element so that operation may now also be loop-op?

      (struct agent-element (agent operation label)
        #:extra-constructor-name make-agent-element)
      ;; operation : (or/c operation? loop-op? #f)

3. Parser (src/parser/parser.rkt)
   a. Insert precedence rule (between FAN-IN and SEQUENTIAL-FLOW):

        %right LOOP-START

   b. Add production to recognise the new operator:

        agent_chain
          : agent_chain LOOP-START agent_elements
              { (make-agent-chain
                 (append (agent-chain-elements $1)
                         (list
                          (make-agent-element
                            (agent-elements->agent $3)   ; helper
                            (make-loop-op)
                            #f)))) }

   c. Because !>> is right-associative, no further changes are needed
      to nested chains like “A !>> B !>> C”.

====================================================================
C.  Interpreter support
--------------------------------------------------------------------
File src/interpreter/agents.rkt

1. Add a dispatcher entry

    (define (interpret-operation op env)
      (cond [(loop-op? op)      'loop]
            ... existing cases ...))

2. Core loop runner

    (define (run-agent-loop head tail-env shared-loop-env budget)
      (for/fold ([r #f] [n 0]) ([i (in-range budget)])
        (define iter-env (make-environment shared-loop-env))
        (define head-val (interpret-agent head iter-env))
        (cond [(or (eq? head-val 'break) (eq? head-val 'return))
               (values head-val (+ n 1))]
              [else
               (interpret-agent-chain tail-env iter-env)
               (values head-val (+ n 1))])))

3. Integrate into interpret-agent-chain

    (define (interpret-agent-chain chain env)
      (match (agent-chain-elements chain)
        [(list head (cons op tail) ...)
         (match (interpret-operation op env)
           ['loop
            (define loop-budget
              (lookup-variable/default "loop_budget" env 100))
            (define shared-env (make-environment env))
            (run-agent-loop head tail shared-env loop-budget)]
           ... existing flow kinds ...)]
        ...))

   • Any variable placed by the user in the head-agent’s context
     named “loop_budget” (or “iteration_budget”) overrides defaults.

====================================================================
D.  act! command
--------------------------------------------------------------------
1. Lexer  
   Treat “act!” as TEXT followed immediately by COMMAND-START.
   No new token is required.

2. Parser  
   When the token sequence TEXT("act!") COMMAND-START … COMMAND-END
   is seen inside content, produce (make-llm-md-command #t …) exactly
   like “{{!! … }}” – the force-flag is implicitly true for act!.

3. Interpreter/commands.rkt

   (define (interpret-command cmd force? env)
     (cond [(and (string? cmd) (equal? cmd "act!"))
            (λ (inner-cmd) (interpret-command inner-cmd #t env))]
           ...))

====================================================================
E.  Environment helpers
--------------------------------------------------------------------
src/environment.rkt

(make-loop-environment parent)
   ⇒ (make-environment parent) but attach metadata
      'type 'loop and a fresh UUID.

(make-iteration-environment loop-env)
   ⇒ (make-environment loop-env) with metadata 'type 'iteration.

Both are just thin wrappers that call make-environment plus
 (hash-set! (environment-bindings new-env) '__scope type-symbol)

====================================================================
F.  Example end-to-end
--------------------------------------------------------------------
### agents >>>
think:
  "Plan what to do next.  
   write {{@continue}} when you need another cycle,  
   or {{@break}} when finished."

observe:
  "{{act! {{patch somefile.txt \"...\"}} }}"
  "{{act! {{revert somefile.txt}} }}"

decide:
  "Based on observation decide next action."

act:
  "{{ @return 'done }}"

user >>> think !>> observe >>> decide >>> act
====================================================================
G.  Tests
--------------------------------------------------------------------
1. parser-tests.rkt  
   • "(a !>> b >>> c)" produces a chain whose 2nd element’s operation
     is loop-op?.

2. interpreter-tests.rkt  
   • Provide mock agents that push a counter; check that loop halts when
     counter == budget.  
   • Verify iteration-scoped variable disappears after each pass.

====================================================================
H.  Backwards compatibility
--------------------------------------------------------------------
• No existing syntax is shadowed ( !>> was previously illegal).  
• Existing chains continue to work unchanged.  
• act! is only recognised when followed by “{{”.

====================================================================
I.  Work estimate
--------------------------------------------------------------------
Lexer/Parser/Ast             ≈ 1 h  
Interpreter core loop        ≈ 2 h  
Environment helpers          ≈ 0.5 h  
act! command                 ≈ 0.5 h  
Unit tests / docs            ≈ 1 h  
——————————————————————————————  
TOTAL                        ≈ 5 h

Once these steps are merged you can immediately script iterative
multi-agent behaviours with bounded cost and explicit side-effects.
