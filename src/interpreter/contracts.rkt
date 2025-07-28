#lang racket

#|
 @title{Agent Contracts}
 @author{Anuna Research}
 @date{2025-07-18}

 This module provides structures and functions for defining and managing
 agent contracts in LLM-MD.
|#

(require racket/contract
         racket/match
         racket/string
         "types.rkt"
         "environment.rkt"
         "../logging.rkt")

(provide (contract-out [parse-variable-contracts (-> hash? hash?)]
                       [parse-agent-contracts (-> hash? hash?)]
                       [initialize-variables-from-contracts (-> hash? environment? void?)]
                       [initialize-loop-scoped-variables (-> hash? environment? void?)]
                       [enhance-system-prompts-with-contracts (-> hash? environment? void?)]
                       [generate-contract-prompt (-> agent-contract? string?)]
                       [update-total-tokens! (-> environment? void?)]
                       [check-protocol-condition (-> hash? symbol? environment? boolean?)]))

;; @function{parse-variable-contracts}
;; @description{Parses variable contracts from TOML data}
;; @param[toml-data]{hash?} The TOML data containing contracts
;; @returns{hash?} A hash mapping variable names (symbols) to variable-contract structs
(define (parse-variable-contracts toml-data)
  (define contracts-table
    (cond
      [(hash-ref toml-data 'contracts #f)]
      [(hash-ref toml-data "contracts" #f)]
      [else (hash)]))
  (define vars-table
    (cond
      ;; Try nested structure first
      [(and (hash? contracts-table) (hash-ref contracts-table 'variables #f))]
      [(and (hash? contracts-table) (hash-ref contracts-table "variables" #f))]
      ;; Try flat key structure
      [(hash-ref toml-data 'contracts.variables #f)]
      [(hash-ref toml-data "contracts.variables" #f)]
      [else (hash)]))
  (for*/hash ([(id-sym v) (in-hash vars-table)])
    (define id (symbol->string id-sym))
    (values (string->symbol id)
            (variable-contract (string->symbol id)
                               (string->symbol (hash-ref v 'type "string"))
                               (hash-ref v 'description "")
                               (string->symbol (hash-ref v 'scope "shared"))
                               (hash-ref v 'required #f)
                               (hash-ref v 'auto? #f)
                               (hash-ref v 'init #f)
                               (hash-ref v 'schema #f)
                               (hash-ref v 'validation-ex #f)
                               (hash-ref v 'example #f)))))

;; @function{parse-agent-contracts}
;; @description{Parses agent contracts from TOML data}
;; @param[toml-data]{hash?} The TOML data containing contracts
;; @returns{hash?} A hash mapping agent names (symbols) to agent-contract structs
(define (parse-agent-contracts toml-data)
  (define contracts-table
    (cond
      [(hash-ref toml-data 'contracts #f)]
      [(hash-ref toml-data "contracts" #f)]
      [else (hash)]))
  (define agents-table
    (cond
      ;; Try nested structure first
      [(and (hash? contracts-table) (hash-ref contracts-table 'agents #f))]
      [(and (hash? contracts-table) (hash-ref contracts-table "agents" #f))]
      ;; Try flat key structure
      [(hash-ref toml-data 'contracts.agents #f)]
      [(hash-ref toml-data "contracts.agents" #f)]
      [else (hash)]))
  (for/hash ([(agent-id-sym agent-data) (in-hash agents-table)])
    (define agent-id (symbol->string agent-id-sym))
    (values (string->symbol agent-id)
            (let* ([contract-fields '(name prompt-prefix
                                           description
                                           requires
                                           provides
                                           runs-after
                                           actions
                                           constraints
                                           preconditions
                                           postconditions
                                           tools
                                           max-runtime
                                           type)]
                   [agent-config (for/hash ([(k v) (in-hash agent-data)]
                                            #:unless (member k contract-fields))
                                   (values k
                                           (if (and (eq? k 'provider) (string? v))
                                               (string->symbol v)
                                               v)))]
                   [explicit-type (hash-ref agent-data 'type #f)]
                   [inferred-type (cond
                                    [explicit-type (string->symbol explicit-type)]
                                    [(hash-has-key? agent-data 'source)
                                     (let ([source (hash-ref agent-data 'source)])
                                       (cond
                                         [(string-prefix? source "http") 'url]
                                         [(string-prefix? source "urn:") 'urn]
                                         [else 'file]))]
                                    [(hash-has-key? agent-data 'model) 'inline]
                                    [else 'default])])
              (agent-contract (string->symbol (hash-ref agent-data 'name agent-id))
                              (hash-ref agent-data 'prompt-prefix #f)
                              (hash-ref agent-data 'description "")
                              (map string->symbol (hash-ref agent-data 'requires '()))
                              (map string->symbol (hash-ref agent-data 'provides '()))
                              (map string->symbol (hash-ref agent-data 'runs-after '()))
                              (map string->symbol (hash-ref agent-data 'actions '()))
                              (hash-ref agent-data 'constraints (hash))
                              (hash-ref agent-data 'preconditions '())
                              (hash-ref agent-data 'postconditions '())
                              (hash-ref agent-data 'tools '())
                              (hash-ref agent-data 'max-runtime 30)
                              ;; Agent type and configuration
                              inferred-type
                              agent-config)))))

;; @function{initialize-variables-from-contracts}
;; @description{Initializes variables in the environment based on their contracts}
;; @param[var-contracts]{hash?} Hash of variable contracts
;; @param[env]{environment?} The environment to initialize variables in
;; @returns{void?}
(define (initialize-variables-from-contracts var-contracts env)
  (for ([(var-name contract) (in-hash var-contracts)])
    (when (eq? (variable-contract-scope contract) 'shared)
      (define init-value (variable-contract-init contract))
      (define default-value
        (if init-value
            init-value
            ;; Provide default values based on type if no init value specified
            (case (variable-contract-type contract)
              [(string) ""]
              [(number) 0]
              [(boolean) #f]
              [(object) (hash)]
              [(array) '()]
              [else #f])))
      (define-variable! (symbol->string var-name) default-value env))))

;; @function{initialize-loop-scoped-variables}
;; @description{Initializes loop-scoped variables for each iteration}
;; @param[var-contracts]{hash?} Hash of variable contracts
;; @param[iter-env]{environment?} The iteration environment
;; @returns{void?}
(define (initialize-loop-scoped-variables var-contracts iter-env)
  (for ([(var-name contract) (in-hash var-contracts)])
    (when (eq? (variable-contract-scope contract) 'loop)
      (define init-value (variable-contract-init contract))
      (define default-value
        (if init-value
            init-value
            ;; Provide default values based on type if no init value specified
            (case (variable-contract-type contract)
              [(string) ""]
              [(number) 0]
              [(boolean) #f]
              [(object) (hash)]
              [(array) '()]
              [else #f])))
      (define-variable! (symbol->string var-name) default-value iter-env))))

;; @function{enhance-system-prompts-with-contracts}
;; @description{Enhances system prompts with contract information}
;; @param[agent-contracts]{hash?} Hash of agent contracts
;; @param[env]{environment?} The environment to update
;; @returns{void?}
(define (enhance-system-prompts-with-contracts agent-contracts env)
  (for ([(agent-name contract) (in-hash agent-contracts)])
    (let* ([agent-id (symbol->string agent-name)]
           [system-msg (lookup-variable/default (string-append agent-id "_system_message") env "")]
           [enhanced-prompt (generate-contract-prompt contract)]
           [new-system-msg (string-append enhanced-prompt "\n\n" system-msg)])
      (set-variable! (string-append agent-id "_system_message") new-system-msg env))))

;; @function{generate-contract-prompt}
;; @description{Generates a contract-based prompt snippet}
;; @param[contract]{agent-contract?} The agent contract
;; @returns{string?} A formatted contract prompt
(define (generate-contract-prompt contract)
  (string-append
   (format "(CONTRACT for ~a)\n" (agent-contract-name contract))
   (format "Role: ~a\n" (agent-contract-description contract))
   (if (null? (agent-contract-requires contract))
       ""
       (format "You *MUST* read variables: ~a\n"
               (string-join (map symbol->string (agent-contract-requires contract)) ", ")))
   (if (null? (agent-contract-provides contract))
       ""
       (format "You *MUST* set variables using {{@variable = value}} syntax: ~a\n"
               (string-join (map symbol->string (agent-contract-provides contract)) ", ")))
   (let ([constraints (agent-contract-constraints contract)])
     (if (or (not constraints) (hash-empty? constraints))
         ""
         (format "Constraints: ~a\n"
                 (string-join (map (lambda (kv) (format "~a ~a" (car kv) (cdr kv)))
                                   (hash->list constraints))
                              " | "))))
   (if (null? (agent-contract-preconditions contract))
       ""
       (format "Pre-conditions: ~a\n"
               (string-join (map (lambda (p) (format "• ~a" p))
                                 (agent-contract-preconditions contract))
                            "\n")))
   (if (null? (agent-contract-postconditions contract))
       ""
       (format "Post-conditions: ~a\n"
               (string-join (map (lambda (p) (format "• ~a" p))
                                 (agent-contract-postconditions contract))
                            "\n")))
   (if (null? (agent-contract-actions contract))
       ""
       (format "Available actions: ~a\n"
               (string-join (map symbol->string (agent-contract-actions contract)) ", ")))))

;; @function{update-total-tokens!}
;; @description{Updates the total_tokens counter in the environment}
;; @param[env]{environment?} The environment to update
;; @returns{void?}
(define (update-total-tokens! env)
  (let ([current-total (lookup-variable/default "total_tokens" env 0)])
    (set-variable! "total_tokens" (+ current-total 100) env)))

;; @function{check-protocol-condition}
;; @description{Checks if a protocol condition is satisfied}
;; @param[protocols]{hash?} The protocols hash
;; @param[condition-key]{symbol?} The key of the condition to check
;; @param[env]{environment?} The environment to evaluate against
;; @returns{boolean?} Whether the condition is satisfied
(define (check-protocol-condition protocols condition-key env)
  (let ([condition (hash-ref protocols condition-key #f)])
    ;; For now, simply return false
    ;; In a real implementation, this would use an LLM to evaluate natural language conditions
    #f))

;; Tests
(module+ test
  (require rackunit
           racket/port
           racket/string
           "../parser/parser.rkt"
           "../parser/ast.rkt")

  (test-case "parse-variable-contracts parses TOML data correctly and handles defaults"
    (define sample-toml
      (hash 'contracts
            (hash 'variables
                  (hash 'test_var
                        (hash 'type
                              "string"
                              'description
                              "A test variable"
                              'scope
                              "shared"
                              'init
                              "initial value")))))

    (define contracts (parse-variable-contracts sample-toml))
    (check-true (hash? contracts))
    (check-true (hash-has-key? contracts 'test_var))
    (define test-var-contract (hash-ref contracts 'test_var))
    (check-equal? (variable-contract-name test-var-contract) 'test_var)
    (check-equal? (variable-contract-type test-var-contract) 'string)
    (check-equal? (variable-contract-scope test-var-contract) 'shared)
    (check-equal? (variable-contract-init test-var-contract) "initial value")
    ;; Check defaults
    (check-false (variable-contract-required? test-var-contract))
    (check-false (variable-contract-auto? test-var-contract))
    (check-false (variable-contract-schema test-var-contract))
    (check-false (variable-contract-validation-ex test-var-contract))
    (check-false (variable-contract-example test-var-contract)))

  (test-case "parse-agent-contracts parses TOML data correctly and handles defaults"
    (define sample-toml
      (hash 'contracts
            (hash 'agents
                  (hash 'tester
                        (hash 'name
                              "tester"
                              'description
                              "A test agent"
                              'requires
                              '("input_var")
                              'provides
                              '("output_var"))))))

    (define contracts (parse-agent-contracts sample-toml))
    (check-true (hash? contracts))
    (check-true (hash-has-key? contracts 'tester))
    (define tester-contract (hash-ref contracts 'tester))
    (check-equal? (agent-contract-name tester-contract) 'tester)
    (check-equal? (agent-contract-description tester-contract) "A test agent")
    (check-equal? (agent-contract-requires tester-contract) '(input_var))
    (check-equal? (agent-contract-provides tester-contract) '(output_var))
    ;; Check defaults
    (check-false (agent-contract-prompt-prefix tester-contract))
    (check-equal? (agent-contract-runs-after tester-contract) '())
    (check-equal? (agent-contract-actions tester-contract) '())
    (check-equal? (agent-contract-constraints tester-contract) (hash))
    (check-equal? (agent-contract-preconditions tester-contract) '())
    (check-equal? (agent-contract-postconditions tester-contract) '())
    (check-equal? (agent-contract-tools tester-contract) '())
    (check-equal? (agent-contract-max-runtime tester-contract) 30))

  (test-case "parse contracts with all optional fields"
    (define all-fields-toml
      (hash 'contracts
            (hash 'variables
                  (hash 'complex_var
                        (hash 'type
                              "object"
                              'description
                              "A complex object."
                              'scope
                              "local"
                              'required
                              #f
                              'auto?
                              #t
                              'init
                              (hash 'a 1)
                              'schema
                              "{ \"type\": \"object\" }"
                              'validation-ex
                              "Must be a valid JSON object."
                              'example
                              (hash 'a 1 'b "hello")))
                  'agents
                  (hash 'executor
                        (hash 'name
                              "executor"
                              'prompt-prefix
                              "[EXECUTOR PROMPT]"
                              'description
                              "Executes a series of actions."
                              'requires
                              '("input_data")
                              'provides
                              '("result_status")
                              'runs-after
                              '("parser")
                              'actions
                              '("execute" "log")
                              'constraints
                              (hash 'max_retries 3 'timeout 60)
                              'preconditions
                              '("Input must be sanitized.")
                              'postconditions
                              '("Result status must be 'success' or 'failure'.")
                              'tools
                              '("filesystem" "network")
                              'max-runtime
                              120)))))

    ;; Test variable contract
    (define var-contracts (parse-variable-contracts all-fields-toml))
    (check-equal? (hash-count var-contracts) 1)
    (let ([contract (hash-ref var-contracts 'complex_var)])
      (check-equal? (variable-contract-scope contract) 'local)
      (check-false (variable-contract-required? contract))
      (check-true (variable-contract-auto? contract))
      (check-equal? (variable-contract-init contract) (hash 'a 1))
      (check-equal? (variable-contract-schema contract) "{ \"type\": \"object\" }")
      (check-equal? (variable-contract-validation-ex contract) "Must be a valid JSON object.")
      (check-equal? (variable-contract-example contract) (hash 'a 1 'b "hello")))

    ;; Test agent contract
    (define agent-contracts (parse-agent-contracts all-fields-toml))
    (check-equal? (hash-count agent-contracts) 1)
    (let ([contract (hash-ref agent-contracts 'executor)])
      (check-equal? (agent-contract-prompt-prefix contract) "[EXECUTOR PROMPT]")
      (check-equal? (agent-contract-runs-after contract) '(parser))
      (check-equal? (agent-contract-actions contract) '(execute log))
      (check-equal? (agent-contract-constraints contract) (hash 'max_retries 3 'timeout 60))
      (check-equal? (agent-contract-preconditions contract) '("Input must be sanitized."))
      (check-equal? (agent-contract-postconditions contract)
                    '("Result status must be 'success' or 'failure'."))
      (check-equal? (agent-contract-tools contract) '("filesystem" "network"))
      (check-equal? (agent-contract-max-runtime contract) 120)))

  (test-case "parse full context with multiple variables and agents"
    (define full-context-toml
      (hash
       'contracts
       (hash
        'variables
        (hash
         'input_file
         (hash 'type "string" 'description "Path to the input file." 'scope "shared" 'required #t)
         'output_data
         (hash 'type "string" 'description "The processed output data." 'scope "shared" 'init "")
         'iteration_count
         (hash 'type "number" 'description "Current loop iteration." 'scope "loop" 'auto? #t 'init 0))
        'agents
        (hash 'reader
              (hash 'description "Reads data from a file." 'provides '("output_data"))
              'writer
              (hash 'description
                    "Writes data to a file."
                    'requires
                    '("output_data")
                    'runs-after
                    '("reader"))))))

    ;; Test variable contracts
    (define var-contracts (parse-variable-contracts full-context-toml))
    (check-equal? (hash-count var-contracts) 3)
    (check-true (hash-has-key? var-contracts 'input_file))
    (check-true (hash-has-key? var-contracts 'output_data))
    (let ([input-contract (hash-ref var-contracts 'input_file)])
      (check-equal? (variable-contract-type input-contract) 'string)
      (check-true (variable-contract-required? input-contract)))
    (let ([iter-contract (hash-ref var-contracts 'iteration_count)])
      (check-equal? (variable-contract-scope iter-contract) 'loop)
      (check-true (variable-contract-auto? iter-contract))
      (check-equal? (variable-contract-init iter-contract) 0))

    ;; Test agent contracts
    (define agent-contracts (parse-agent-contracts full-context-toml))
    (check-equal? (hash-count agent-contracts) 2)
    (check-true (hash-has-key? agent-contracts 'reader))
    (check-true (hash-has-key? agent-contracts 'writer))
    (let ([reader-contract (hash-ref agent-contracts 'reader)])
      (check-equal? (agent-contract-description reader-contract) "Reads data from a file.")
      (check-equal? (agent-contract-provides reader-contract) '(output_data))
      (check-equal? (agent-contract-requires reader-contract) '())) ; check default
    (let ([writer-contract (hash-ref agent-contracts 'writer)])
      (check-equal? (agent-contract-requires writer-contract) '(output_data))
      (check-equal? (agent-contract-runs-after writer-contract) '(reader))))

  (test-case "parsing with empty or missing contract tables"
    ;; Empty toml
    (define empty-toml (hash))
    (check-equal? (hash-count (parse-variable-contracts empty-toml)) 0)
    (check-equal? (hash-count (parse-agent-contracts empty-toml)) 0)

    ;; TOML with empty contracts table
    (define empty-contracts-toml (hash 'contracts (hash 'variables (hash) 'agents (hash))))
    (check-equal? (hash-count (parse-variable-contracts empty-contracts-toml)) 0)
    (check-equal? (hash-count (parse-agent-contracts empty-contracts-toml)) 0)

    ;; TOML with just variables
    (define vars-only-toml (hash 'contracts (hash 'variables (hash 'v1 (hash 'type "string")))))
    (check-equal? (hash-count (parse-variable-contracts vars-only-toml)) 1)
    (check-equal? (hash-count (parse-agent-contracts vars-only-toml)) 0)

    ;; TOML with just agents
    (define agents-only-toml
      (hash 'contracts (hash 'agents (hash 'a1 (hash 'description "agent 1")))))
    (check-equal? (hash-count (parse-variable-contracts agents-only-toml)) 0)
    (check-equal? (hash-count (parse-agent-contracts agents-only-toml)) 1))

  (test-case "Integration test with parser for full context message"
    (define full-context-string
      #<<EOF
### context >>>
[contracts.variables]
input_file = { type = "string", description = "Path to the input file.", scope = "shared", required = true }
output_data = { type = "string", description = "The processed output data.", scope = "shared", init = "" }

[contracts.agents.reader]
description = "Reads data from a file."
provides = ["output_data"]

[contracts.agents.writer]
description = "Writes data to a file."
requires = ["output_data"]
runs-after = ["reader"]

EOF
      )
    ;; 1. Parse the string into an AST
    (define-values (ast start end) (parse-llm-md (open-input-string full-context-string)))
    (check-true (llm-md-file? ast))
    (check-equal? (length (llm-md-file-messages ast)) 1)

    ;; 2. Extract the toml-data hash from the context message
    (define context-msg (first (llm-md-file-messages ast)))
    (check-true (context-message? context-msg))
    (define toml-data (context-message-toml-data context-msg))
    (check-true (hash? toml-data))

    ;; 3. Test variable contract parsing
    (define var-contracts (parse-variable-contracts toml-data))
    (check-equal? (hash-count var-contracts) 2)
    (let ([input-contract (hash-ref var-contracts 'input_file)])
      (check-equal? (variable-contract-type input-contract) 'string)
      (check-true (variable-contract-required? input-contract))
      (check-equal? (variable-contract-scope input-contract) 'shared))
    (let ([output-contract (hash-ref var-contracts 'output_data)])
      (check-equal? (variable-contract-init output-contract) ""))

    ;; 4. Test agent contract parsing
    (define agent-contracts (parse-agent-contracts toml-data))
    (check-equal? (hash-count agent-contracts) 2)
    (let ([reader-contract (hash-ref agent-contracts 'reader)])
      (check-equal? (agent-contract-provides reader-contract) '(output_data)))
    (let ([writer-contract (hash-ref agent-contracts 'writer)])
      (check-equal? (agent-contract-requires writer-contract) '(output_data))
      (check-equal? (agent-contract-runs-after writer-contract) '(reader)))))
