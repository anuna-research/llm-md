#lang racket

#|
 @title{Agent Contracts}
 @author{Anuna Research}
 @date{2023}

 This module provides structures and functions for defining and managing
 agent contracts in LLM-MD.
|#

(require racket/contract
         racket/match
         racket/string
         "types.rkt"
         "environment.rkt"
         "../logging.rkt")

(provide (contract-out [variable-contract? (-> any/c boolean?)]
                       [agent-contract? (-> any/c boolean?)]
                       [parse-variable-contracts (-> hash? hash?)]
                       [parse-agent-contracts (-> hash? hash?)]
                       [initialize-variables-from-contracts (-> hash? environment? void?)]
                       [initialize-loop-scoped-variables (-> hash? environment? void?)]
                       [enhance-system-prompts-with-contracts (-> hash? environment? void?)]
                       [generate-contract-prompt (-> agent-contract? string?)]
                       [update-total-tokens! (-> environment? void?)]
                       [check-protocol-condition (-> hash? symbol? environment? boolean?)]))

;; Variable contract
(struct variable-contract
        (name ; symbol
         type ; 'string, 'number, 'object, 'array, 'boolean
         description ; string
         scope ; 'shared, 'loop, 'local
         required? ; boolean
         auto? ; boolean - auto_managed flag
         init ; any/c or #f
         schema ; json-schema? or #f
         validation-ex ; string or #f
         example) ; any/c
  #:transparent)

;; Agent contract
(struct agent-contract
        (name ; symbol
         prompt-prefix ; string or #f
         description ; string
         requires ; (listof symbol)
         provides ; (listof symbol)
         runs-after ; (listof symbol)
         actions ; (listof symbol)
         constraints ; hash
         preconditions ; (listof string)
         postconditions ; (listof string)
         tools ; (listof string)
         max-runtime) ; number
  #:transparent)

;; @function{parse-variable-contracts}
;; @description{Parses variable contracts from TOML data}
;; @param[toml-data]{hash?} The TOML data containing contracts
;; @returns{hash?} A hash mapping variable names (symbols) to variable-contract structs
(define (parse-variable-contracts toml-data)
  (define vars-table (hash-ref toml-data "contracts.variables" (hash)))
  (for*/hash ([id (in-hash-keys vars-table)])
    (define v (hash-ref vars-table id))
    (values (string->symbol id)
            (variable-contract (string->symbol id)
                               (string->symbol (hash-ref v "type" "string"))
                               (hash-ref v "description" "")
                               (string->symbol (hash-ref v "scope" "shared"))
                               (hash-ref v "required" #f)
                               (hash-ref v "auto?" #f)
                               (hash-ref v "init" #f)
                               (hash-ref v "schema" #f)
                               (hash-ref v "validation-ex" #f)
                               (hash-ref v "example" #f)))))

;; @function{parse-agent-contracts}
;; @description{Parses agent contracts from TOML data}
;; @param[toml-data]{hash?} The TOML data containing contracts
;; @returns{hash?} A hash mapping agent names (symbols) to agent-contract structs
(define (parse-agent-contracts toml-data)
  (define agent-tables
    (filter-map (lambda (key)
                  (and (string? key)
                       (string-prefix? key "contracts.agents.")
                       (cons (substring key 17) (hash-ref toml-data key))))
                (hash-keys toml-data)))

  (for/hash ([agent-entry (in-list agent-tables)])
    (define agent-id (car agent-entry))
    (define agent-data (cdr agent-entry))
    (values (string->symbol agent-id)
            (agent-contract (string->symbol (hash-ref agent-data "name" agent-id))
                            (hash-ref agent-data "prompt-prefix" #f)
                            (hash-ref agent-data "description" "")
                            (map string->symbol (hash-ref agent-data "requires" '()))
                            (map string->symbol (hash-ref agent-data "provides" '()))
                            (map string->symbol (hash-ref agent-data "runs-after" '()))
                            (map string->symbol (hash-ref agent-data "actions" '()))
                            (hash-ref agent-data "constraints" (hash))
                            (hash-ref agent-data "preconditions" '())
                            (hash-ref agent-data "postconditions" '())
                            (hash-ref agent-data "tools" '())
                            (hash-ref agent-data "max-runtime" 30)))))

;; @function{initialize-variables-from-contracts}
;; @description{Initializes variables in the environment based on their contracts}
;; @param[var-contracts]{hash?} Hash of variable contracts
;; @param[env]{environment?} The environment to initialize variables in
;; @returns{void?}
(define (initialize-variables-from-contracts var-contracts env)
  (for ([(var-name contract) (in-hash var-contracts)])
    (when (eq? (variable-contract-scope contract) 'shared)
      (define init-value (variable-contract-init contract))
      (when init-value
        (define-variable! (symbol->string var-name) init-value env)))))

;; @function{initialize-loop-scoped-variables}
;; @description{Initializes loop-scoped variables for each iteration}
;; @param[var-contracts]{hash?} Hash of variable contracts
;; @param[iter-env]{environment?} The iteration environment
;; @returns{void?}
(define (initialize-loop-scoped-variables var-contracts iter-env)
  (for ([(var-name contract) (in-hash var-contracts)])
    (when (eq? (variable-contract-scope contract) 'loop)
      (define init-value (variable-contract-init contract))
      (when init-value
        (define-variable! (symbol->string var-name) init-value iter-env)))))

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
       (format "You *MAY* set variables: ~a\n"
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
  (require rackunit)

  (test-case "parse-variable-contracts parses TOML data correctly"
    (define sample-toml
      (hash "contracts.variables"
            (hash "test_var"
                  (hash "type"
                        "string"
                        "description"
                        "A test variable"
                        "scope"
                        "shared"
                        "init"
                        "initial value"))))

    (define contracts (parse-variable-contracts sample-toml))
    (check-true (hash? contracts))
    (check-true (hash-has-key? contracts 'test_var))
    (define test-var-contract (hash-ref contracts 'test_var))
    (check-equal? (variable-contract-name test-var-contract) 'test_var)
    (check-equal? (variable-contract-type test-var-contract) 'string)
    (check-equal? (variable-contract-scope test-var-contract) 'shared)
    (check-equal? (variable-contract-init test-var-contract) "initial value"))

  (test-case "parse-agent-contracts parses TOML data correctly"
    (define sample-toml
      (hash "contracts.agents.tester"
            (hash "name"
                  "tester"
                  "description"
                  "A test agent"
                  "requires"
                  '("input_var")
                  "provides"
                  '("output_var"))))

    (define contracts (parse-agent-contracts sample-toml))
    (check-true (hash? contracts))
    (check-true (hash-has-key? contracts 'tester))
    (define tester-contract (hash-ref contracts 'tester))
    (check-equal? (agent-contract-name tester-contract) 'tester)
    (check-equal? (agent-contract-description tester-contract) "A test agent")
    (check-equal? (agent-contract-requires tester-contract) '(input_var))
    (check-equal? (agent-contract-provides tester-contract) '(output_var))))
