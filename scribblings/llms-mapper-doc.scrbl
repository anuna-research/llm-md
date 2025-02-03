#lang scribble/manual

@title[#:tag "llm-mapper"]{LLM Mapper}

@section{Overview}

This module provides functionality for mapping between AST structures and LLM conversations,
as well as executing LLM chains.

@section{Constants}

@defthing[default-system-message string?]{
 The default system message used in LLM conversations.
 
 @codeblock|{
 "You are a helpful AI assistant. Respond directly and concisely."
 }|
}

@section{Functions}

@defproc[(ast-to-conversation [msg agent-message?]
                             [system-msg string?])
         conversation?]{
 Converts an agent message to a conversation struct. Takes an agent message and a system
 message as input and returns a conversation structure suitable for LLM interaction.
 
 @codeblock|{
 (ast-to-conversation 
   (agent-message ...)
   "You are a helpful assistant")
 }|
}

@defproc[(agent-to-llm-urn [agent (or/c agent? node-reference?)])
         llm-urn?]{
 Converts an agent or node reference to an LLM URN. The function determines the appropriate
 LLM provider based on the agent's name prefix:
 - "gpt-" for OpenAI
 - "claude-" for Anthropic
 - "gemini-" for Google
 
 Defaults to OpenAI's GPT-4 if no matching prefix is found.
 
 @codeblock|{
 (agent-to-llm-urn (agent (agent-id "gpt-4")))
 ; Returns (llm-urn 'openai "gpt-4")
 }|
}

@defproc[(content-to-message [content any/c])
         string?]{
 Converts various content types to their string representation. Handles:
 - text-content
 - string-text
 - links
 - images
 - comments
 - escaped text
 - newlines
 - lists of content
 
 @codeblock|{
 (content-to-message (text-content "Hello"))
 ; Returns "Hello"
 
 (content-to-message (link "text" "url" "title"))
 ; Returns "[text](url) \"title\""
 }|
}

@defproc[(chain-to-conversations [chain agent-chain?])
         (listof conversation?)]{
 Converts an agent chain to a list of conversations. Each element in the chain
 is transformed into a conversation structure with appropriate formatting.
 
 @codeblock|{
 (chain-to-conversations 
   (agent-chain 
     (list (agent-element ...))))
 }|
}

@defproc[(execute-llm-chain [chain agent-chain?])
         (listof string?)]{
 Executes an agent chain by:
 1. Converting the chain to conversations
 2. Sending each conversation to the appropriate LLM
 3. Collecting and returning the responses
 
 @codeblock|{
 (execute-llm-chain 
   (agent-chain 
     (list (agent-element ...))))
 }|
}

@section{Usage Notes}

The mapper module serves as a bridge between the AST representation of conversations
and the actual LLM interactions. It handles:

@itemlist[
 @item{Conversion of AST structures to LLM-compatible formats}
 @item{Provider selection based on agent names}
 @item{Content formatting and normalization}
 @item{Chain execution and response collection}
]

This module is typically used in conjunction with the parser and interpreter
modules to create a complete LLM interaction pipeline.