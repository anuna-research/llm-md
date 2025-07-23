#lang racket

#|
 @title{Debug File Agent Loop Test}
 @author{Anuna Research}
 @date{2025-01-23}

 Test with actual file-based agents to see the resolution
|#

(require rackunit
         "../src/interpreter/environment.rkt"
         (prefix-in loop: "../src/interpreter/agent-loop.rkt")
         "../src/interpreter/agent-definitions.rkt"
         "../src/interpreter/evaluation.rkt"
         "../src/llms/api.rkt"
         "../src/parser/ast.rkt"
         racket/path)

;; Track all function calls
(define call-log '())

;; Mock send-prompt function
(define (mock-send-prompt provider conversation #:model [model #f] . other-args)
  (define call-info (list 'send-prompt provider model))
  (set! call-log (cons call-info call-log))
  (printf "MOCK SEND-PROMPT CALLED: provider=~a model=~a~n" provider model)
  "Mock response")

(define (clear-call-log!)
  (set! call-log '()))

(module+ test
  (test-case "Debug file-based agent loop"
    (clear-call-log!)

    ;; Set up environment with evaluator
    (define test-env (make-environment #f))
    (define-variable! "llm-provider" "anthropic" test-env) ; Parent uses Anthropic
    (define-variable! "llm-model" "claude-3-opus-20240229" test-env)
    (define-variable! "var-contracts" (hash) test-env)
    (define-variable! "agent-contracts" (hash) test-env)
    (define-variable! "protocols" (hash "max-iterations" 1) test-env)
    (define-variable! "context_toml" (hash) test-env)

    ;; Use absolute paths to agent files
    (define openai-path "/Users/anuna-01/Code/llm-md/tests/agents/test-agent-openai.md")
    (define anthropic-path "/Users/anuna-01/Code/llm-md/tests/agents/test-agent-anthropic.md")

    (printf "OpenAI agent path: ~a~n" openai-path)
    (printf "Anthropic agent path: ~a~n" anthropic-path)
    (printf "OpenAI file exists: ~a~n" (file-exists? openai-path))
    (printf "Anthropic file exists: ~a~n" (file-exists? anthropic-path))

    ;; Create agents using file paths
    (define agent1 (agent-element (node-reference (agent-id openai-path)) #f #f))
    (define agent2 (agent-element (node-reference (agent-id anthropic-path)) #f #f))

    (define loop-chain (agent-loop-chain agent1 (list agent2) (hash 'loop-budget 1)))

    (printf "Starting file-based agent loop test...~n")

    ;; Set up evaluator parameter
    (parameterize ([current-evaluator-proc evaluate-llm-md]
                   [loop:current-send-prompt-proc mock-send-prompt])

      ;; Mock exec-agent-element (should not be called if configs resolve properly)
      (define (debug-exec-agent-element element input env)
        (printf "FALLBACK: exec-agent-element called (config resolution failed)~n")
        (make-conversation (list (hash 'role "user" 'content (format "~a" input))
                                 (hash 'role "assistant" 'content "fallback response"))
                           ""))

      (define result
        (loop:execute-agent-loop loop-chain "Test input" test-env debug-exec-agent-element))

      (printf "Loop completed. Call log: ~a~n" (reverse call-log))

      (define send-calls (filter (lambda (call) (eq? (first call) 'send-prompt)) call-log))
      (printf "Send calls: ~a~n" send-calls)

      ;; Check if we got different providers
      (when (>= (length send-calls) 2)
        (define first-provider (second (first send-calls)))
        (define second-provider (second (second send-calls)))
        (printf "First provider: ~a, Second provider: ~a~n" first-provider second-provider)
        (printf "Providers are different: ~a~n" (not (equal? first-provider second-provider)))))))
