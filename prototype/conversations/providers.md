context>>>
system: You are an expert racket lang developer.
llm-api: ../src/llm-api.rkt
llm-providers: ../src/llm-providers.rkt
racket-guide: ../../atom-ethics/RACKET-GUIDE.md
llm-ref: <<< code2prompt /Users/anuna-01/Code/gateway/src/providers --json

user>>>

List all the LLM API providers in;

/Code/gateway/src/providers

ai>>>
Based on the provided source code, here is a list of all LLM API providers implemented in the gateway:

1. AI21 
2. Anthropic
3. Anyscale
4. Azure OpenAI
5. Azure AI Inference
6. Bedrock (AWS)
7. Cerebras
8. Cohere 
9. DashScope
10. DeepInfra
11. Deepbricks
12. Deepseek
13. Fireworks AI
14. Google (PaLM/Gemini)
15. Google Vertex AI
16. Groq
17. Hugging Face
18. Inference.net
19. Jina
20. Lambda
21. LemonFox AI
22. LingYi
23. Mistral AI
24. Moonshot
25. MonsterAPI
26. Nomic
27. Novita AI
28. Ollama
29. OpenAI
30. OpenRouter
31. Palm
32. Perplexity AI
33. Predibase
34. Reka AI
35. SambaNova
36. Segmind
37. SiliconFlow
38. Stability AI
39. Together AI
40. Triton
41. Upstage
42. Voyage
43. Workers AI
44. Zhipu

These providers offer various AI capabilities including:
- Chat completions
- Text completions 
- Embeddings
- Image generation
- Speech synthesis
- Audio transcription
- Translation

Each provider implements specific configurations, API endpoints, and response transformations to provide a unified interface through the gateway.

user>>>

Let's update our provider config - lets introduce model types as a field, based on I/O. What do you think is a good approach here?

{{llm-providers}}

Think before you implement.


ai>>>
For categorizing model types based on I/O, we should consider the main types of AI models and their input/output characteristics. Here's a suggested approach:

1. First, let's define the main model types as an enumeration:

```racket
(define model-types
  '(text-to-text       ; Traditional LLMs (input: text, output: text)
    text-to-image      ; Image generation (input: text, output: image)
    image-to-text      ; Image understanding (input: image, output: text)
    text-to-speech     ; TTS (input: text, output: audio)
    speech-to-text     ; STT (input: audio, output: text)
    embedding          ; Text embeddings (input: text, output: vector)
    multimodal))       ; Multiple input/output types

```

2. Add model type information to our provider-config struct:

```racket
(struct provider-config (endpoint 
                        api-key-env 
                        headers-fn 
                        format-fn 
                        parse-fn
                        [supported-types #:auto]) ; New field for supported model types
  #:transparent)
```

3. Create a model-capability mapping:

```racket
(define model-capabilities
  (hash
   ;; OpenAI
   "gpt-4" '(text-to-text)
   "gpt-4-vision" '(text-to-text image-to-text multimodal)
   "dall-e-3" '(text-to-image)
   "whisper-1" '(speech-to-text)
   "text-embedding-3-small" '(embedding)
   
   ;; Anthropic
   "claude-3-opus" '(text-to-text image-to-text multimodal)
   "claude-3-sonnet" '(text-to-text image-to-text multimodal)
   
   ;; Stability AI
   "stable-diffusion-xl-1024-v1-0" '(text-to-image)
   
   ;; Nomic
   "nomic-embed-text-v1" '(embedding)
   
   ;; etc...
   ))
```

4. Update the provider-models structure to include capability information:

```racket
(define provider-model-info
  (hash 
   'openai 
   (hash
    'models '("gpt-4" "gpt-4-vision" "dall-e-3" "whisper-1")
    'capabilities '(text-to-text image-to-text text-to-image speech-to-text embedding))
   
   'anthropic
   (hash
    'models '("claude-3-opus" "claude-3-sonnet" "claude-3-haiku")
    'capabilities '(text-to-text image-to-text multimodal))
   
   'stability
   (hash
    'models '("stable-diffusion-xl-1024-v1-0")
    'capabilities '(text-to-image))
   
   ;; etc...
   ))
```

5. Add helper functions:

