#lang scribble/manual

@title[#:tag "llm-models"]{LLM Models Configuration}

@section{Overview}

This module provides configurations and metadata for various Language Learning Models (LLMs) and their providers.
It includes context window sizes, pricing information, model capabilities, and groupings.

@section{Configuration Tables}

@defthing[model-context-windows (hash/c string? exact-nonnegative-integer?)]{ 
Hash table mapping model names to their maximum context window sizes (in tokens).

Example:
@codeblock|{
(hash-ref model-context-windows "gpt-4") ; => 8192
(hash-ref model-context-windows "claude-3-opus-20240229") ; => 200000
}|
}

@defthing[model-pricing-table (hash/c string? model-pricing?)]{ 
Hash table containing pricing information for different models.
Prices are per 1K tokens for input and output.

Example:
@codeblock|{
(define gpt4-pricing (hash-ref model-pricing-table "gpt-4"))
(model-pricing-input-price gpt4-pricing) ; => 0.03
(model-pricing-output-price gpt4-pricing) ; => 0.06
(model-pricing-currency gpt4-pricing) ; => 'USD
}|
}

@defthing[provider-models (hash/c symbol? (listof string?))]{ 
Hash table mapping providers to their available models.

Example:
@codeblock|{
(hash-ref provider-models 'openai) 
; => '("gpt-4" "gpt-4-turbo-preview" "gpt-3.5-turbo")

(hash-ref provider-models 'anthropic)
; => '("claude-3-opus-20240229" "claude-3-sonnet-20240229" "claude-3-haiku-20240229")
}|
}

@defthing[model-capabilities (hash/c string? model-metadata?)]{ 
Hash table containing detailed metadata and capabilities for each model.

Example:
@codeblock|{
(define gpt4-metadata (hash-ref model-capabilities "gpt-4"))
(model-metadata-provider gpt4-metadata) ; => 'openai
(model-metadata-context-window gpt4-metadata) ; => 8192
(model-metadata-capabilities gpt4-metadata) ; => '(text-to-text)
}|
}

@defthing[model-families (hash/c symbol? (listof string?))]{ 
Hash table grouping related models into families.

Example:
@codeblock|{
(hash-ref model-families 'gpt)
; => '("gpt-4" "gpt-4-turbo-preview" "gpt-3.5-turbo")

(hash-ref model-families 'claude)
; => '("claude-3-opus-20240229" "claude-3-sonnet-20240229" "claude-3-haiku-20240229")
}|
}

@section{Helper Functions}

@defproc[(get-model-context-window [model-id string?]) 
         exact-nonnegative-integer?]{ 
Returns the context window size for the given model.
Raises @racket[exn:fail] if the model is not found.

Example:
@codeblock|{
(get-model-context-window "gpt-4") ; => 8192
(get-model-context-window "nonexistent-model") ; raises error
}|
}

@defproc[(get-model-pricing [model-id string?]) 
         model-pricing?]{ 
Returns the pricing information for the given model.
Raises @racket[exn:fail] if the model is not found.

Example:
@codeblock|{
(define pricing (get-model-pricing "gpt-4"))
(model-pricing-input-price pricing) ; => 0.03
(model-pricing-output-price pricing) ; => 0.06
}|
}

@section{Supported Models}

The module currently supports models from the following providers:

@itemlist[
  @item{OpenAI
    @itemlist[
      @item{GPT-4 (8,192 tokens)}
      @item{GPT-4 Turbo Preview (128,000 tokens)}
      @item{GPT-3.5 Turbo (16,385 tokens)}
    ]
  }
  @item{Anthropic
    @itemlist[
      @item{Claude 3 Opus (200,000 tokens)}
      @item{Claude 3 Sonnet (200,000 tokens)}
      @item{Claude 3 Haiku (200,000 tokens)}
    ]
  }
  @item{Google
    @itemlist[
      @item{Gemini Pro (32,768 tokens)}
      @item{Gemini Pro Vision (32,768 tokens)}
    ]
  }
  @item{Mistral
    @itemlist[
      @item{Mistral Tiny (32,768 tokens)}
      @item{Mistral Small (32,768 tokens)}
      @item{Mistral Medium (32,768 tokens)}
      @item{Mistral Large (32,768 tokens)}
    ]
  }
]