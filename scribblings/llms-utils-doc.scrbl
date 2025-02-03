#lang scribble/manual

@title[#:tag "llm-utils"]{LLM Utilities}

@section{Overview}

This module provides utility functions for working with LLM (Language Learning Model) URNs,
model capabilities, and cost estimation. It includes validation, parsing, and analysis tools
for LLM-related operations.

@section{URN Handling}

@defproc[(validate-urn [urn llm-urn?]) boolean?]{
Validates a LLM URN structure. Checks for:
@itemlist[
  @item{Valid llm-urn struct}
  @item{Valid URI syntax}
  @item{Correct "urn:llm:" prefix}
  @item{Existing provider in provider-configs}
  @item{Valid model for the provider (if model specified)}
]

@bold{Example:}
@codeblock|{
(validate-urn (llm-urn 'openai "gpt-4")) ; => #t
(validate-urn (llm-urn 'invalid "model")) ; => #f
}|
}

@defproc[(parse-llm-urn [urn-string string?]) llm-urn?]{
Parses a LLM URN string into a structured representation.
Raises an error if the input is not a valid LLM URN string.

@bold{Example:}
@codeblock|{
(parse-llm-urn "urn:llm:openai:gpt-4")
; => (llm-urn 'openai "gpt-4")

(parse-llm-urn "urn:llm:openai")
; => (llm-urn 'openai "")

(parse-llm-urn "invalid") 
; => raises error
}|
}

@section{Model Capabilities}

@defproc[(get-model-types [model string?]) (listof symbol?)]{
Returns a list of supported types for a specific model.
Returns an empty list if the model is not found.

@bold{Example:}
@codeblock|{
(get-model-types "gpt-4")
; => '(text-to-text)

(get-model-types "invalid-model")
; => '()
}|
}

@defproc[(model-supports-type? [model string?]
                              [type symbol?]) 
         boolean?]{
Checks if a model supports a specific capability type.

@bold{Example:}
@codeblock|{
(model-supports-type? "gpt-4" 'text-to-text)
; => #t

(model-supports-type? "gpt-4" 'invalid-type)
; => #f
}|
}

@section{Pricing and Cost Estimation}

@defproc[(get-model-pricing [model string?]) 
         (or/c model-pricing? #f)]{
Retrieves pricing information for a specific model.
Returns #f if the model is not found.

@bold{Example:}
@codeblock|{
(get-model-pricing "gpt-4")
; => (model-pricing 0.03 0.06 'USD)

(get-model-pricing "invalid-model")
; => #f
}|
}

@defproc[(estimate-cost [model string?]
                       [input-tokens exact-nonnegative-integer?]
                       [output-tokens exact-nonnegative-integer?])
         (or/c real? #f)]{
Calculates estimated cost for a request based on input and output tokens.
Returns #f if pricing information is unavailable.

The cost is calculated as:
@itemlist[
  @item{(input-tokens / 1000) × input-price}
  @item{+ (output-tokens / 1000) × output-price}
]

@bold{Example:}
@codeblock|{
(estimate-cost "gpt-4" 1000 500)
; => 0.06 ; Example cost in USD

(estimate-cost "invalid-model" 1000 500)
; => #f
}|
}

@section{Contracts}

All exported functions are protected by contracts:

@itemlist[
  @item{@racket[validate-urn]: @racket[(-> llm-urn? boolean?)]}
  @item{@racket[parse-llm-urn]: @racket[(-> string? llm-urn?)]}
  @item{@racket[get-model-types]: @racket[(-> string? (listof symbol?))]}
  @item{@racket[model-supports-type?]: @racket[(-> string? symbol? boolean?)]}
  @item{@racket[get-model-pricing]: @racket[(-> string? (or/c model-pricing? #f))]}
  @item{@racket[estimate-cost]: @racket[(-> string? exact-nonnegative-integer? exact-nonnegative-integer? (or/c real? #f))]}
]

@section{Dependencies}

This module requires:
@itemlist[
  @item{@racket["types.rkt"] - For LLM type definitions}
  @item{@racket["models.rkt"] - For model information}
  @item{@racket["providers.rkt"] - For provider configurations}
  @item{@racket[uri-old] - For URI parsing}
  @item{@racket[racket/contract] - For contract definitions}
  @item{@racket[racket/string] - For string operations}
]