```racket
;; Get supported capabilities for a specific model
(define/contract (get-model-capabilities model)
  (-> string? (listof symbol?))
  (hash-ref model-capabilities model '()))

;; Get all models supporting a specific capability
(define/contract (get-models-by-capability provider capability)
  (-> symbol? symbol? (listof string?))
  (filter 
   (λ (model)
     (member capability (get-model-capabilities model)))
   (get-available-models provider)))

;; Check if a provider supports a capability
(define/contract (provider-supports-capability? provider capability)
  (-> symbol? symbol? boolean?)
  (member capability 
          (hash-ref (hash-ref provider-model-info provider)
                   'capabilities)))
```

This structure allows us to:
1. Clearly define what each model can do
2. Query models by capability
3. Validate that requests match model capabilities
4. Group similar models across providers
5. Better route requests to appropriate models

We could then update the validation logic to ensure the requested operation matches the model's capabilities:

```racket
(define/contract (validate-model-capability model capability)
  (-> string? symbol? void?)
  (unless (member capability (get-model-capabilities model))
    (raise-argument-error 
     'validate-model-capability
     (format "model ~a does not support capability ~a" 
             model capability)
     capability)))
```

This design makes it easier to:
- Route requests to appropriate models
- Validate requests against model capabilities
- Switch between models with similar capabilities
- Document model functionality
- Group models by capability

Would you like me to show how to integrate this into the existing codebase?

user>>>

That's great, let's refactor llm-providers to add this field;

{{llm-providers}}

Follow this coding style;

{{racket-guide}}


ai>>>
I'll help refactor the provider-config struct to include model types. Here's how we can start:

```racket
;; First, let's define the model types as an enumeration using symbols
(define model-types
  '(chat           ; Chat completion models
    completion     ; Text completion models
    embedding      ; Text embedding models
    image          ; Image generation/editing
    audio          ; Audio processing (speech-to-text, text-to-speech)
    multimodal))   ; Models handling multiple input/output types

;; Update the provider-config struct to include supported types
(struct provider-config (endpoint 
                        api-key-env 
                        headers-fn 
                        format-fn 
                        parse-fn
                        [model-types #:auto]) ; New field for supported model types
  #:transparent)

;; Update the make-provider-config function
(define/contract (make-provider-config endpoint 
                                     api-key-env 
                                     headers-fn 
                                     format-fn 
                                     parse-fn
                                     [types '(chat)])
  (->* (string? string? 
        (-> string? (listof string?))
        (-> (listof hash?) string? string? hash?)
        (-> hash? any/c))
       ((listof symbol?))
       provider-config?)
  (provider-config endpoint api-key-env headers-fn format-fn parse-fn types))

;; Model capabilities mapping
(define model-capabilities
  (hash
   ;; OpenAI models
   "gpt-4" '(chat)
   "gpt-4-vision-preview" '(chat multimodal)
   "gpt-3.5-turbo" '(chat)
   "text-embedding-ada-002" '(embedding)
   "dall-e-3" '(image)
   "whisper-1" '(audio)
   
   ;; Anthropic models
   "claude-3-opus-20240229" '(chat multimodal)
   "claude-3-sonnet-20240229" '(chat multimodal)
   
   ;; Stability models
   "stable-diffusion-xl-1024-v1-0" '(image)
   
   ;; Nomic models
   "nomic-embed-text-v1" '(embedding)))

;; Then update provider-configs to include model types
(define provider-configs
  (hash
   'openai
   (make-provider-config
    "https://api.openai.com/v1/chat/completions"
    "OPENAI_API_KEY"
    (λ (api-key)
      (list "Content-Type: application/json"
            (format "Authorization: Bearer ~a" api-key)))
    (λ (messages system-message model)
      (hash 'model (or model "gpt-4")
            'messages (cons (hash 'role "system"
                                'content system-message)
                          messages)))
    (λ (response)
      (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content))
    '(chat multimodal embedding image audio)) ; Supported types

   'anthropic
   (make-provider-config
    "https://api.anthropic.com/v1/messages"
    "ANTHROPIC_API_KEY"
    (λ (api-key)
      (list "Content-Type: application/json"
            (format "x-api-key: ~a" api-key)))
    (λ (messages system-message model)
      (hash 'model (or model "claude-3-opus-20240229")
            'messages messages
            'system system-message))
    (λ (response)
      (hash-ref (car (hash-ref response 'content)) 'text))
    '(chat multimodal)) ; Supported types

   ;; ... similar updates for other providers
   ))

;; Helper functions for working with model types

;; @brief Get supported types for a specific model
;; @param model The model identifier string
;; @returns List of supported type symbols
(define/contract (get-model-types model)
  (-> string? (listof symbol?))
  (hash-ref model-capabilities model '()))

;; @brief Check if a model supports a specific type
;; @param model The model identifier string
;; @param type The type to check
;; @returns Boolean indicating support
(define/contract (model-supports-type? model type)
  (-> string? symbol? boolean?)
  (member type (get-model-types model)))

;; @brief Get all models supporting a specific type for a provider
;; @param provider The provider symbol
;; @param type The desired model type
;; @returns List of model strings supporting the type
(define/contract (get-models-by-type provider type)
  (-> symbol? symbol? (listof string?))
  (filter 
   (λ (model)
     (model-supports-type? model type))
   (get-available-models provider)))

;; Update validate-urn to check model type compatibility
(define/contract (validate-urn llm-urn)
  (-> llm-urn? void?)
  (define provider (llm-urn-provider llm-urn))
  (define model (llm-urn-model llm-urn))
  
  (unless (hash-has-key? provider-configs provider)
    (raise-argument-error 
     'validate-urn
     (format "supported provider (~a)"
             (string-join 
              (map symbol->string (hash-keys provider-configs)) 
              ", "))
     provider))
  
  (when (and model (not (valid-model? provider model)))
    (raise-argument-error 
     'validate-urn
     (format "supported model for provider ~a (~a)"
             provider
             (string-join (get-available-models provider) ", "))
     model))
    
  (when (and model (empty? (get-model-types model)))
    (raise-argument-error
     'validate-urn
     (format "model ~a has no defined capabilities" model)
     model)))
```

