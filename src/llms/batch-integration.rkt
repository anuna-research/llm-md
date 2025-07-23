#lang racket

;; @title Batch Processing Integration
;; @description Integration layer between batch processing and configuration system
;; @author Hugo O'Connor
;; @version 1.0

(require "batch.rkt"
         "types.rkt"
         "providers.rkt"
         "custom-providers.rkt"
         racket/contract
         json)

(provide ;; Batch request management
         (contract-out [add-batch-request! (-> string? hash? void?)]
                       [get-batch-requests (-> (listof batch-request?))]
                       [clear-batch-requests! (-> void?)]
                       [process-accumulated-batch
                        (-> provider-config? symbol? (listof batch-result?))]
                       ;; Configuration helpers
                       [batch-enabled? (-> string? boolean?)]
                       [get-batch-config (-> string? (or/c hash? #f))]
                       [should-use-batch? (-> string? hash? boolean?)]))

;; Global storage for accumulated batch requests
(define batch-requests (make-hash))
(define batch-counter 0)

;; @function add-batch-request!
;; @brief Add a request to the batch queue
;; @param model-name Model identifier
;; @param request-params Request parameters hash
;; @return void
(define/contract (add-batch-request! model-name request-params)
  (-> string? hash? void?)

  (define custom-id (format "batch-~a-~a" model-name (set! batch-counter (+ batch-counter 1))))
  (define request (batch-request custom-id request-params))

  (unless (hash-has-key? batch-requests model-name)
    (hash-set! batch-requests model-name '()))

  (hash-set! batch-requests model-name (append (hash-ref batch-requests model-name) (list request))))

;; @function get-batch-requests
;; @brief Get all accumulated batch requests
;; @return List of batch requests
(define/contract (get-batch-requests)
  (-> (listof batch-request?))

  (apply append (hash-values batch-requests)))

;; @function clear-batch-requests!
;; @brief Clear all accumulated batch requests
;; @return void
(define/contract (clear-batch-requests!)
  (-> void?)

  (hash-clear! batch-requests)
  (set! batch-counter 0))

;; @function process-accumulated-batch
;; @brief Process all accumulated requests for a provider
;; @param provider-config Provider configuration
;; @param provider-symbol Provider symbol (e.g., 'anthropic)
;; @return List of batch results
(define/contract (process-accumulated-batch provider-config provider-symbol)
  (-> provider-config? symbol? (listof batch-result?))

  (define requests (get-batch-requests))

  (if (empty? requests)
      '()
      (case provider-symbol
        [('anthropic) (process-batch provider-config anthropic-batch-config requests)]
        [else
         (error 'process-accumulated-batch
                "Batch processing not supported for provider: ~a"
                provider-symbol)])))

;; @function batch-enabled?
;; @brief Check if batch processing is enabled for a model
;; @param model-name Model identifier
;; @return Boolean indicating if batch is enabled
(define/contract (batch-enabled? model-name)
  (-> string? boolean?)

  (define model-params (get-model-parameters model-name))
  (and model-params
       (hash? model-params)
       (let ([batch-param (hash-ref model-params 'batch #f)])
         (cond
           [(boolean? batch-param) batch-param]
           [(hash? batch-param) (hash-ref batch-param 'enabled #f)]
           [else #f]))))

;; @function get-batch-config
;; @brief Get batch configuration for a model
;; @param model-name Model identifier
;; @return Batch configuration hash or #f
(define/contract (get-batch-config model-name)
  (-> string? (or/c hash? #f))

  (define model-params (get-model-parameters model-name))
  (and model-params
       (hash? model-params)
       (let ([batch-param (hash-ref model-params 'batch #f)])
         (if (hash? batch-param) batch-param #f))))

;; @function should-use-batch?
;; @brief Determine if batch processing should be used
;; @param model-name Model identifier
;; @param request-params Request parameters
;; @return Boolean indicating if batch should be used
(define/contract (should-use-batch? model-name request-params)
  (-> string? hash? boolean?)

  (and (batch-enabled? model-name)
       ;; Don't use batch for streaming requests
       (not (hash-ref request-params 'stream #f))
       ;; Additional conditions can be added here
       #t))

;; @section Example Usage Functions

;; @function demo-batch-configuration
;; @brief Demonstrate batch configuration scenarios
;; @return void
(define (demo-batch-configuration)
  (printf "Batch Processing Configuration Demo\n")
  (printf "===================================\n\n")

  ;; Set up some example model configurations
  (set-model-parameters! "claude-3-haiku" (hash 'temperature 0.7 'max_tokens 1000 'batch #t))

  (set-model-parameters! "claude-3-sonnet"
                         (hash 'temperature
                               0.8
                               'max_tokens
                               2000
                               'batch
                               (hash 'enabled #t 'max_requests 50 'poll_interval 30)))

  (set-model-parameters! "gpt-4" (hash 'temperature 0.9 'max_tokens 1500 'batch #f))

  ;; Test batch configuration detection
  (printf "Model configurations:\n")
  (printf "- claude-3-haiku batch enabled: ~a\n" (batch-enabled? "claude-3-haiku"))
  (printf "- claude-3-sonnet batch enabled: ~a\n" (batch-enabled? "claude-3-sonnet"))
  (printf "- gpt-4 batch enabled: ~a\n" (batch-enabled? "gpt-4"))
  (printf "\n")

  ;; Test batch config retrieval
  (printf "Batch configurations:\n")
  (printf "- claude-3-haiku config: ~a\n" (get-batch-config "claude-3-haiku"))
  (printf "- claude-3-sonnet config: ~a\n" (get-batch-config "claude-3-sonnet"))
  (printf "- gpt-4 config: ~a\n" (get-batch-config "gpt-4"))
  (printf "\n")

  ;; Test request accumulation
  (printf "Adding batch requests...\n")
  (add-batch-request! "claude-3-haiku"
                      (hash 'model
                            "claude-3-haiku-20240307"
                            'messages
                            (list (hash 'role "user" 'content "What is AI?"))))

  (add-batch-request! "claude-3-haiku"
                      (hash 'model
                            "claude-3-haiku-20240307"
                            'messages
                            (list (hash 'role "user" 'content "Explain machine learning."))))

  (printf "Accumulated requests: ~a\n" (length (get-batch-requests)))
  (printf "Request details:\n")
  (for ([req (get-batch-requests)])
    (printf "  - ID: ~a, Model: ~a\n"
            (batch-request-custom-id req)
            (hash-ref (batch-request-params req) 'model)))

  (printf "\nClearing batch requests...\n")
  (clear-batch-requests!)
  (printf "Remaining requests: ~a\n" (length (get-batch-requests))))

;; @section Tests
(module+ test
  (require rackunit)

  (test-case "Batch Configuration Detection"
    ;; Set up test model with batch enabled
    (set-model-parameters! "test-model" (hash 'batch #t))
    (check-true (batch-enabled? "test-model"))

    ;; Test with batch disabled
    (set-model-parameters! "test-model-2" (hash 'batch #f))
    (check-false (batch-enabled? "test-model-2"))

    ;; Test with complex batch config
    (set-model-parameters! "test-model-3" (hash 'batch (hash 'enabled #t 'max_requests 100)))
    (check-true (batch-enabled? "test-model-3"))
    (check-equal? (hash-ref (get-batch-config "test-model-3") 'max_requests) 100))

  (test-case "Batch Request Accumulation"
    (clear-batch-requests!)

    ;; Add some test requests
    (add-batch-request! "test" (hash 'model "test" 'content "hello"))
    (add-batch-request! "test" (hash 'model "test" 'content "world"))

    ;; Check accumulation
    (define requests (get-batch-requests))
    (check-equal? (length requests) 2)
    (check-true (batch-request? (first requests)))

    ;; Clear and verify
    (clear-batch-requests!)
    (check-equal? (length (get-batch-requests)) 0))

  (test-case "Should Use Batch Logic"
    (set-model-parameters! "batch-test" (hash 'batch #t))

    ;; Should use batch for normal request
    (check-true (should-use-batch? "batch-test" (hash 'model "test")))

    ;; Should not use batch for streaming request
    (check-false (should-use-batch? "batch-test" (hash 'model "test" 'stream #t)))))

;; Main entry point for demo
(define (main)
  (demo-batch-configuration))

;; Run demo when this file is executed directly
(module+ main
  (main))
