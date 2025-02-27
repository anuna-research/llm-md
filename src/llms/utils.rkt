#lang racket

(require "types.rkt"
         "models.rkt"
         "providers.rkt"
         uri-old
         racket/contract
         racket/string)

(provide
 (contract-out
  [validate-urn (-> llm-urn? boolean?)]
  [parse-llm-urn (-> string? llm-urn?)]
  [get-model-types (-> string? (listof symbol?))]
  [model-supports-type? (-> string? symbol? boolean?)]
  [get-model-pricing (-> string? (or/c model-pricing? #f))]
  [estimate-cost (-> string? exact-nonnegative-integer? exact-nonnegative-integer? (or/c real? #f))]))

;; @brief Validates a LLM URN using the uri-old library
;; @param urn A llm-urn struct to validate
;; @return boolean? #t if valid, #f if invalid
(define (validate-urn urn)
  (and 
   ;; Check if input is a valid llm-urn struct
   (llm-urn? urn)
   
   (let* ([provider (llm-urn-provider urn)]
          [model (llm-urn-model urn)]
          ;; Construct URN string
          [urn-str (format "urn:llm:~a~a" 
                          (symbol->string provider)
                          (if (non-empty-string? model)
                              (format ":~a" model)
                              ""))])
     (with-handlers 
         ([exn:fail? (λ (e) #f)])  ; Return #f if URI parsing fails
       (let ([parsed-uri (string->uri urn-str)])
         (and
          ;; Valid URI syntax
          parsed-uri
          
          ;; Check if path starts with "llm:"
          (let ([path (uri->string parsed-uri)])
            (string-prefix? path "urn:llm:"))
          
          ;; Provider exists in provider-configs
          (hash-has-key? provider-configs provider)
          
          ;; Model validation using valid-model? from llm-providers
          (or (string=? model "")
              (valid-model? provider model))))))))

;; @brief Parse a LLM URN string into a structured representation
;; @param urn-string A string containing the URN to parse
;; @return A llm-urn struct containing the parsed components
(define/contract (parse-llm-urn urn-string)
  (-> string? llm-urn?)
  (let ([uri (string->uri urn-string)])
    (unless uri
      (raise-argument-error 'parse-llm-urn
                           "valid URN string"
                           urn-string))
    
    ;; Get full URI string and validate prefix
    (define uri-str (uri->string uri))
    (unless (string-prefix? uri-str "urn:llm:")
      (raise-argument-error 'parse-llm-urn
                           "LLM URN string (must start with 'urn:llm:')"
                           urn-string))
    
    ;; Extract provider and model from path
    (define parts (string-split (substring uri-str 8) ":"))
    (llm-urn 
     (string->symbol (first parts))
     (if (> (length parts) 1) (second parts) ""))))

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
  (define metadata (hash-ref model-capabilities model #f))
  (and metadata 
       (let ([capabilities (model-metadata-capabilities metadata)])
         (if (member type capabilities) #t #f))))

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
  
  ;; Test helper function to create URNs for testing
  (define (make-test-urn provider [model ""])
    (llm-urn provider model))
  
  ;; Helper to check if a model is valid for a provider
  (define (valid-model? provider model)
    (let ([provider-model-list (hash-ref provider-models provider '())])
      (member model provider-model-list)))

  (test-case "Valid URNs"
    ;; Test OpenAI URNs
    (check-true (validate-urn (make-test-urn 'openai "gpt-4"))
                "OpenAI GPT-4 should be valid")
    (check-true (validate-urn (make-test-urn 'openai ""))
                "OpenAI with empty model should be valid")
    
    ;; Test Anthropic URNs
    (check-true (validate-urn (make-test-urn 'anthropic "claude-3-opus-20240229"))
                "Anthropic Claude-3 should be valid")
    
    ;; Test URN parsing
    (let ([parsed (parse-llm-urn "urn:llm:openai:gpt-4")])
      (check-equal? (llm-urn-provider parsed) 'openai
                    "Provider should be parsed correctly")
      (check-equal? (llm-urn-model parsed) "gpt-4"
                    "Model should be parsed correctly"))

    (let ([parsed (parse-llm-urn "urn:llm:anthropic:claude-3-7-sonnet-20250219")])
      (check-equal? (llm-urn-provider parsed) 'anthropic
                    "Provider should be parsed correctly")
      (check-equal? (llm-urn-model parsed) "claude-3-7-sonnet-20250219"
                    "Model should be parsed correctly")))

  (test-case "Invalid URNs"
    ;; Test invalid provider
    (check-false (validate-urn (make-test-urn 'invalid "model"))
                 "Invalid provider should fail validation")
    
    ;; Test valid provider but invalid model
    (check-false (validate-urn (make-test-urn 'openai "invalid-model"))
                 "Invalid model should fail validation")

    ;; Test malformed URN string parsing
    (check-exn 
     exn:fail?
     (λ () (parse-llm-urn "not-a-urn"))
     "Invalid URN string should raise an exception")
    
    (check-exn
     exn:fail?
     (λ () (parse-llm-urn "urn:invalid:openai:gpt-4"))
     "URN with wrong prefix should raise an exception"))

  (test-case "URN String Parsing"
    ;; Test basic URN parsing
    (let ([basic-urn (parse-llm-urn "urn:llm:openai")])
      (check-equal? (llm-urn-provider basic-urn) 'openai)
      (check-equal? (llm-urn-model basic-urn) ""))
    
    ;; Test URN with model
    (let ([full-urn (parse-llm-urn "urn:llm:openai:gpt-4")])
      (check-equal? (llm-urn-provider full-urn) 'openai)
      (check-equal? (llm-urn-model full-urn) "gpt-4")))

  (test-case "Model Capabilities"
    ;; Test model type support
    (check-true (model-supports-type? "gpt-4" 'text-to-text)
                "GPT-4 should support text-to-text")
    (check-false (model-supports-type? "gpt-4" 'invalid-type)
                "GPT-4 should not support invalid type")
    (check-false (model-supports-type? "invalid-model" 'text-to-text)
                "Invalid model should not support any type"))

  (test-case "Cost Estimation"
    ;; Test cost estimation for valid model
    (let ([cost (estimate-cost "gpt-4" 1000 500)])
      (check-true (real? cost)
                  "Cost estimation should return a real number for valid model"))
    
    ;; Test cost estimation for invalid model
    (check-false (estimate-cost "invalid-model" 1000 500)
                 "Cost estimation should return #f for invalid model"))

  ;; Test model pricing retrieval
  (test-case "Model Pricing"
    (let ([pricing (get-model-pricing "gpt-4")])
      (check-true (model-pricing? pricing)
                  "Should return valid pricing for GPT-4"))
    
    (check-false (get-model-pricing "invalid-model")
                 "Should return #f for invalid model")))