Would you like me to continue with updating the remaining provider configurations and adding more test cases?

user>>>

Provide a complete implementation of model-capabilities for


(define provider-models
  (hash 
   'openai '("gpt-4" "gpt-4-turbo-preview" "gpt-3.5-turbo")
   'azure-openai '("gpt-4" "gpt-35-turbo" "gpt-4-turbo")
   'anyscale '("mistral-7b-instruct" "llama-2-70b-chat" "codellama-34b-instruct")
   'google '("gemini-pro" "gemini-pro-vision" "chat-bison")
   'anthropic '("claude-3-opus-20240229" "claude-3-sonnet-20240229" "claude-3-haiku-20240229")
   'cohere '("command" "command-light" "command-nightly")
   'together '("mistral-8x7b-instruct-v0.1" "llama-2-70b-chat" "yi-34b-chat")
   'perplexity '("mixtral-8x7b-instruct" "codellama-34b-instruct" "sonar-small-chat")
   'mistral '("mistral-tiny" "mistral-small" "mistral-medium" "mistral-large")
   'nomic '("nomic-embed-text-v1" "nomic-embed-text-v1.5")
   'ai21 '("j2-ultra" "j2-mid" "j2-light")
   'stability '("stable-diffusion-xl-1024-v1-0" "stable-diffusion-xl-1024-v1-1")
   'deepinfra '("meta-llama/Llama-2-70b-chat-hf" 
                "mistralai/Mixtral-8x7B-Instruct-v0.1" 
                "codellama/CodeLlama-34b-Instruct-hf")
   'ollama '("llama2" "mistral" "codellama" "neural-chat" "gemma")
   'lemonfox-ai '("llama-8b-chat" "llama-70b-chat" "mixtral-chat")
   'novita '("gpt-4" "gpt-3.5-turbo")))




ai>>>
Here's a complete implementation of model-capabilities mapping for all the models:

