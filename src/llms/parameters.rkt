#lang racket

;; @title LLM Parameter Mapping System
;; @description Maps context variables to provider-specific LLM parameters
;; @author Anuna Research

(require racket/contract
         json
         "types.rkt"
         "utils.rkt"
         "../interpreter/environment.rkt"
         "../interpreter/types.rkt"
         "../interpreter/utils.rkt")

(provide
 (contract-out
  [extract-llm-parameters (-> environment? (or/c string? symbol? llm-urn?) hash?)]
  [get-provider-from-urn (-> (or/c string? llm-urn?) symbol?)]))

;; @struct parameter-spec
;; @description Specification for a parameter including type and constraints
;; @field type Symbol representing parameter type (number, integer, string, etc.)
;; @field default Default value or #f if none
;; @field min Minimum allowed value (for numeric types) or #f
;; @field max Maximum allowed value (for numeric types) or #f
(struct parameter-spec (type default min max) #:transparent)

;; @constant common-llm-parameters
;; @description Common parameters applicable to all LLM providers
(define common-llm-parameters
  (hash 
   'temperature (parameter-spec 'number 0.7 0.0 1.0)
   'max_tokens (parameter-spec 'integer #f 1 #f)
   'top_p (parameter-spec 'number 1.0 0.0 1.0)
   'top_k (parameter-spec 'integer #f 1 #f)
   'stop (parameter-spec 'string-list '() #f #f)))

;; @constant anthropic-llm-parameters
;; @description Anthropic-specific parameters
(define anthropic-llm-parameters
  (hash
   'thinking_budget (parameter-spec 'integer #f 0 #f)
   'system_instructions (parameter-spec 'string #f #f #f)))

;; @constant provider-parameters
;; @description Maps providers to their specific parameters
(define provider-parameters
  (hash 
   'anthropic anthropic-llm-parameters
   'openai (hash)))

;; @function get-provider-from-urn
;; @description Extracts provider symbol from an LLM URN
;; @param urn-or-string The URN as a string or llm-urn struct
;; @return The provider symbol
(define/contract (get-provider-from-urn urn-or-string)
  (-> (or/c string? llm-urn?) symbol?)
  (cond
    [(llm-urn? urn-or-string) 
     (llm-urn-provider urn-or-string)]
    [(string? urn-or-string)
     (if (string-prefix? urn-or-string "urn:llm:")
         (llm-urn-provider (parse-llm-urn urn-or-string))
         (string->symbol urn-or-string))]
    [else 
     (error 'get-provider-from-urn "Invalid URN: ~a" urn-or-string)]))

;; @function validate-and-convert
;; @description Validates and converts a parameter value
;; @param type Parameter type (symbol)
;; @param value Parameter value
;; @param min Minimum value (for numeric types)
;; @param max Maximum value (for numeric types)
;; @return Converted value or #f if invalid
(define (validate-and-convert type value min max)
  (with-handlers ([exn:fail? (λ (e) #f)])
    (case type
      [(number)
       (define num (if (string? value) (string->number value) value))
       (and (number? num)
            (or (not min) (>= num min))
            (or (not max) (<= num max))
            num)]
      [(integer)
       (define num (if (string? value) (string->number value) value))
       (and (number? num)
            (integer? (inexact->exact (round num)))
            (or (not min) (>= num min))
            (or (not max) (<= num max))
            (inexact->exact (round num)))]
      [(string)
       (and (string? value) value)]
      [(string-list)
       (cond
         [(string? value) (list value)]
         [(list? value) (map (λ (v) (if (string? v) v (format "~a" v))) value)]
         [else #f])]
      [else value])))

;; @function extract-llm-parameters
;; @description Extracts LLM parameters from the environment based on provider
;; @param env Environment containing parameter variables
;; @param provider-or-urn Provider symbol, string, or LLM URN
;; @return Hash table of validated parameters
(define/contract (extract-llm-parameters env provider-or-urn)
  (-> environment? (or/c string? symbol? llm-urn?) hash?)
  (define provider 
    (cond
      [(symbol? provider-or-urn) provider-or-urn]
      [(string? provider-or-urn)
       (if (string-prefix? provider-or-urn "urn:llm:")
           (get-provider-from-urn provider-or-urn)
           (string->symbol provider-or-urn))]
      [(llm-urn? provider-or-urn)
       (llm-urn-provider provider-or-urn)]
      [else 'anthropic]))  ; Default to anthropic if not specified
  
  ;; Get provider-specific parameters
  (define provider-params 
    (hash-ref provider-parameters provider (hash)))
  
  ;; Initialize result hash
  (define result (make-hash))
  
  ;; Process common parameters
  (for ([(param-name param-spec) (in-hash common-llm-parameters)])
    (define param-string (symbol->string param-name))
    (define env-value (lookup-variable param-string env))
    
    (when env-value
      (define converted 
        (validate-and-convert 
         (parameter-spec-type param-spec) 
         env-value
         (parameter-spec-min param-spec)
         (parameter-spec-max param-spec)))
      
      (when converted
        (hash-set! result param-name converted))))
  
  ;; Process provider-specific parameters
  (for ([(param-name param-spec) (in-hash provider-params)])
    (define param-string (symbol->string param-name))
    (define env-value (lookup-variable param-string env))
    
    (when env-value
      (define converted 
        (validate-and-convert 
         (parameter-spec-type param-spec) 
         env-value
         (parameter-spec-min param-spec)
         (parameter-spec-max param-spec)))
      
      (when converted
        (hash-set! result param-name converted))))
  
  (when (hash-has-key? result 'thinking_budget)
    (displayln (format "Extracted thinking_budget = ~a" 
                      (hash-ref result 'thinking_budget))))
  
  result)

(module+ test
  (require rackunit)
  
  (test-case "Parameter Extraction"
    (define env (make-environment))
    (set-variable! "temperature" 0.8 env)
    (set-variable! "thinking_budget" 10000 env)
    
    (define params (extract-llm-parameters env 'anthropic))
    (check-equal? (hash-ref params 'temperature) 0.8)
    (check-equal? (hash-ref params 'thinking_budget) 10000)))
