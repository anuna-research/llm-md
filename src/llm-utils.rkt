#lang racket

(require "llm-types.rkt"
         "llm-models.rkt"
         "llm-providers.rkt"
         racket/contract
         racket/string)

(provide 
 parse-llm-urn
 get-model-types
 model-supports-type?
 get-model-pricing
 estimate-cost)

;; @brief Regular expressions for URN parsing
(define urn-regex
  (pregexp (string-append
            "^urn:"              ; URN prefix
            "([a-zA-Z0-9](?:[a-zA-Z0-9-]{0,29}[a-zA-Z0-9])?)" ; NID
            ":"                  ; Separator
            "([^?#]+)"          ; NSS
            "(?:\\?\\+([^?#]*))?" ; Optional r-component
            "(?:\\?=([^#]*))?"    ; Optional q-component
            "(?:#(.*))?$")))      ; Optional f-component

;; @brief Parse a LLM URN string into a structured representation
;; @param urn-string A string containing the URN to parse
;; @return A llm-urn struct containing the parsed components
;; @example (parse-llm-urn "llm:openai:gpt-4?+streaming?=temperature=0.7#json")
(define/contract (parse-llm-urn urn-string)
  (-> string? llm-urn?)
  (match (regexp-match urn-regex urn-string)
    [(list _ nid nss r-comp q-comp f-comp)
     #:when (equal? nid "llm")
     (llm-urn 
      (string->symbol nss)               ; provider/model
      (and r-comp (string-split r-comp "&")) ; r-components
      (and q-comp                           ; q-components
           (for/hash ([param (string-split q-comp "&")])
             (match (string-split param "=")
               [(list k v) (values k v)]
               [_ (values param #t)])))
      f-comp)]                              ; fragment
    [_ (raise-argument-error 'parse-llm-urn
                            "Valid LLM URN string"
                            urn-string)]))

;; @brief Get supported types for a specific model
;; @param model The model identifier string
;; @return List of symbols representing supported types
(define/contract (get-model-types model)
  (-> string? (listof symbol?))
  (define metadata (hash-ref model-capabilities model #f))
  (if metadata
      (model-metadata-capabilities metadata)
      '()))

;; @brief Check if a model supports a specific type
;; @param model The model identifier string
;; @param type The type to check for support
;; @return Boolean indicating if type is supported
(define/contract (model-supports-type? model type)
  (-> string? symbol? boolean?)
  (member type (get-model-types model)))

;; @brief Get pricing information for a specific model
;; @param model The model identifier string
;; @return model-pricing struct or #f if not found
(define/contract (get-model-pricing model)
  (-> string? (or/c model-pricing? #f))
  (define metadata (hash-ref model-capabilities model #f))
  (and metadata (model-metadata-pricing metadata)))

;; @brief Calculate estimated cost for a request
;; @param model The model identifier string
;; @param input-tokens Number of input tokens
;; @param output-tokens Number of output tokens
;; @return Estimated cost in USD or #f if pricing unavailable
(define/contract (estimate-cost model input-tokens output-tokens)
  (-> string? exact-nonnegative-integer? exact-nonnegative-integer? (or/c real? #f))
  (define pricing (get-model-pricing model))
  (and pricing
       (+ (* (model-pricing-input-price pricing) 
             (/ input-tokens 1000))
          (* (model-pricing-output-price pricing) 
             (/ output-tokens 1000)))))

(module+ test
  (require rackunit)
  
  ;; URN parsing tests
  (test-case "Basic URN parsing"
    (define result (parse-llm-urn "llm:gpt-4"))
    (check-equal? (llm-urn-provider result) 'gpt-4)
    (check-false (llm-urn-r-components result))
    (check-false (llm-urn-q-components result))
    (check-false (llm-urn-fragment result)))
  
  (test-case "Complex URN parsing"
    (define result 
      (parse-llm-urn "llm:gpt-4?+streaming&json?=temperature=0.7&top_p=1#raw"))
    (check-equal? (llm-urn-provider result) 'gpt-4)
    (check-equal? (llm-urn-r-components result) 
                 '("streaming" "json"))
    (check-equal? (llm-urn-q-components result)
                 #hash(("temperature" . "0.7") ("top_p" . "1")))
    (check-equal? (llm-urn-fragment result) "raw"))
  
  ;; Model capability tests
  (test-case "Model type support"
    (check-true (model-supports-type? "gpt-4" 'completion))
    (check-false (model-supports-type? "unknown-model" 'completion)))
  
  ;; Cost estimation tests
  (test-case "Cost estimation"
    (check-true (real? (estimate-cost "gpt-4" 1000 500)))
    (check-false (estimate-cost "unknown-model" 1000 500))))