```racket
(define model-capabilities
  (hash
   ;; OpenAI models
   "gpt-4" '(chat)
   "gpt-4-turbo-preview" '(chat)
   "gpt-3.5-turbo" '(chat)
   
   ;; Azure OpenAI models
   "gpt-35-turbo" '(chat)
   "gpt-4-turbo" '(chat)
   
   ;; Anyscale models
   "mistral-7b-instruct" '(chat)
   "llama-2-70b-chat" '(chat)
   "codellama-34b-instruct" '(chat completion)
   
   ;; Google models
   "gemini-pro" '(chat)
   "gemini-pro-vision" '(chat multimodal)
   "chat-bison" '(chat)
   
   ;; Anthropic models
   "claude-3-opus-20240229" '(chat multimodal)
   "claude-3-sonnet-20240229" '(chat multimodal)
   "claude-3-haiku-20240229" '(chat)
   
   ;; Cohere models
   "command" '(chat completion)
   "command-light" '(chat completion)
   "command-nightly" '(chat completion)
   
   ;; Together models
   "mistral-8x7b-instruct-v0.1" '(chat)
   "llama-2-70b-chat" '(chat)
   "yi-34b-chat" '(chat)
   
   ;; Perplexity models
   "mixtral-8x7b-instruct" '(chat)
   "codellama-34b-instruct" '(chat completion)
   "sonar-small-chat" '(chat)
   
   ;; Mistral models
   "mistral-tiny" '(chat)
   "mistral-small" '(chat)
   "mistral-medium" '(chat)
   "mistral-large" '(chat)
   
   ;; Nomic models
   "nomic-embed-text-v1" '(embedding)
   "nomic-embed-text-v1.5" '(embedding)
   
   ;; AI21 models
   "j2-ultra" '(chat completion)
   "j2-mid" '(chat completion)
   "j2-light" '(chat completion)
   
   ;; Stability models
   "stable-diffusion-xl-1024-v1-0" '(image)
   "stable-diffusion-xl-1024-v1-1" '(image)
   
   ;; DeepInfra models
   "meta-llama/Llama-2-70b-chat-hf" '(chat)
   "mistralai/Mixtral-8x7B-Instruct-v0.1" '(chat)
   "codellama/CodeLlama-34b-Instruct-hf" '(chat completion)
   
   ;; Ollama models
   "llama2" '(chat completion)
   "mistral" '(chat)
   "codellama" '(chat completion)
   "neural-chat" '(chat)
   "gemma" '(chat)
   
   ;; LemonFox AI models
   "llama-8b-chat" '(chat)
   "llama-70b-chat" '(chat)
   "mixtral-chat" '(chat)
   
   ;; Novita models (OpenAI compatible)
   "gpt-4" '(chat)
   "gpt-3.5-turbo" '(chat)))
```

This mapping includes:
1. Chat capabilities for all conversation models
2. Completion capabilities for code-focused models
3. Multimodal capabilities for models that handle multiple input types
4. Image capabilities for image generation models
5. Embedding capabilities for embedding models

Each model is mapped to a list of its supported capabilities from our defined model-types:
```racket
(define model-types
  '(chat           ; Chat completion models
    completion     ; Text completion models
    embedding      ; Text embedding models
    image          ; Image generation/editing
    audio          ; Audio processing (speech-to-text, text-to-speech)
    multimodal))   ; Models handling multiple input/output types
```

This mapping allows us to:
1. Query model capabilities
2. Validate model usage
3. Filter models by capability
4. Route requests to appropriate models based on task requirements

user>>>

please refactor, using these more explicit types;

(define model-types
  '(text-to-text       ; Traditional LLMs (input: text, output: text)
    text-to-image      ; Image generation (input: text, output: image)
    image-to-text      ; Image understanding (input: image, output: text)
    text-to-speech     ; TTS (input: text, output: audio)
    speech-to-text     ; STT (input: audio, output: text)
    embedding          ; Text embeddings (input: text, output: vector)
    multimodal))       ; Multiple input/output types


ai>>>
Here's the refactored model-capabilities using the more explicit I/O-based types:

