#lang racket

;; @title LLM-MD Library
;; @description Parser and evaluator for LLM-MD files as a reusable library
;; @author Anuna Research
;; @version 0.1.0-alpha.51

(require "src/cli.rkt"
         racket/contract
         (only-in "src/llms/api.rkt"
                  conversation?
                  conversation-messages
                  current-cost-metadata
                  cumulative-session-cost)
         (only-in "src/parser/parser.rkt" parse-llm-md exn:fail:llm-md exn:fail:llm-md?)
         "src/parser/ast.rkt" ;; Import all AST definitions
         (only-in "src/interpreter/evaluation.rkt" evaluate-llm-md conversation->json)
         (only-in "src/interpreter/environment.rkt" make-environment)
         (only-in "src/interpreter/types.rkt" environment?))

;; High-level API: File-based operations
(provide (contract-out
          ;; @function parse-and-print-llm-md
          ;; @description Parses an LLM-MD file and pretty-prints its AST
          ;; @param file-path [path-string?] Path to the LLM-MD file to parse
          [parse-and-print-llm-md (-> path-string? void?)]
          ;; @function process-llm-md-ast
          ;; @description Process an LLM-MD AST by evaluating and generating a response
          ;; @param ast [llm-md-file?] The parsed LLM-MD AST
          ;; @param provider [symbol?] LLM provider to use (default: 'anthropic)
          ;; @param model [(or/c #f string?)] Model to use (defaults to provider's default)
          ;; @param splice-content [(or/c #f string?)] Content to splice into {{@input}} tags
          ;; @param last-messages [(or/c #f string?)] Count of last messages to send to agent
          ;; @return [values conversation? conversation? environment?] Original conversation, updated conversation, and environment
          [process-llm-md-ast
           (->* (llm-md-file?)
                (symbol? (or/c #f string?)
                         #:splice-content (or/c #f string?)
                         #:last-messages (or/c #f exact-nonnegative-integer?)
                         #:show-cost boolean?)
                (values conversation? conversation? environment?))]
          ;; @function process-llm-md
          ;; @description Process an LLM-MD file by parsing, evaluating, and optionally saving the results
          ;; @param file-path [path-string?] Path to the input LLM-MD file
          ;; @param output-path [(or/c #f path-string?)] Optional path for JSON output file
          ;; @param append-to-input? [boolean?] Whether to append assistant response to input file
          ;; @param provider [symbol?] LLM provider to use (default: 'anthropic)
          ;; @param model [(or/c #f string?)] Model to use (defaults to provider's default)
          ;; @param splice-content [(or/c #f string?)] Optional content to splice into {{@input}} tags
          ;; @param last-messages [(or/c #f string?)] Count of last messages to send to agent
          [process-llm-md
           (->* (path-string?)
                ((or/c #f path-string?) boolean?
                                        symbol?
                                        (or/c #f string?)
                                        #:splice-content (or/c #f string?)
                                        #:last-messages (or/c #f exact-nonnegative-integer?))
                void?)]
          ;; @function format-assistant-response
          ;; @description Formats assistant messages from a conversation for appending to files
          ;; @param conv [conversation?] The conversation containing messages
          ;; @return [string?] Formatted assistant messages in LLM-MD format
          [format-assistant-response (-> conversation? string?)]
          ;; @function format-new-assistant-responses
          ;; @description Formats only NEW assistant messages from a conversation for appending to files
          ;; @param original-conv [conversation?] The original conversation before LLM call
          ;; @param updated-conv [conversation?] The conversation after LLM call
          ;; @param show-cost? [boolean?] Whether to include cost metadata
          ;; @return [string?] Formatted NEW assistant messages in LLM-MD format
          [format-new-assistant-responses (->* (conversation? conversation?) (boolean?) string?)]
          ;; @function validate-llm-md
          ;; @description Validates the syntax of an LLM-MD file without executing it
          ;; @param file-path [path-string?] Path to the LLM-MD file to validate
          ;; @return [boolean?] #t if syntax is valid, #f otherwise
          [validate-llm-md (-> path-string? boolean?)]))

;; Low-level API: Working with AST and environment
(provide (contract-out
          ;; @function parse-llm-md
          ;; @description Parses an LLM-MD file from an input port
          ;; @param input [input-port?] Input port to read from
          ;; @return [values llm-md-file? exact-nonnegative-integer? exact-nonnegative-integer?]
          ;;         The parsed AST, start position, and end position
          [parse-llm-md
           (-> input-port?
               (values llm-md-file? exact-nonnegative-integer? exact-nonnegative-integer?))]
          ;; @function evaluate-llm-md
          ;; @description Evaluates a parsed LLM-MD AST in the provided environment
          ;; @param ast [llm-md-file?] A parsed LLM-MD file AST
          ;; @param env [environment?] The interpreter environment
          ;; @param input-content [(or/c string? #f)] Optional content to replace {{@input}} tags
          ;; @return [conversation?] The resulting conversation
          [evaluate-llm-md
           (->* (llm-md-file? environment?)
                (#:input-content (or/c string? #f))
                (values conversation? environment?))]
          ;; @function conversation->json
          ;; @description Converts a conversation to a JSON string
          ;; @param conv [conversation?] The conversation to convert
          ;; @return [string?] JSON representation of the conversation
          [conversation->json (-> conversation? string?)]
          ;; @function make-environment
          ;; @description Creates a new environment with an optional parent
          ;; @param parent [(or/c environment? #f)] Optional parent environment
          ;; @return [environment?] A new environment instance
          [make-environment (->* () ((or/c environment? #f)) environment?)]))

;; Cost metadata API
(provide (contract-out
          ;; @function current-cost-metadata
          ;; @description Parameter holding cost metadata for the current LLM request
          ;; @return [(parameter/c (or/c #f hash?))] Parameter containing cost data hash or #f
          [current-cost-metadata (parameter/c (or/c #f hash?))]
          ;; @function cumulative-session-cost
          ;; @description Parameter tracking cumulative cost across all requests in session
          ;; @return [(parameter/c number?)] Parameter containing total session cost in USD
          [cumulative-session-cost (parameter/c number?)]))

;; Type predicates and exceptions
;; @type conversation?
;; @description Predicate for conversation structs
(provide conversation?

         ;; @type llm-md-file?
         ;; @description Predicate for LLM-MD file AST structs
         llm-md-file?

         ;; @type exn:fail:llm-md
         ;; @description Exception type for LLM-MD parsing errors
         exn:fail:llm-md

         ;; @function exn:fail:llm-md?
         ;; @description Predicate for LLM-MD parsing exceptions
         exn:fail:llm-md?)

;; Optional: Add conversation message access
;; @function conversation-messages
;; @description Gets the messages from a conversation
;; @param conv [conversation?] The conversation
;; @return [(listof hash?)] List of message hashes
(provide conversation-messages)

;; AST Structures from parser/ast.rkt
;; @section AST Structs
;; @description Core Abstract Syntax Tree structures for LLM-MD language

;; Base structures
(provide (struct-out llm-md-file)
         (struct-out message))

;; Message types
(provide (struct-out agent-message)
         (struct-out context-message))

;; Agent chain structures
(provide (struct-out agent-chain)
         (struct-out agent-element)
         (struct-out agent)
         (struct-out terminator)
         (struct-out agent-id)
         (struct-out operation)
         (struct-out fan-out-chain)
         (struct-out fan-in-chain)
         (struct-out sequential-chain))

;; Message content
(provide (struct-out text-content)
         (struct-out string-text)
         (struct-out link)
         (struct-out image)
         (struct-out llm-md-command)
         (struct-out shell-command)
         (struct-out variable-operation)
         (struct-out pending-response)
         (struct-out comment)
         (struct-out escaped-text)
         (struct-out newline-content))

;; Node references and control structures
(provide (struct-out agent-label)
         (struct-out node-reference)
         (struct-out variable)
         (struct-out assignment)
         (struct-out return-statement)
         (struct-out break-statement)
         (struct-out continue-statement)
         (struct-out input-statement))

;; Helper predicates
(provide message-content-item?
         agent-type?
         command-content?
         expression?
         valid-toml-data?)
