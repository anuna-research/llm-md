#lang racket

;; @title Batch Processing Example
;; @description Example demonstrating batch processing with Anthropic provider
;; @author Hugo O'Connor

(require "../src/llms/batch.rkt"
         "../src/llms/providers.rkt"
         "../src/llms/types.rkt")

;; Example usage of batch processing
(define example-requests
  (list (batch-request "request-1"
                       (hash 'model
                             "claude-3-haiku-20240307"
                             'max_tokens
                             100
                             'messages
                             (list (hash 'role "user" 'content "What is the capital of France?"))))
        (batch-request
         "request-2"
         (hash 'model
               "claude-3-haiku-20240307"
               'max_tokens
               100
               'messages
               (list (hash 'role "user" 'content "Explain quantum computing in simple terms."))))
        (batch-request
         "request-3"
         (hash 'model
               "claude-3-haiku-20240307"
               'max_tokens
               100
               'messages
               (list (hash 'role "user" 'content "Write a haiku about programming."))))))

;; Function to demonstrate batch processing workflow
(define (run-batch-example)
  (printf "Batch Processing Example\n")
  (printf "========================\n\n")

  ;; Get Anthropic provider config
  (define provider (get-provider-config 'anthropic))

  ;; Check if ANTHROPIC_API_KEY is set
  (unless (getenv "ANTHROPIC_API_KEY")
    (error "ANTHROPIC_API_KEY environment variable not set"))

  (printf "Creating batch with ~a requests...\n" (length example-requests))

  ;; Create batch (this would normally be async)
  (define batch-id (create-batch provider anthropic-batch-config example-requests))
  (printf "Created batch: ~a\n" batch-id)

  ;; Check initial status
  (define initial-status (check-batch-status provider anthropic-batch-config batch-id))
  (printf "Initial status: ~a\n" (hash-ref initial-status 'processing-status))

  ;; Wait for completion (this would take time in real usage)
  (printf "Waiting for batch completion...\n")
  (define final-status (wait-for-batch-completion provider anthropic-batch-config batch-id))

  (if (hash-has-key? final-status 'error)
      (printf "Batch failed: ~a\n" final-status)
      (let ([results (get-batch-results provider anthropic-batch-config batch-id)])
        (printf "Batch completed successfully!\n")
        (printf "Retrieved ~a results:\n\n" (length results))

        ;; Process results
        (for ([result results])
          (printf "Request ID: ~a\n" (batch-result-custom-id result))
          (printf "Status: ~a\n" (batch-result-type result))
          (case (batch-result-type result)
            [('succeeded)
             (define response-data (batch-result-data result))
             (printf "Response: ~a\n" (hash-ref response-data 'content "No content"))]
            [('errored)
             (define error-data (batch-result-error result))
             (printf "Error: ~a\n" error-data)])
          (printf "\n")))))

;; Demo function for testing without API calls
(define (demo-batch-structures)
  (printf "Batch Processing Structure Demo\n")
  (printf "===============================\n\n")

  ;; Show batch request structure
  (printf "Example batch request:\n")
  (pretty-print
   (batch-request
    "demo-1"
    (hash 'model "claude-3-haiku" 'messages (list (hash 'role "user" 'content "Hello!")))))
  (printf "\n")

  ;; Show batch config structure
  (printf "Anthropic batch configuration:\n")
  (printf "- Create endpoint: ~a\n" (batch-config-create-endpoint anthropic-batch-config))
  (printf "- Max requests: ~a\n" (batch-config-max-requests anthropic-batch-config))
  (printf "- Max size: ~a MB\n" (batch-config-max-size-mb anthropic-batch-config))
  (printf "- Timeout: ~a hours\n" (batch-config-timeout-hours anthropic-batch-config))
  (printf "- Poll interval: ~a seconds\n" (batch-config-poll-interval-seconds anthropic-batch-config))
  (printf "\n")

  ;; Show example result structures
  (printf "Example successful result:\n")
  (pretty-print (batch-result "demo-1" 'succeeded (hash 'content "Hello! How can I help you?") #f))
  (printf "\n")

  (printf "Example error result:\n")
  (pretty-print (batch-result "demo-2"
                              'errored
                              #f
                              (hash 'type "invalid_request" 'message "Missing required field")))
  (printf "\n"))

;; Main entry point
(define (main)
  (demo-batch-structures)

  ;; Uncomment to run actual batch processing (requires API key)
  ;; (run-batch-example)
  )

;; Run demo when this file is executed directly
(module+ main
  (main))