```racket
(define model-capabilities
  (hash
   ;; OpenAI models
   "gpt-4" '(text-to-text)
   "gpt-4-turbo-preview" '(text-to-text)
   "gpt-3.5-turbo" '(text-to-text)
   
   ;; Azure OpenAI models
   "gpt-35-turbo" '(text-to-text)
   "gpt-4-turbo" '(text-to-text)
   
   ;; Anyscale models
   "mistral-7b-instruct" '(text-to-text)
   "llama-2-70b-chat" '(text-to-text)
   "codellama-34b-instruct" '(text-to-text)
   
   ;; Google models
   "gemini-pro" '(text-to-text)
   "gemini-pro-vision" '(text-to-text image-to-text multimodal)
   "chat-bison" '(text-to-text)
   
   ;; Anthropic models
   "claude-3-opus-20240229" '(text-to-text image-to-text multimodal)
   "claude-3-sonnet-20240229" '(text-to-text image-to-text multimodal)
   "claude-3-haiku-20240229" '(text-to-text)
   
   ;; Cohere models
   "command" '(text-to-text)
   "command-light" '(text-to-text)
   "command-nightly" '(text-to-text)
   
   ;; Together models
   "mistral-8x7b-instruct-v0.1" '(text-to-text)
   "llama-2-70b-chat" '(text-to-text)
   "yi-34b-chat" '(text-to-text)
   
   ;; Perplexity models
   "mixtral-8x7b-instruct" '(text-to-text)
   "codellama-34b-instruct" '(text-to-text)
   "sonar-small-chat" '(text-to-text)
   
   ;; Mistral models
   "mistral-tiny" '(text-to-text)
   "mistral-small" '(text-to-text)
   "mistral-medium" '(text-to-text)
   "mistral-large" '(text-to-text)
   
   ;; Nomic models (embeddings)
   "nomic-embed-text-v1" '(embedding)
   "nomic-embed-text-v1.5" '(embedding)
   
   ;; AI21 models
   "j2-ultra" '(text-to-text)
   "j2-mid" '(text-to-text)
   "j2-light" '(text-to-text)
   
   ;; Stability models (image generation)
   "stable-diffusion-xl-1024-v1-0" '(text-to-image)
   "stable-diffusion-xl-1024-v1-1" '(text-to-image)
   
   ;; DeepInfra models
   "meta-llama/Llama-2-70b-chat-hf" '(text-to-text)
   "mistralai/Mixtral-8x7B-Instruct-v0.1" '(text-to-text)
   "codellama/CodeLlama-34b-Instruct-hf" '(text-to-text)
   
   ;; Ollama models
   "llama2" '(text-to-text)
   "mistral" '(text-to-text)
   "codellama" '(text-to-text)
   "neural-chat" '(text-to-text)
   "gemma" '(text-to-text)
   
   ;; LemonFox AI models
   "llama-8b-chat" '(text-to-text)
   "llama-70b-chat" '(text-to-text)
   "mixtral-chat" '(text-to-text)
   
   ;; Novita models (OpenAI compatible)
   "gpt-4" '(text-to-text)
   "gpt-3.5-turbo" '(text-to-text)))
```

Key changes:
1. Changed 'chat' and 'completion' to more explicit 'text-to-text'
2. Changed 'image' to 'text-to-image' for image generation models
3. Added 'image-to-text' capability for vision models
4. Kept 'embedding' as is since it's already I/O explicit
5. Retained 'multimodal' for models handling multiple input/output types
6. Models like Claude-3 and Gemini Pro Vision now explicitly show both text-to-text and image-to-text capabilities

This I/O-based typing system makes it clearer what kind of inputs each model accepts and what outputs it produces, making it easier to:
1. Route requests appropriately
2. Validate input types
3. Handle output processing
4. Select models based on specific I/O requirements

user>>>

What do you think of my approach in llm-providers.rkt?

{{llm-providers}}

Is there any other considerations I should make here?



ai>>>
Your implementation is solid, but here are several considerations and potential improvements:

1. **Provider Versioning**:
```racket
(struct provider-config (endpoint 
                        api-key-env 
                        headers-fn 
                        format-fn 
                        parse-fn
                        [model-types #:auto]
                        [api-version #:auto]) ; Add API version tracking
  #:transparent)
```

2. **Rate Limiting Information**:
```racket
(struct provider-rate-limits
  (requests-per-minute
   tokens-per-minute
   concurrent-requests)
  #:transparent)

(struct provider-config (endpoint 
                        api-key-env 
                        headers-fn 
                        format-fn 
                        parse-fn
                        [model-types #:auto]
                        [rate-limits #:auto])
  #:transparent)
```

