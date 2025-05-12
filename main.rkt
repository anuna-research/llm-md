#lang racket

;; @title LLM-MD Library
;; @description Parser and evaluator for LLM-MD files as a reusable library
;; @author Anuna Research
;; @version 0.1.0-alpha.45

(require "cli.rkt"
         racket/contract
         (only-in "src/llms/api.rkt" conversation? conversation-messages)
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
          ;; @return [conversation?] The updated conversation with the response
          [process-llm-md-ast
           (->* (llm-md-file?)
                (symbol? (or/c #f string?) #:splice-content (or/c #f string?))
                conversation?)]
          ;; @function process-llm-md
          ;; @description Process an LLM-MD file by parsing, evaluating, and optionally saving the results
          ;; @param file-path [path-string?] Path to the input LLM-MD file
          ;; @param output-path [(or/c #f path-string?)] Optional path for JSON output file
          ;; @param append-to-input? [boolean?] Whether to append assistant response to input file
          ;; @param provider [symbol?] LLM provider to use (default: 'anthropic)
          ;; @param model [(or/c #f string?)] Model to use (defaults to provider's default)
          ;; @param splice-content [(or/c #f string?)] Optional content to splice into {{@input}} tags
          [process-llm-md
           (->* (path-string?)
                ((or/c #f path-string?) boolean?
                                        symbol?
                                        (or/c #f string?)
                                        #:splice-content (or/c #f string?))
                void?)]
          ;; @function format-assistant-response
          ;; @description Formats assistant messages from a conversation for appending to files
          ;; @param conv [conversation?] The conversation containing messages
          ;; @return [string?] Formatted assistant messages in LLM-MD format
          [format-assistant-response (-> conversation? string?)]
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
           (->* (llm-md-file? environment?) (#:input-content (or/c string? #f)) conversation?)]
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

(provide llm-md-file)

;; Base message struct
(provide message
         message?)

;; Message types
(provide agent-message
         agent-message?
         agent-message-agent-chain
         agent-message-content
         context-message
         context-message?
         context-message-toml-data)

;; Agent chain structures
(provide agent-chain
         agent-chain?
         agent-chain-elements
         agent-element
         agent-element?
         agent-element-agent
         agent-element-operation
         agent-element-label
         agent
         agent?
         agent-identifier
         terminator
         terminator?
         agent-id
         agent-id?
         agent-id-name
         operation
         operation?
         operation-type
         fan-out-chain
         fan-out-chain?
         fan-out-chain-source
         fan-out-chain-targets
         fan-in-chain
         fan-in-chain?
         fan-in-chain-sources
         fan-in-chain-target
         sequential-chain
         sequential-chain?
         sequential-chain-agents)

;; Message content
(provide text-content
         text-content?
         text-content-text
         string-text
         string-text?
         string-text-text
         link
         link?
         link-text
         link-url
         link-title
         image
         image?
         image-alt-text
         image-url
         image-title
         llm-md-command
         llm-md-command?
         llm-md-command-force-modifier?
         llm-md-command-content
         shell-command
         shell-command?
         shell-command-shell
         shell-command-command
         variable-operation
         variable-operation?
         variable-operation-name
         variable-operation-value
         pending-response
         pending-response?
         comment
         comment?
         comment-text
         escaped-text
         escaped-text?
         escaped-text-text
         newline-content
         newline-content?)

;; Node references and control structures
(provide agent-label
         agent-label?
         agent-label-name
         node-reference
         node-reference?
         node-reference-identifier
         variable
         variable?
         variable-id
         assignment
         assignment?
         assignment-variable
         assignment-operator
         assignment-value
         return-statement
         return-statement?
         return-statement-expression
         break-statement
         break-statement?
         continue-statement
         continue-statement?
         input-statement
         input-statement?)

;; Helper predicates
(provide message-content-item?
         agent-type?
         command-content?
         expression?
         valid-toml-data?)
