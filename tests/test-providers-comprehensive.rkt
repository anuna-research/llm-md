#lang racket

;; @title Comprehensive LLM Providers Tests
;; @description Exhaustive tests for the LLM providers module to achieve 100% coverage

(require rackunit
         rackunit/text-ui
         "../src/llms/providers.rkt"
         "../src/llms/types.rkt"
         "../src/llms/models.rkt")

;; Test suite for comprehensive providers coverage
(define providers-comprehensive-tests
  (test-suite "Comprehensive LLM Providers Tests"

    ;; Test provider-configs hash access
    (test-case "provider-configs contains expected providers"
      (check-true (hash-has-key? provider-configs 'openai))
      (check-true (hash-has-key? provider-configs 'anthropic))
      (check-true (hash-has-key? provider-configs 'google))
      (check-true (provider-config? (hash-ref provider-configs 'openai)))
      (check-true (provider-config? (hash-ref provider-configs 'anthropic)))
      (check-true (provider-config? (hash-ref provider-configs 'google))))

    ;; Test get-provider-config with symbols
    (test-case "get-provider-config with valid provider symbols"
      (define openai-config (get-provider-config 'openai))
      (check-true (provider-config? openai-config))
      (check-equal? (provider-config-endpoint openai-config)
                    "https://api.openai.com/v1/chat/completions")
      (check-equal? (provider-config-api-key-env openai-config) "OPENAI_API_KEY")

      (define anthropic-config (get-provider-config 'anthropic))
      (check-true (provider-config? anthropic-config))
      (check-true (string-contains? (provider-config-endpoint anthropic-config) "anthropic.com"))

      (define google-config (get-provider-config 'google))
      (check-true (provider-config? google-config)))

    ;; Test get-provider-config with LLM URNs
    (test-case "get-provider-config with LLM URNs"
      (define openai-urn (llm-urn 'openai "gpt-4"))
      (define config (get-provider-config openai-urn))
      (check-true (provider-config? config))
      (check-equal? (provider-config-endpoint config) "https://api.openai.com/v1/chat/completions")

      (define anthropic-urn (llm-urn 'anthropic "claude-3-opus-20240229"))
      (define anthropic-config (get-provider-config anthropic-urn))
      (check-true (provider-config? anthropic-config)))

    ;; Test get-provider-config with invalid providers
    (test-case "get-provider-config with invalid provider"
      (check-exn exn:fail? (λ () (get-provider-config 'nonexistent-provider))))

    ;; Test get-provider-rate-limits
    (test-case "get-provider-rate-limits with valid providers"
      (define openai-limits (get-provider-rate-limits 'openai))
      (check-true (provider-rate-limits? openai-limits))
      (check-true (> (provider-rate-limits-requests-per-minute openai-limits) 0))
      (check-true (> (provider-rate-limits-tokens-per-minute openai-limits) 0))
      (check-true (> (provider-rate-limits-concurrent-requests openai-limits) 0))

      (define anthropic-limits (get-provider-rate-limits 'anthropic))
      (check-true (provider-rate-limits? anthropic-limits))

      (define google-limits (get-provider-rate-limits 'google))
      (check-true (provider-rate-limits? google-limits)))

    ;; Test get-provider-rate-limits with invalid provider
    (test-case "get-provider-rate-limits with invalid provider"
      (check-exn exn:fail? (λ () (get-provider-rate-limits 'nonexistent-provider))))

    ;; Test get-provider-features
    (test-case "get-provider-features with valid providers"
      (define openai-features (get-provider-features 'openai))
      (check-true (list? openai-features))
      (check-true (if (member 'streaming openai-features) #t #f))
      (check-true (if (member 'function-calling openai-features) #t #f))
      (check-true (if (member 'vision openai-features) #t #f))

      (define anthropic-features (get-provider-features 'anthropic))
      (check-true (list? anthropic-features))
      (check-true (if (member 'streaming anthropic-features) #t #f))
      (check-true (if (member 'vision anthropic-features) #t #f))

      (define google-features (get-provider-features 'google))
      (check-true (list? google-features))
      (check-true (if (member 'streaming google-features) #t #f))

      ;; Test providers with specific features
      (define cohere-features (get-provider-features 'cohere))
      (check-true (list? cohere-features))
      (check-true (if (member 'streaming cohere-features) #t #f))

      (define nomic-features (get-provider-features 'nomic))
      (check-true (list? nomic-features))
      (check-true (if (member 'embedding nomic-features) #t #f))

      (define stability-features (get-provider-features 'stability))
      (check-true (list? stability-features))
      (check-true (if (member 'vision stability-features) #t #f)))

    ;; Test get-provider-features with invalid provider
    (test-case "get-provider-features with invalid provider"
      (check-exn exn:fail? (λ () (get-provider-features 'nonexistent-provider))))

    ;; Test get-available-models
    (test-case "get-available-models with valid providers"
      (define openai-models (get-available-models 'openai))
      (check-true (list? openai-models))
      (check-true (> (length openai-models) 0))
      (check-true (if (member "gpt-4" openai-models) #t #f))
      (check-true (if (member "gpt-3.5-turbo" openai-models) #t #f))

      (define anthropic-models (get-available-models 'anthropic))
      (check-true (list? anthropic-models))
      (check-true (> (length anthropic-models) 0))
      (check-true (if (ormap (λ (model) (string-contains? model "claude")) anthropic-models) #t #f))

      (define google-models (get-available-models 'google))
      (check-true (list? google-models))
      (check-true (> (length google-models) 0)))

    ;; Test get-available-models with invalid provider
    (test-case "get-available-models with invalid provider"
      (check-exn exn:fail? (λ () (get-available-models 'nonexistent-provider))))

    ;; Test valid-model? function
    (test-case "valid-model? with various combinations"
      (check-true (valid-model? 'openai "gpt-4"))
      (check-true (valid-model? 'openai "gpt-3.5-turbo"))
      (check-false (valid-model? 'openai "nonexistent-model"))

      (check-true (valid-model? 'anthropic "claude-3-opus-20240229"))
      (check-false (valid-model? 'anthropic "nonexistent-claude"))

      (check-false (valid-model? 'nonexistent-provider "any-model")))

    ;; Test provider configuration components
    (test-case "provider config structure validation"
      (define config (get-provider-config 'openai))

      ;; Test headers function
      (define headers-fn (provider-config-headers-fn config))
      (define headers (headers-fn "test-api-key"))
      (check-true (list? headers))
      (check-true (> (length headers) 0))
      (check-true (ormap (λ (h) (string-contains? h "Authorization")) headers))
      (check-true (ormap (λ (h) (string-contains? h "Content-Type")) headers))

      ;; Test format request function
      (define format-fn (provider-config-format-request-fn config))
      (define messages (list (hash 'role "user" 'content "Hello")))
      (define request (format-fn messages "You are helpful" "gpt-4"))
      (check-true (hash? request))
      (check-equal? (hash-ref request 'model) "gpt-4")
      (check-true (list? (hash-ref request 'messages)))

      ;; Test parse response function
      (define parse-fn (provider-config-parse-response-fn config))
      (define mock-response (hash 'choices (list (hash 'message (hash 'content "Hello back!")))))
      (define parsed (parse-fn mock-response))
      (check-equal? parsed "Hello back!")

      ;; Test other config fields
      (check-true (list? (provider-config-supported-types config)))
      (check-true (string? (provider-config-api-version config)))
      (check-true (provider-rate-limits? (provider-config-rate-limits config)))
      (check-true (boolean? (provider-config-supports-streaming? config)))
      (check-true (procedure? (provider-config-token-counter config)))
      (check-true (list? (provider-config-features config))))

    ;; Test all providers in the features table
    (test-case "all providers in features table are accessible"
      (define all-providers
        '(openai azure-openai
                 anthropic
                 google
                 cohere
                 mistral
                 together
                 perplexity
                 nomic
                 ai21
                 stability
                 deepinfra
                 ollama
                 lemonfox-ai
                 moonshot
                 siliconflow
                 deepbricks
                 voyage
                 novita))

      (for ([provider all-providers])
        (check-not-exn (λ () (get-provider-features provider))
                       (format "Provider ~a should have features" provider))))

    ;; Test providers with specific feature combinations
    (test-case "provider feature combinations"
      ;; OpenAI should have comprehensive features
      (define openai-features (get-provider-features 'openai))
      (check-true (if (member 'streaming openai-features) #t #f))
      (check-true (if (member 'function-calling openai-features) #t #f))
      (check-true (if (member 'vision openai-features) #t #f))
      (check-true (if (member 'tools openai-features) #t #f))
      (check-true (if (member 'fine-tuning openai-features) #t #f))
      (check-true (if (member 'embedding openai-features) #t #f))

      ;; Azure OpenAI should have subset
      (define azure-features (get-provider-features 'azure-openai))
      (check-true (if (member 'streaming azure-features) #t #f))
      (check-true (if (member 'function-calling azure-features) #t #f))
      (check-true (if (member 'tools azure-features) #t #f))
      (check-false (if (member 'embedding azure-features) #t #f))

      ;; Anthropic should have batch processing
      (define anthropic-features (get-provider-features 'anthropic))
      (check-true (if (member 'batch-processing anthropic-features) #t #f))

      ;; Nomic should only have embedding
      (define nomic-features (get-provider-features 'nomic))
      (check-true (if (member 'embedding nomic-features) #t #f))
      (check-false (if (member 'streaming nomic-features) #t #f))

      ;; Stability should only have vision
      (define stability-features (get-provider-features 'stability))
      (check-true (if (member 'vision stability-features) #t #f))
      (check-false (if (member 'streaming stability-features) #t #f)))

    ;; Test token counter functions
    (test-case "token counter functionality"
      (define config (get-provider-config 'openai))
      (define token-counter (provider-config-token-counter config))

      (check-equal? (token-counter "") 0)
      (check-true (> (token-counter "Hello world") 0))
      (check-true (> (token-counter "This is a longer text with more tokens")
                     (token-counter "Short"))))

    ;; Test complex message formatting
    (test-case "complex message formatting"
      (define config (get-provider-config 'openai))
      (define format-fn (provider-config-format-request-fn config))

      ;; Test with multiple messages
      (define multi-messages
        (list (hash 'role "user" 'content "Hello")
              (hash 'role "assistant" 'content "Hi there")
              (hash 'role "user" 'content "How are you?")))
      (define request (format-fn multi-messages "You are helpful" "gpt-4"))
      (check-equal? (length (hash-ref request 'messages)) 4) ; 3 + system message

      ;; Test with image content
      (define image-messages
        (list (hash 'role
                    "user"
                    'content
                    (list "Describe this image:" '(image ((url "data:image/png;base64,test")))))))
      (define image-request (format-fn image-messages "You are helpful" "gpt-4"))
      (check-true (hash? image-request)))

    ;; Test different provider configurations
    (test-case "anthropic provider configuration"
      (define config (get-provider-config 'anthropic))
      (check-true (string-contains? (provider-config-endpoint config) "anthropic"))
      (check-equal? (provider-config-api-key-env config) "ANTHROPIC_API_KEY"))

    (test-case "google provider configuration"
      (define config (get-provider-config 'google))
      (check-true (string-contains? (provider-config-endpoint config) "googleapis"))
      (check-equal? (provider-config-api-key-env config) "GOOGLE_API_KEY"))

    ;; Test rate limits for all providers
    (test-case "rate limits for all major providers"
      (define major-providers '(openai anthropic google))
      (for ([provider major-providers])
        (define limits (get-provider-rate-limits provider))
        (check-true (> (provider-rate-limits-requests-per-minute limits) 1000))
        (check-true (> (provider-rate-limits-tokens-per-minute limits) 100000))
        (check-true (> (provider-rate-limits-concurrent-requests limits) 10))))

    ;; Test edge cases for message formatting
    (test-case "edge cases in message formatting"
      (define config (get-provider-config 'openai))
      (define format-fn (provider-config-format-request-fn config))

      ;; Empty messages
      (define empty-request (format-fn '() "System message" "gpt-4"))
      (check-equal? (length (hash-ref empty-request 'messages)) 1) ; just system

      ;; Messages with special content
      (define special-messages
        (list (hash 'role "user" 'content 42) ; number
              (hash 'role "assistant" 'content '(some list)))) ; list
      (define special-request (format-fn special-messages "System" "gpt-4"))
      (check-true (hash? special-request)))

    ;; Test model validation edge cases
    (test-case "model validation edge cases"
      ;; Test with empty model name
      (check-false (valid-model? 'openai ""))

      ;; Test with case sensitivity
      (check-false (valid-model? 'openai "GPT-4")) ; case sensitive

      ;; Test with partial matches
      (check-false (valid-model? 'openai "gpt")) ; partial match
      (check-false (valid-model? 'openai "gpt-4-extra")) ; extended name

      ;; Test with different providers
      (check-false (valid-model? 'anthropic "gpt-4")) ; wrong provider
      (check-false (valid-model? 'google "claude-3-opus-20240229"))) ; wrong provider

    ;; Test provider configuration with model override
    (test-case "provider configuration with model override"
      (define config1 (get-provider-config 'openai "gpt-3.5-turbo"))
      (define config2 (get-provider-config 'openai "gpt-4"))

      ;; Configs should be the same structure
      (check-equal? (provider-config-endpoint config1) (provider-config-endpoint config2))
      (check-equal? (provider-config-api-key-env config1) (provider-config-api-key-env config2)))

    ;; Test all providers have required rate limits
    (test-case "all major providers have rate limits defined"
      (define providers-with-limits '(openai anthropic google))
      (for ([provider providers-with-limits])
        (check-not-exn (λ () (get-provider-rate-limits provider))
                       (format "Provider ~a should have rate limits" provider))))

    ;; Test error handling in response parsing
    (test-case "response parsing error handling"
      (define config (get-provider-config 'openai))
      (define parse-fn (provider-config-parse-response-fn config))

      ;; Test with malformed response
      (check-exn exn:fail? (λ () (parse-fn (hash)))) ; empty response

      (check-exn exn:fail? (λ () (parse-fn (hash 'choices '())))) ; empty choices

      (check-exn exn:fail? (λ () (parse-fn (hash 'choices (list (hash)))))) ; missing message
      )

    ;; Test Anthropic response parsing extensively
    (test-case "anthropic response parsing comprehensive"
      (define config (get-provider-config 'anthropic))
      (define parse-fn (provider-config-parse-response-fn config))

      ;; Test simple text response
      (define simple-response
        (hash 'content (list (hash 'type "text" 'text "Hello world"))))
      (check-equal? (parse-fn simple-response) "Hello world")

      ;; Test response with thinking content
      (define thinking-response
        (hash 'content
              (list (hash 'type "thinking" 'thinking "Let me think about this...")
                    (hash 'type "text" 'text "Here's my response"))))
      (define thinking-result (parse-fn thinking-response))
      (check-true (string-contains? thinking-result "thinking"))
      (check-true (string-contains? thinking-result "Let me think about this..."))
      (check-true (string-contains? thinking-result "Here's my response"))

      ;; Test legacy completion format
      (define legacy-response (hash 'completion "Legacy response"))
      (check-equal? (parse-fn legacy-response) "Legacy response")

      ;; Test malformed anthropic response
      (define bad-response (hash 'unknown "field"))
      (check-true (string? (parse-fn bad-response))) ; Should return pretty-formatted version
      )

    ;; Test all provider configurations exist
    (test-case "all providers have complete configurations"
      (define all-providers
        '(openai azure-openai anthropic google cohere mistral together
          perplexity nomic ai21 stability deepinfra ollama lemonfox-ai
          moonshot siliconflow deepbricks voyage novita))

      (for ([provider all-providers])
        (check-not-exn (λ () (get-provider-config provider))
                       (format "Provider ~a should have config" provider))
        (define config (get-provider-config provider))
        (check-true (string? (provider-config-endpoint config)))
        (check-true (string? (provider-config-api-key-env config)))
        (check-true (procedure? (provider-config-headers-fn config)))
        (check-true (procedure? (provider-config-format-request-fn config)))
        (check-true (procedure? (provider-config-parse-response-fn config)))))

    ;; Test Azure OpenAI environment-dependent configuration
    (test-case "azure openai configuration with environment variables"
      (define config (get-provider-config 'azure-openai))
      (check-true (string-contains? (provider-config-endpoint config) "openai.azure.com"))
      (check-equal? (provider-config-api-key-env config) "AZURE_OPENAI_API_KEY"))

    ;; Test image processing in OpenAI format
    (test-case "openai image content processing"
      (define config (get-provider-config 'openai))
      (define format-fn (provider-config-format-request-fn config))

      ;; Test with base64 image
      (define image-msg
        (hash 'role "user"
              'content (list "What's in this image?"
                            '(image ((url "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg=="))))))
      
      (define request (format-fn (list image-msg) "You are helpful" "gpt-4"))
      (check-true (hash? request))
      (define messages (hash-ref request 'messages))
      (check-true (> (length messages) 1))
      
      ;; Find the user message and check it has image content
      (define user-msg (findf (λ (msg) (equal? (hash-ref msg 'role) "user")) messages))
      (check-true (hash? user-msg))
      (define content (hash-ref user-msg 'content))
      (check-true (list? content)))

    ;; Test Anthropic image processing
    (test-case "anthropic image content processing"
      (define config (get-provider-config 'anthropic))
      (define format-fn (provider-config-format-request-fn config))

      ;; Test with base64 image data URL
      (define image-msg
        (hash 'role "user"
              'content (list "Describe this image:"
                            '(image ((url "data:image/jpeg;base64,/9j/4AAQSkZJRgABAQEAYABgAAD"))))))
      
      (define request (format-fn (list image-msg) "You are helpful" "claude-3-opus-20240229"))
      (check-true (hash? request))
      (check-true (hash-has-key? request 'messages))
      (define messages (hash-ref request 'messages))
      (check-true (> (length messages) 0)))

    ;; Test different provider response formats
    (test-case "provider-specific response formats"
      ;; Test Google's response format
      (define google-config (get-provider-config 'google))
      (define google-parse (provider-config-parse-response-fn google-config))
      (define google-response
        (hash 'candidates
              (list (hash 'content
                         (hash 'parts (list (hash 'text "Google response")))))))
      (check-equal? (google-parse google-response) (list (hash 'text "Google response")))

      ;; Test Cohere's response format
      (define cohere-config (get-provider-config 'cohere))
      (define cohere-parse (provider-config-parse-response-fn cohere-config))
      (define cohere-response (hash 'text "Cohere response"))
      (check-equal? (cohere-parse cohere-response) "Cohere response")

      ;; Test Together's response format  
      (define together-config (get-provider-config 'together))
      (define together-parse (provider-config-parse-response-fn together-config))
      (define together-response
        (hash 'choices (list (hash 'message (hash 'content "Together response")))))
      (check-equal? (together-parse together-response) "Together response"))

    ;; Test all provider request formatting
    (test-case "provider request formatting validation"
      (define test-messages (list (hash 'role "user" 'content "Hello")))
      (define system-msg "You are helpful")
      (define test-model "test-model")

      (for ([provider '(openai anthropic google cohere mistral together
                        perplexity nomic ai21 stability deepinfra ollama
                        lemonfox-ai moonshot siliconflow deepbricks voyage novita)])
        (define config (get-provider-config provider))
        (define format-fn (provider-config-format-request-fn config))
        (check-not-exn (λ () (format-fn test-messages system-msg test-model))
                       (format "Provider ~a request formatting should work" provider))
        (define request (format-fn test-messages system-msg test-model))
        (check-true (hash? request))))

    ;; Test provider streaming support
    (test-case "provider streaming support validation"
      (define streaming-providers
        '(openai azure-openai anthropic google cohere mistral together
          perplexity ai21 deepinfra ollama lemonfox-ai moonshot deepbricks voyage novita))
      
      (for ([provider streaming-providers])
        (define config (get-provider-config provider))
        (check-true (provider-config-supports-streaming? config)
                    (format "Provider ~a should support streaming" provider)))

      ;; Test non-streaming providers
      (for ([provider '(nomic stability siliconflow)])
        (define config (get-provider-config provider))
        (check-false (provider-config-supports-streaming? config)
                     (format "Provider ~a should not support streaming" provider))))

    ;; Test token counting functions for all providers
    (test-case "token counting across all providers"
      (define test-texts '("" "Hello" "This is a longer text with more tokens"))
      
      (for ([provider '(openai anthropic google cohere mistral)])
        (define config (get-provider-config provider))
        (define token-counter (provider-config-token-counter config))
        
        (check-equal? (token-counter "") 0)
        (check-true (> (token-counter "Hello") 0))
        (check-true (> (token-counter "This is a longer text with more tokens")
                       (token-counter "Hello")))))

    ;; Test provider capability validation
    (test-case "provider capabilities comprehensive check"
      ;; Vision capabilities - check if feature exists in list
      (define vision-providers '(openai anthropic google stability siliconflow))
      (for ([provider vision-providers])
        (define features (get-provider-features provider))
        (check-true (if (member 'vision features) #t #f)
                    (format "Provider ~a should have vision capability, got features: ~a" provider features)))

      ;; Embedding capabilities  
      (check-true (if (member 'embedding (get-provider-features 'openai)) #t #f))
      (check-true (if (member 'embedding (get-provider-features 'nomic)) #t #f))
      
      ;; Function calling capabilities
      (check-true (if (member 'function-calling (get-provider-features 'openai)) #t #f))
      (check-true (if (member 'function-calling (get-provider-features 'azure-openai)) #t #f)))

    ;; Test edge cases in model validation
    (test-case "comprehensive model validation"
      ;; Test with various model formats
      (check-false (valid-model? 'openai ""))
      (check-false (valid-model? 'openai "   ")) ; whitespace
      (check-false (valid-model? 'openai "UPPERCASE-MODEL"))
      
      ;; Test with very long model names
      (define long-model (make-string 1000 #\a))
      (check-false (valid-model? 'openai long-model))
      
      ;; Test with special characters
      (check-false (valid-model? 'openai "model-with-@-symbol"))
      (check-false (valid-model? 'openai "model/with/slashes")))

    ;; Test provider configuration immutability
    (test-case "provider configuration consistency"
      (define config1 (get-provider-config 'openai))
      (define config2 (get-provider-config 'openai))
      
      ;; Configs should be structurally equal
      (check-equal? (provider-config-endpoint config1)
                    (provider-config-endpoint config2))
      (check-equal? (provider-config-api-key-env config1)
                    (provider-config-api-key-env config2)))

    ;; Test complex message scenarios
    (test-case "complex message handling scenarios"
      (define config (get-provider-config 'openai))
      (define format-fn (provider-config-format-request-fn config))
      
      ;; Test with mixed content types
      (define complex-messages
        (list (hash 'role "user" 'content "Start")
              (hash 'role "assistant" 'content "Response")
              (hash 'role "user" 'content (list "Text and " '(image ((url "test.jpg")))))))
      
      (check-not-exn (λ () (format-fn complex-messages "System" "gpt-4")))
      
      ;; Test with number content (edge case)
      (define numeric-messages
        (list (hash 'role "user" 'content 42)
              (hash 'role "assistant" 'content '(1 2 3))))
      
      (check-not-exn (λ () (format-fn numeric-messages "System" "gpt-4"))))))

;; Run the comprehensive tests
(run-tests providers-comprehensive-tests)