3. **Model Context Windows**:
```racket
(define model-context-windows
  (hash
   "gpt-4" 8192
   "gpt-4-turbo-preview" 128000
   "gpt-3.5-turbo" 16385
   "claude-3-opus-20240229" 200000
   ; etc
   ))
```

4. **Error Handling Types**:
```racket
(define error-types
  '(rate-limit-error
    authentication-error
    validation-error
    context-length-error
    timeout-error
    api-error))

(struct provider-error
  (type message details)
  #:transparent)
```

5. **Input/Output Types**:
```racket
(struct model-io
  (input-types    ; list of supported input types
   output-types   ; list of supported output types
   max-input-size ; maximum input size in tokens/bytes
   max-output-size) ; maximum output size in tokens/bytes
  #:transparent)
```

6. **Pricing Information**:
```racket
(struct model-pricing
  (input-price  ; price per 1K tokens for input
   output-price ; price per 1K tokens for output
   currency)    ; USD, EUR, etc
  #:transparent)
```

7. **Model Metadata**:
```racket
(struct model-metadata
  (name
   provider
   capabilities
   context-window
   pricing
   io-specs
   release-date
   deprecated?)
  #:transparent)
```

8. **Response Streaming Support**:
```racket
(struct provider-config (endpoint 
                        api-key-env 
                        headers-fn 
                        format-fn 
                        parse-fn
                        [model-types #:auto]
                        [supports-streaming? #:auto])
  #:transparent)
```

9. **Provider Features**:
```racket
(define provider-features
  (hash
   'openai '(streaming function-calling vision tools)
   'anthropic '(streaming vision tools)
   ; etc
   ))
```

10. **Model Families**:
```racket
(define model-families
  (hash
   'gpt (list "gpt-4" "gpt-4-turbo-preview" "gpt-3.5-turbo")
   'claude (list "claude-3-opus-20240229" "claude-3-sonnet-20240229")
   'mistral (list "mistral-tiny" "mistral-small" "mistral-medium")
   ; etc
   ))
```

11. **Input Validation Functions**:
```racket
(define/contract (validate-input content type)
  (-> any/c symbol? boolean?)
  (case type
    [(text) (string? content)]
    [(image) (bytes? content)]
    [(audio) (bytes? content)]
    [else #f]))
```

12. **Token Counting**:
```racket
(struct provider-config (endpoint 
                        api-key-env 
                        headers-fn 
                        format-fn 
                        parse-fn
                        [model-types #:auto]
                        [token-counter (-> string? exact-nonnegative-integer?)])
  #:transparent)
```

Would you like me to elaborate on any of these suggestions or provide more detailed implementations?

user>>>

Those are all fantastic suggestions. Please provide a full implementation based on these suggestions.


ai>>>
I'll help create a comprehensive implementation incorporating these suggestions. Let's break this down into multiple files for better organization:

1. First, let's create the base types and structures (`llm-types.rkt`):

```racket
#lang racket

(provide (all-defined-out))

;; Base I/O types
(define model-types
  '(text-to-text       ; Traditional LLMs (input: text, output: text)
    text-to-image      ; Image generation (input: text, output: image)
    image-to-text      ; Image understanding (input: image, output: text)
    text-to-speech     ; TTS (input: text, output: audio)
    speech-to-text     ; STT (input: audio, output: text)
    embedding          ; Text embeddings (input: text, output: vector)
    multimodal))       ; Multiple input/output types

;; Error types for consistent error handling
(define error-types
  '(rate-limit-error
    authentication-error
    validation-error
    context-length-error
    timeout-error
    api-error))

;; Provider features
(define provider-features
  '(streaming          ; Supports streaming responses
    function-calling   ; Supports function calling
    vision            ; Supports image input
    tools             ; Supports tool use
    fine-tuning       ; Supports model fine-tuning
    embedding))       ; Supports text embeddings

;; Basic structures
(struct llm-urn (provider model) #:transparent)
(struct provider-error (type message details) #:transparent)
(struct model-io (input-types output-types max-input-size max-output-size) #:transparent)
(struct model-pricing (input-price output-price currency) #:transparent)
(struct provider-rate-limits (requests-per-minute tokens-per-minute concurrent-requests) #:transparent)

;; Comprehensive model metadata
(struct model-metadata (name
                       provider
                       capabilities
                       context-window
                       pricing
                       io-specs
                       release-date
                       deprecated?
                       version)
  #:transparent)

;; Enhanced provider configuration
(struct provider-config (endpoint 
                        api-key-env 
                        headers-fn 
                        format-fn 
                        parse-fn
                        [model-types #:auto]
                        [api-version #:auto]
                        [rate-limits #:auto]
                        [supports-streaming? #:auto]
                        [token-counter #:auto]
                        [features #:auto])
  #:transparent)

;; Input validation predicates
(define (valid-text? content)
  (and (string? content) (not (string=? content ""))))

(define (valid-image? content)
  (bytes? content))

(define (valid-audio? content)
  (bytes? content))

(define (valid-embedding? content)
  (and (vector? content) (> (vector-length content) 0)))

;; Type validation
(define/contract (validate-input content type)
  (-> any/c symbol? boolean?)
  (case type
    [(text) (valid-text? content)]
    [(image) (valid-image? content)]
    [(audio) (valid-audio? content)]
    [(embedding) (valid-embedding? content)]
    [else #f]))
```

