#lang racket

;; @title Complete Batch Processing Demo
;; @description Demonstrates the complete batch processing workflow
;; @author Hugo O'Connor

(require "../src/llms/batch.rkt"
         "../src/llms/batch-integration.rkt"
         "../src/llms/providers.rkt"
         "../src/llms/types.rkt"
         "../src/llms/custom-providers.rkt")

;; Demo function showing complete batch workflow
(define (complete-batch-demo)
  (printf "Complete Batch Processing Demo\n")
  (printf "==============================\n\n")

  ;; 1. Configure models with batch settings
  (printf "1. Setting up model configurations...\n")
  (set-model-parameters! "claude-3-haiku" (hash 'temperature 0.7 'max_tokens 1000 'batch #t))

  (set-model-parameters! "claude-3-sonnet"
                         (hash 'temperature
                               0.8
                               'max_tokens
                               2000
                               'batch
                               (hash 'enabled #t 'max_requests 50 'poll_interval 30)))

  (printf "   ✓ claude-3-haiku: batch enabled = ~a\n" (batch-enabled? "claude-3-haiku"))
  (printf "   ✓ claude-3-sonnet: batch enabled = ~a\n" (batch-enabled? "claude-3-sonnet"))
  (printf "\n")

  ;; 2. Simulate adding requests that would come from context processing
  (printf "2. Adding batch requests (simulating context processing)...\n")

  (define sample-requests
    (list (hash 'model
                "claude-3-haiku-20240307"
                'max_tokens
                100
                'messages
                (list (hash 'role "user" 'content "What is the capital of France?")))
          (hash 'model
                "claude-3-haiku-20240307"
                'max_tokens
                100
                'messages
                (list (hash 'role "user" 'content "Explain quantum computing briefly.")))
          (hash 'model
                "claude-3-haiku-20240307"
                'max_tokens
                100
                'messages
                (list (hash 'role "user" 'content "Write a haiku about programming.")))))

  ;; Add requests to batch queue
  (for ([req sample-requests]
        [i (in-naturals 1)])
    (add-batch-request! "claude-3-haiku" req)
    (printf "   ✓ Added request ~a: ~a\n"
            i
            (substring (hash-ref (first (hash-ref req 'messages)) 'content) 0 30)))

  (printf "   Total accumulated requests: ~a\n\n" (length (get-batch-requests)))

  ;; 3. Show batch configuration
  (printf "3. Batch processing configuration:\n")
  (printf "   • Create endpoint: ~a\n" (batch-config-create-endpoint anthropic-batch-config))
  (printf "   • Max requests per batch: ~a\n" (batch-config-max-requests anthropic-batch-config))
  (printf "   • Max batch size: ~a MB\n" (batch-config-max-size-mb anthropic-batch-config))
  (printf "   • Processing timeout: ~a hours\n" (batch-config-timeout-hours anthropic-batch-config))
  (printf "   • Poll interval: ~a seconds\n\n"
          (batch-config-poll-interval-seconds anthropic-batch-config))

  ;; 4. Show what would happen in real processing
  (printf "4. Batch processing workflow (simulated):\n")
  (printf "   ⚡ In real usage with API key:\n")
  (printf "     1. Create batch via POST /v1/messages/batches\n")
  (printf "     2. Poll status every 30 seconds\n")
  (printf "     3. Retrieve results when processing_status = 'ended'\n")
  (printf "     4. Parse JSONL response into batch-result structures\n")
  (printf "     5. Match results to original requests via custom_id\n\n")

  ;; 5. Show benefits
  (printf "5. Batch processing benefits:\n")
  (printf "   💰 Cost: 50% less than real-time API calls\n")
  (printf "   ⚡ Throughput: Process 100,000 requests simultaneously\n")
  (printf "   🔄 Efficiency: Better rate limit utilization\n")
  (printf "   📊 Scale: Handle large document processing tasks\n\n")

  ;; 6. Context file integration example
  (printf "6. Context file integration:\n")
  (printf "   ```toml\n")
  (printf "   ### context >>>\n")
  (printf "   model = \"urn:llm:anthropic:claude-3-haiku-20240307\"\n")
  (printf "   parameters = { temperature = 0.7, max_tokens = 1000, batch = true }\n")
  (printf "   ### context <<<\n")
  (printf "   ```\n\n")

  ;; Clean up
  (printf "7. Cleaning up batch queue...\n")
  (clear-batch-requests!)
  (printf "   ✓ Remaining requests: ~a\n\n" (length (get-batch-requests)))

  (printf "Demo completed! 🎉\n")
  (printf "\nTo use batch processing:\n")
  (printf "• Set 'batch = true' in your context file parameters\n")
  (printf "• Ensure ANTHROPIC_API_KEY environment variable is set\n")
  (printf "• Run your LLM-MD document processing\n")
  (printf "• Requests will be batched and processed efficiently\n"))

;; Function to show batch vs normal cost comparison
(define (cost-comparison-demo)
  (printf "\nCost Comparison Demo\n")
  (printf "===================\n")

  (define requests-count 100)
  (define tokens-per-request 500)
  (define total-tokens (* requests-count tokens-per-request))

  ;; Anthropic pricing (example rates)
  (define normal-rate-per-1k 0.003) ; $0.003 per 1K tokens
  (define batch-rate-per-1k 0.0015) ; 50% discount for batch

  (define normal-cost (* (/ total-tokens 1000) normal-rate-per-1k))
  (define batch-cost (* (/ total-tokens 1000) batch-rate-per-1k))
  (define savings (- normal-cost batch-cost))
  (define savings-percent (* (/ savings normal-cost) 100))

  (printf "Scenario: ~a requests × ~a tokens each = ~a total tokens\n\n"
          requests-count
          tokens-per-request
          total-tokens)

  (printf "Real-time API costs:\n")
  (printf "  Rate: $~a per 1K tokens\n" normal-rate-per-1k)
  (printf "  Total cost: $~a\n\n" (~r normal-cost #:precision 4))

  (printf "Batch API costs:\n")
  (printf "  Rate: $~a per 1K tokens (50% discount)\n" batch-rate-per-1k)
  (printf "  Total cost: $~a\n\n" (~r batch-cost #:precision 4))

  (printf "Savings:\n")
  (printf "  Amount: $~a\n" (~r savings #:precision 4))
  (printf "  Percentage: ~a%\n" (~r savings-percent #:precision 1)))

;; Main demo function
(define (main)
  (complete-batch-demo)
  (cost-comparison-demo))

;; Run demo when this file is executed directly
(module+ main
  (main))
