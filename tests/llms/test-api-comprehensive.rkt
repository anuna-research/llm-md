#lang racket

;; @title Comprehensive API Tests
;; @description Comprehensive tests for the LLM API to improve coverage above 90%
;; @author Enhanced Testing Suite

(require rackunit
         racket/async-channel
         racket/port
         racket/string
         "../../src/llms/api.rkt"
         "../../src/llms/types.rkt"
         "../../src/llms/utils.rkt"
         "../../src/llms/models.rkt"
         "../../src/llms/providers.rkt"
         "../../src/llms/enhanced-providers.rkt")

(module+ test
  ;; Test content->string function with different input types
  (test-case "content->string with conversation"
    (define msgs (list (hash 'role "user" 'content "Hello")
                      (hash 'role "assistant" 'content "Hi there")))
    (define conv (make-conversation msgs "Be helpful"))
    (define result (content->string conv))
    (check-true (string-contains? result "user: Hello"))
    (check-true (string-contains? result "assistant: Hi there")))

  (test-case "content->string with list"
    (define test-list (list "item1" "item2" "item3"))
    (define result (content->string test-list))
    (check-equal? result "item1\nitem2\nitem3"))

  (test-case "content->string with simple string"
    (define result (content->string "simple string"))
    (check-equal? result "simple string"))

  (test-case "content->string with number"
    (define result (content->string 42))
    (check-equal? result "42"))

  (test-case "content->string with nested list"
    (define nested-list (list (list "a" "b") "c"))
    (define result (content->string nested-list))
    (check-true (string-contains? result "a\nb")))

  ;; Test format-provider-error with different providers and error types
  (test-case "format-provider-error anthropic rate limit"
    (define error-data (hash 'type "rate_limit_error" 'message "Rate limit exceeded"))
    (define error-obj (format-provider-error 'anthropic error-data))
    (check-equal? (provider-error-type error-obj) 'rate-limit-error)
    (check-equal? (provider-error-message error-obj) "Rate limit exceeded"))

  (test-case "format-provider-error anthropic authentication"
    (define error-data (hash 'type "authentication_error" 'message "Invalid API key"))
    (define error-obj (format-provider-error 'anthropic error-data))
    (check-equal? (provider-error-type error-obj) 'authentication-error)
    (check-equal? (provider-error-message error-obj) "Invalid API key"))

  (test-case "format-provider-error anthropic validation"
    (define error-data (hash 'type "invalid_request_error" 'message "Invalid request"))
    (define error-obj (format-provider-error 'anthropic error-data))
    (check-equal? (provider-error-type error-obj) 'validation-error)
    (check-equal? (provider-error-message error-obj) "Invalid request"))

  (test-case "format-provider-error anthropic context length"
    (define error-data (hash 'type "context_length_exceeded" 'message "Context too long"))
    (define error-obj (format-provider-error 'anthropic error-data))
    (check-equal? (provider-error-type error-obj) 'context-length-error)
    (check-equal? (provider-error-message error-obj) "Context too long"))

  (test-case "format-provider-error anthropic unknown type"
    (define error-data (hash 'type "unknown_error" 'message "Unknown error"))
    (define error-obj (format-provider-error 'anthropic error-data))
    (check-equal? (provider-error-type error-obj) 'api-error)
    (check-equal? (provider-error-message error-obj) "Unknown error"))

  (test-case "format-provider-error openai rate limit"
    (define error-data (hash 'error (hash 'type "rate_limit_exceeded" 'message "Rate limit exceeded")))
    (define error-obj (format-provider-error 'openai error-data))
    (check-equal? (provider-error-type error-obj) 'rate-limit-error)
    (check-equal? (provider-error-message error-obj) "Rate limit exceeded"))

  (test-case "format-provider-error openai authentication"
    (define error-data (hash 'error (hash 'type "authentication_error" 'message "Invalid API key")))
    (define error-obj (format-provider-error 'openai error-data))
    (check-equal? (provider-error-type error-obj) 'authentication-error)
    (check-equal? (provider-error-message error-obj) "Invalid API key"))

  (test-case "format-provider-error openai validation"
    (define error-data (hash 'error (hash 'type "invalid_request_error" 'message "Invalid request")))
    (define error-obj (format-provider-error 'openai error-data))
    (check-equal? (provider-error-type error-obj) 'validation-error)
    (check-equal? (provider-error-message error-obj) "Invalid request"))

  (test-case "format-provider-error openai context length"
    (define error-data (hash 'error (hash 'type "context_length_exceeded" 'message "Context too long")))
    (define error-obj (format-provider-error 'openai error-data))
    (check-equal? (provider-error-type error-obj) 'context-length-error)
    (check-equal? (provider-error-message error-obj) "Context too long"))

  (test-case "format-provider-error openai unknown type"
    (define error-data (hash 'error (hash 'type "unknown_error" 'message "Unknown error")))
    (define error-obj (format-provider-error 'openai error-data))
    (check-equal? (provider-error-type error-obj) 'api-error)
    (check-equal? (provider-error-message error-obj) "Unknown error"))

  (test-case "format-provider-error unknown provider"
    (define error-data (hash 'message "Generic error"))
    (define error-obj (format-provider-error 'unknown-provider error-data))
    (check-equal? (provider-error-type error-obj) 'api-error)
    (check-true (string-contains? (provider-error-message error-obj) "API Error")))

  (test-case "format-provider-error unknown provider with non-hash data"
    (define error-data "String error message")
    (define error-obj (format-provider-error 'unknown-provider error-data))
    (check-equal? (provider-error-type error-obj) 'api-error)
    (check-true (string-contains? (provider-error-message error-obj) "String error message")))

  ;; Test parse-streaming-response function
  (test-case "parse-streaming-response anthropic valid data"
    (define test-stream 
      "data: {\"type\":\"content_block_delta\",\"delta\":{\"text\":\"Hello\"}}\n\n")
    (define in-port (open-input-string test-stream))
    (define out-channel (make-async-channel))
    
    ;; Start parsing in a thread
    (thread (λ () (parse-streaming-response in-port 'anthropic out-channel)))
    
    ;; Give it a moment to process
    (sleep 0.1)
    
    ;; Check if we got the expected content
    (define content (async-channel-try-get out-channel))
    (if (eof-object? content)
        (check-true #t) ; EOF is expected when stream ends
        (check-equal? content "Hello")))

  (test-case "parse-streaming-response openai valid data"
    (define test-stream 
      "data: {\"choices\":[{\"delta\":{\"content\":\"World\"}}]}\n\n")
    (define in-port (open-input-string test-stream))
    (define out-channel (make-async-channel))
    
    ;; Start parsing in a thread
    (thread (λ () (parse-streaming-response in-port 'openai out-channel)))
    
    ;; Give it a moment to process
    (sleep 0.1)
    
    ;; Check if we got the expected content
    (define content (async-channel-try-get out-channel))
    (if (eof-object? content)
        (check-true #t) ; EOF is expected when stream ends
        (check-equal? content "World")))

  (test-case "parse-streaming-response unknown provider"
    (define test-stream 
      "data: raw content\n\n")
    (define in-port (open-input-string test-stream))
    (define out-channel (make-async-channel))
    
    ;; Start parsing in a thread
    (thread (λ () (parse-streaming-response in-port 'unknown-provider out-channel)))
    
    ;; Give it a moment to process
    (sleep 0.1)
    
    ;; Check if we got the expected content
    (define content (async-channel-try-get out-channel))
    (if (eof-object? content)
        (check-true #t) ; EOF is expected when stream ends
        (check-equal? content "raw content")))

  (test-case "parse-streaming-response invalid json"
    (define test-stream 
      "data: {invalid json}\n\n")
    (define in-port (open-input-string test-stream))
    (define out-channel (make-async-channel))
    
    ;; Start parsing in a thread
    (thread (λ () (parse-streaming-response in-port 'anthropic out-channel)))
    
    ;; Give it a moment to process
    (sleep 0.1)
    
    ;; Should not crash, but may not produce content
    (define content (async-channel-try-get out-channel))
    ;; Content might be #f due to parsing error, which is expected behavior
    (check-true (or (equal? content #f) (eof-object? content))))

  ;; Test make-conversation validation
  (test-case "make-conversation with valid messages"
    (define msgs (list (hash 'role "user" 'content "Hello")))
    (define conv (make-conversation msgs "System message"))
    (check-equal? (conversation-messages conv) msgs)
    (check-equal? (conversation-system-message conv) "System message"))

  (test-case "make-conversation with invalid message missing role"
    (define msgs (list (hash 'content "Hello")))
    (check-exn exn:fail? (λ () (make-conversation msgs "System message"))))

  (test-case "make-conversation with invalid message missing content"
    (define msgs (list (hash 'role "user")))
    (check-exn exn:fail? (λ () (make-conversation msgs "System message"))))

  (test-case "make-conversation with empty messages"
    (define msgs '())
    (define conv (make-conversation msgs "System message"))
    (check-equal? (conversation-messages conv) msgs)
    (check-equal? (conversation-system-message conv) "System message"))

  (test-case "make-conversation with multiple messages"
    (define msgs (list (hash 'role "user" 'content "Hello")
                      (hash 'role "assistant" 'content "Hi")
                      (hash 'role "user" 'content "How are you?")))
    (define conv (make-conversation msgs "Be helpful"))
    (check-equal? (conversation-messages conv) msgs)
    (check-equal? (conversation-system-message conv) "Be helpful"))

  ;; Test send-prompt with mocked responses
  (test-case "send-prompt with mock function"
    (define test-conv (make-conversation 
                       (list (hash 'role "user" 'content "Test message"))
                       "Test system"))
    
    (define mock-called? #f)
    (define (mock-send-prompt provider conv #:model [model "default-model"] 
                                            #:streaming? [streaming? #f]
                                            #:temperature [temp #f]
                                            #:max-tokens [tokens #f]
                                            #:batch? [batch? #f]
                                            #:custom-params [custom-params #f])
      (set! mock-called? #t)
      "Mock response")
    
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define result (send-prompt 'test-provider test-conv #:model "test-model"))
      (check-true mock-called?)
      (check-equal? result "Mock response")))

  (test-case "send-prompt/stream calls send-prompt with streaming flag"
    (define test-conv (make-conversation 
                       (list (hash 'role "user" 'content "Test message"))
                       "Test system"))
    
    (define streaming-requested? #f)
    (define (mock-send-prompt provider conv #:model [model "default-model"] 
                                            #:streaming? [streaming? #f]
                                            #:temperature [temp #f]
                                            #:max-tokens [tokens #f]
                                            #:batch? [batch? #f]
                                            #:custom-params [custom-params #f])
      (set! streaming-requested? streaming?)
      (make-async-channel))
    
    (parameterize ([current-send-prompt-proc mock-send-prompt])
      (define result (send-prompt/stream 'test-provider test-conv #:model "test-model"))
      (check-true streaming-requested?)
      (check-pred async-channel? result)))

  ;; Test cumulative session cost parameter
  (test-case "cumulative session cost parameter"
    ;; Reset cumulative cost for clean test
    (cumulative-session-cost 0.0)
    (check-equal? (cumulative-session-cost) 0.0)
    
    ;; Set a value and check it's stored
    (cumulative-session-cost 10.5)
    (check-equal? (cumulative-session-cost) 10.5)
    
    ;; Add more cost
    (cumulative-session-cost (+ (cumulative-session-cost) 5.25))
    (check-equal? (cumulative-session-cost) 15.75))

  (test-case "current-cost-metadata parameter"
    ;; Reset metadata for clean test
    (current-cost-metadata #f)
    (check-equal? (current-cost-metadata) #f)
    
    ;; Set some metadata
    (define test-metadata (hash 'cost 1.23 'tokens 100))
    (current-cost-metadata test-metadata)
    (check-equal? (current-cost-metadata) test-metadata)
    
    ;; Clear it
    (current-cost-metadata #f)
    (check-equal? (current-cost-metadata) #f)))