2. Let's create a model capabilities mapping (`llm-models.rkt`):

```racket
#lang racket

(require "llm-types.rkt")

(provide (all-defined-out))

;; Model context windows
(define model-context-windows
  (hash
   "gpt-4" 8192
   "gpt-4-turbo-preview" 128000
   "gpt-3.5-turbo" 16385
   "claude-3-opus-20240229" 200000
   "claude-3-sonnet-20240229" 200000
   "claude-3-haiku-20240229" 200000
   "gemini-pro" 32768
   "gemini-pro-vision" 32768
   "mistral-medium" 32768
   "mistral-large" 32768))

;; Model pricing (per 1K tokens)
(define model-pricing-table
  (hash
   "gpt-4" (model-pricing 0.03 0.06 'USD)
   "gpt-4-turbo-preview" (model-pricing 0.01 0.03 'USD)
   "gpt-3.5-turbo" (model-pricing 0.0005 0.0015 'USD)
   "claude-3-opus-20240229" (model-pricing 0.015 0.075 'USD)
   "claude-3-sonnet-20240229" (model-pricing 0.003 0.015 'USD)
   "claude-3-haiku-20240229" (model-pricing 0.00025 0.00125 'USD)))

;; Model families for grouping related models
(define model-families
  (hash
   'gpt (list "gpt-4" "gpt-4-turbo-preview" "gpt-3.5-turbo")
   'claude (list "claude-3-opus-20240229" "claude-3-sonnet-20240229" "claude-3-haiku-20240229")
   'gemini (list "gemini-pro" "gemini-pro-vision")
   'mistral (list "mistral-tiny" "mistral-small" "mistral-medium" "mistral-large")
   'llama (list "llama2" "llama-2-70b-chat" "codellama")))

;; Model capabilities mapping
(define model-capabilities
  (hash
   ;; OpenAI models
   "gpt-4" (model-metadata
            "gpt-4"
            'openai
            '(text-to-text)
            8192
            (hash-ref model-pricing-table "gpt-4")
            (model-io '(text) '(text) 8192 8192)
            "2023-03-14"
            #f
            "1.0")
   
   "gpt-4-turbo-preview" (model-metadata
                         "gpt-4-turbo-preview"
                         'openai
                         '(text-to-text)
                         128000
                         (hash-ref model-pricing-table "gpt-4-turbo-preview")
                         (model-io '(text) '(text) 128000 128000)
                         "2024-01-25"
                         #f
                         "1.0")
   
   ;; Anthropic models
   "claude-3-opus-20240229" (model-metadata
                            "claude-3-opus-20240229"
                            'anthropic
                            '(text-to-text image-to-text multimodal)
                            200000
                            (hash-ref model-pricing-table "claude-3-opus-20240229")
                            (model-io '(text image) '(text) 200000 200000)
                            "2024-02-29"
                            #f
                            "3.0")))
```

3. Create provider configurations (`llm-providers.rkt`):

```racket
#lang racket

(require "llm-types.rkt"
         "llm-models.rkt")

(provide (all-defined-out))

;; Provider rate limits
(define provider-rate-limits-table
  (hash
   'openai (provider-rate-limits 3500 250000 50)
   'anthropic (provider-rate-limits 5000 300000 100)
   'google (provider-rate-limits 3000 250000 50)))

;; Provider features
(define provider-features-table
  (hash
   'openai '(streaming function-calling vision tools fine-tuning embedding)
   'anthropic '(streaming vision tools)
   'google '(streaming vision tools)
   'mistral '(streaming)
   'nomic '(embedding)))

;; Provider configurations
(define provider-configs
  (hash
   'openai
   (provider-config
    "https://api.openai.com/v1/chat/completions"
    "OPENAI_API_KEY"
    (λ (api-key)
      (list "Content-Type: application/json"
            (format "Authorization: Bearer ~a" api-key)))
    (λ (messages system-message model)
      (hash 'model (or model "gpt-4")
            'messages (cons (hash 'role "system"
                                'content system-message)
                          messages)))
    (λ (response)
      (hash-ref (hash-ref (car (hash-ref response 'choices)) 'message) 'content))
    '(text-to-text multimodal)
    "2024-01"
    (hash-ref provider-rate-limits-table 'openai)
    #t
    tiktoken-count
    (hash-ref provider-features-table 'openai))))
```

4. Create utility functions (`llm-utils.rkt`):

```racket
#lang racket

(require "llm-types.rkt"
         "llm-models.rkt"
         "llm-providers.rkt")

(provide (all-defined-out))

;; @brief Parse a LLM URN string into a structured representation
(define/contract (parse-llm-urn urn-string)
  (-> string? llm-urn?)
  (match (string-split urn-string ":")
    [(list "llm" provider model) 
     (llm-urn (string->symbol provider) model)]
    [_ (raise-argument-error 'parse-llm-urn
                            "URN in format 'llm:provider:model'"
                            urn-string)]))

;; @brief Get supported types for a specific model
(define/contract (get-model-types model)
  (-> string? (listof symbol?))
  (define metadata (hash-ref model-capabilities model #f))
  (if metadata
      (model-metadata-capabilities metadata)
      '()))

;; @brief Check if a model supports a specific type
(define/contract (model-supports-type? model type)
  (-> string? symbol? boolean?)
  (member type (get-model-types model)))

;; @brief Get pricing for a specific model
(define/contract (get-model-pricing model)
  (-> string? (or/c model-pricing? #f))
  (define metadata (hash-ref model-capabilities model #f))
  (and metadata (model-metadata-pricing metadata)))

;; @brief Calculate estimated cost for a request
(define/contract (estimate-cost model input-tokens output-tokens)
  (-> string? exact-nonnegative-integer? exact-nonnegative-integer? (or/c real? #f))
  (define pricing (get-model-pricing model))
  (and pricing
       (+ (* (model-pricing-input-price pricing) (/ input-tokens 1000))
          (* (model-pricing-output-price pricing) (/ output-tokens 1000)))))
```

5. Create tests (`llm-tests.rkt`):

```racket
#lang racket

(require rackunit
         "llm-types.rkt"
         "llm-models.rkt"
         "llm-providers.rkt"
         "llm-utils.rkt")

(module+ test
  (test-case "URN parsing"
    (define urn (parse-llm-urn "llm:openai:gpt-4"))
    (check-equal? (llm-urn-provider urn) 'openai)
    (check-equal? (llm-urn-model urn) "gpt-4"))
  
  (test-case "Model capabilities"
    (check-true (model-supports-type? "gpt-4" 'text-to-text))
    (check-true (model-supports-type? "claude-3-opus-20240229" 'multimodal))
    (check-false (model-supports-type? "gpt-4" 'image-to-text)))
  
  (test-case "Pricing calculation"
    (define cost (estimate-cost "gpt-4" 1000 500))
    (check-= cost (+ (* 0.03) (* 0.06 0.5)) 0.001))
  
  (test-case "Input validation"
    (check-true (validate-input "hello" 'text))
    (check-false (validate-input "" 'text))
    (check-true (validate-input #"image-data" 'image))
    (check-false (validate-input "not-bytes" 'image))))
```

Would you like me to continue with more components or elaborate on any specific part?

user>>>
