#lang scribble/manual

@require[scribble/bnf]

@title{LLM-MD Grammar Specification}

@section{Overview}

This section specifies the formal grammar for LLM-MD (Large Language Model Markdown) format.

The reference implementation is available at @hyperlink["https://gitlab.com/anuna/llm-md/-/tree/main/src/parser"]{gitlab.com/anuna/llm-md/parser}

@section{Grammar Rules}

@subsection{Terminal Definitions}

@itemlist[
 @item{@nonterm{text} - Any sequence of characters except special markers}
 @item{@nonterm{uri} - A valid URI string}
 @item{@nonterm{variable-name} - A valid variable identifier}
 @item{@nonterm{newline} - A line break character}
 @item{@nonterm{agent-name} - Any sequence of alphabetic characters}
]

@subsection{Top-Level Structure}

@BNF[(list @nonterm{llm-md-file}
           @nonterm{messages})
     (list @nonterm{messages}
           @BNF-alt[@nonterm{message}
                    @BNF-seq[@nonterm{message} @nonterm{messages}]])
     (list @nonterm{message}
           @BNF-alt[@nonterm{context-message}
                    @nonterm{user-message}
                    @nonterm{agent-message}])]

@subsection{Context Messages}

@BNF[(list @nonterm{context-message}
           @BNF-seq[@litchar|{### context >>>}| 
                    @nonterm{newline} 
                    @nonterm{toml-section}])
     (list @nonterm{toml-section}
           @nonterm{toml-lines})
     (list @nonterm{toml-lines}
           @BNF-alt[@nonterm{toml-line}
                    @BNF-seq[@nonterm{toml-line} 
                            @nonterm{newline} 
                            @nonterm{toml-lines}]])]

@BNF[(list @nonterm{toml-line}
           @nonterm{toml-tokens})
     (list @nonterm{toml-tokens}
           @BNF-alt[@nonterm{toml-token}
                    @BNF-seq[@nonterm{toml-token} 
                            @nonterm{toml-tokens}]])]

@BNF[(list @nonterm{toml-token}
           @BNF-alt[@nonterm{text}
                    @nonterm{uri}
                    @BNF-seq[@litchar|{@}| @nonterm{variable-name}]
                    @nonterm{newline}
                    @litchar|{=}|
                    @litchar|{"}|
                    @litchar|{(}|
                    @litchar|{)}|
                    @litchar|{[}|
                    @litchar|{](}|
                    @litchar|{:}|
                    @litchar|{>>>}|
                    @litchar|{>>=}|
                    @litchar|{=>>}|
                    @litchar|{!>>}|
                    @litchar|{{}|
                    @litchar|{}}|
                    @litchar|{!!}|
                    @litchar|{??}|
                    @litchar|{;;}|
                    @litchar|{```}|
                    @litchar|{_}|
                    @litchar|{$}|])]

@subsection{User and Agent Messages}

@BNF[(list @nonterm{user-message}
           @BNF-seq[@litchar|{### user}|
                    @optional[@nonterm{agent-chain}]
                    @nonterm{newline} 
                    @nonterm{user-message-content}])
     (list @nonterm{agent-message}
           @BNF-seq[@litchar|{###}| 
                    @nonterm{agent-name}
                    @optional[@nonterm{agent-chain}]
                    @nonterm{newline} 
                    @nonterm{agent-message-content}])]

@BNF[(list @nonterm{agent-chain}
           @BNF-alt[@nonterm{agent-elements}
                    @BNF-seq[@nonterm{agent-chain} 
                            @nonterm{operation} 
                            @nonterm{agent-elements}]])
     (list @nonterm{agent-elements}
           @BNF-alt[@nonterm{agent-element}
                    @BNF-seq[@litchar|{(}| 
                            @nonterm{agent-chain} 
                            @litchar|{)}|]])]

@BNF[(list @nonterm{agent-element}
           @BNF-alt[@nonterm{agent-with-label}
                    @BNF-seq[@litchar|{@}| @nonterm{variable-name}]
                     @elem{ε}])]           

@BNF[(list @nonterm{agent-with-label}
           @BNF-alt[@nonterm{text}
                    @BNF-seq[@nonterm{text} 
                            @litchar|{:}| 
                            @nonterm{text}]])]

@BNF[(list @nonterm{operation}
           @BNF-alt[@BNF-seq[@litchar|{>>=}| @elem{(Fan-Out)}]
                    @BNF-seq[@litchar|{>>>}| @elem{(Sequential Flow)}]
                    @BNF-seq[@litchar|{=>>}| @elem{(Fan-In)}]
                    @BNF-seq[@litchar|{!>>}| @elem{(Agent Loop)}]])]

@subsection{Message Content}

@para{User message content supports full LLM-MD syntax:}

@BNF[(list @nonterm{user-message-content}
           @nonterm{content-items})
     (list @nonterm{content-items}
           @BNF-alt[@elem{ε}
                    @BNF-seq[@nonterm{content-item} 
                            @nonterm{content-items}]])
     (list @nonterm{content-item}
           @BNF-alt[@nonterm{text}
                    @BNF-seq[@litchar|{"}| 
                            @nonterm{text} 
                            @litchar|{"}|]
                    @nonterm{link}
                    @nonterm{image}
                    @nonterm{llm-md-command}
                    @nonterm{comment}
                    @BNF-seq[@litchar|{```}| 
                            @nonterm{escaped-content} 
                            @litchar|{```}|]
                    @nonterm{newline}])]

@para{Agent message content is treated as plain text:}

@BNF[(list @nonterm{agent-message-content}
           @nonterm{plain-text-items})
     (list @nonterm{plain-text-items}
           @BNF-alt[@elem{ε}
                    @BNF-seq[@nonterm{plain-text-item} 
                             @nonterm{plain-text-items}]])
     (list @nonterm{plain-text-item}
           @BNF-alt[@nonterm{text} @elem{/* All special syntax is treated as plain text */}
                    @nonterm{newline}])]

@subsection{Escaped Content}

@BNF[(list @nonterm{escaped-content}
           @nonterm{escaped-lines})
     (list @nonterm{escaped-lines}
           @BNF-alt[@nonterm{escaped-line}
                    @BNF-seq[@nonterm{escaped-line} @nonterm{newline}]
                    @BNF-seq[@nonterm{escaped-line} 
                            @nonterm{newline} 
                            @nonterm{escaped-lines}]])
     (list @nonterm{escaped-line}
           @nonterm{escaped-tokens})
     (list @nonterm{escaped-tokens}
           @BNF-alt[@nonterm{escaped-token}
                    @BNF-seq[@nonterm{escaped-token} 
                            @nonterm{escaped-tokens}]])]

@BNF[(list @nonterm{escaped-token}
           @BNF-alt[@nonterm{text}
                    @nonterm{uri}
                    @nonterm{variable-name}
                    @litchar|{=}|
                    @litchar|{"}|
                    @litchar|{(}|
                    @litchar|{)}|
                    @litchar|{[}|
                    @litchar|{](}|
                    @litchar|{:}|
                    @litchar|{>>>}|
                    @litchar|{>>=}|
                    @litchar|{=>>}|
                    @litchar|{{}|
                    @litchar|{}}|
                    @litchar|{!!}|
                    @litchar|{??}|
                    @litchar|{;;}|
                    @litchar|{_}|
                    @litchar|{$}|])]

@subsection{Links and Images}

@BNF[(list @nonterm{link}
           @BNF-alt[@BNF-seq[@litchar|{[}| 
                            @nonterm{text} 
                            @litchar|{](}| 
                            @nonterm{uri} 
                            @litchar|{)}|]
                    @BNF-seq[@litchar|{[}| 
                            @nonterm{text} 
                            @litchar|{](}| 
                            @nonterm{uri} 
                            @nonterm{text} 
                            @litchar|{)}|]
                    @BNF-seq[@litchar|{[}|
                            @litchar|{](}|
                            @nonterm{uri}
                            @litchar|{)}|]])
     (list @nonterm{image}
           @BNF-alt[@BNF-seq[@litchar|{![}| 
                            @nonterm{text} 
                            @litchar|{](}| 
                            @nonterm{uri} 
                            @litchar|{)}|]
                    @BNF-seq[@litchar|{![}| 
                            @nonterm{text} 
                            @litchar|{](}| 
                            @nonterm{uri} 
                            @nonterm{text} 
                            @litchar|{)}|]
                    @BNF-seq[@litchar|{![}|
                            @litchar|{](}|
                            @nonterm{uri}
                            @litchar|{)}|]])]

@subsection{Commands}

@BNF[(list @nonterm{llm-md-command}
           @BNF-seq[@litchar|{{{}| 
                    @optional[@nonterm{force-modifier}]
                    @nonterm{command-content} 
                    @litchar|{}}}|])
     (list @nonterm{force-modifier}
           @litchar|{!!}|)
     (list @nonterm{command-content}
           @BNF-alt[@nonterm{control-statement}
                    @nonterm{assignment}
                    @nonterm{variable-operation}
                    @nonterm{shell-command}
                    @nonterm{eval-command}
                    @litchar|{??}|
                    @nonterm{comment}
                    @BNF-seq[@litchar|{@}| @nonterm{variable-name}]
                    @nonterm{text}])]

@subsection{Variable Operations and Assignments}

@BNF[(list @nonterm{assignment}
           @BNF-seq[@litchar|{@}| 
                    @nonterm{variable-name} 
                    @litchar|{=}| 
                    @nonterm{expression}])
     (list @nonterm{variable-operation}
           @BNF-seq[@litchar|{@}| 
                    @nonterm{variable-name} 
                    @nonterm{expression}])
     (list @nonterm{expression}
           @BNF-alt[@nonterm{text}
                    @BNF-seq[@litchar|{"}| 
                            @nonterm{text} 
                            @litchar|{"}|]
                    @BNF-seq[@litchar|{@}| 
                            @nonterm{variable-name}]
                    @litchar|{??}|
                    @nonterm{llm-md-command}])]

@subsection{Shell Commands}

@BNF[(list @nonterm{shell-command}
           @BNF-alt[@BNF-seq[@litchar|{$}| 
                            @nonterm{remaining-text}]
                    @BNF-seq[@litchar|{@}| 
                            @nonterm{variable-name} 
                            @litchar|{$}| 
                            @nonterm{remaining-text}]
                    @BNF-seq[@nonterm{text} 
                            @litchar|{$}| 
                            @nonterm{remaining-text}]])
     (list @nonterm{remaining-text}
           @BNF-alt[@nonterm{shell-token}
                    @BNF-seq[@nonterm{shell-token} 
                            @nonterm{remaining-text}]])
     (list @nonterm{shell-token}
           @BNF-alt[@nonterm{text}
                    @nonterm{uri}
                    @nonterm{variable-name}
                    @litchar|{=}|
                    @nonterm{newline}
                    @litchar|{"}|
                    @litchar|{(}|
                    @litchar|{)}|
                    @litchar|{[}|
                    @litchar|{](}|
                    @litchar|{:}|
                    @litchar|{>>>}|
                    @litchar|{>>=}|
                    @litchar|{=>>}|
                    @litchar|{{}|
                    @litchar|{!!}|
                    @litchar|{??}|
                    @litchar|{;;}|
                    @litchar|{```}|
                    @litchar|{_}|
                    @litchar|{$}|])]

@subsection{Control Statements}

@BNF[(list @nonterm{control-statement}
           @BNF-alt[@BNF-seq[@litchar|{@return}| 
                            @nonterm{expression}]
                    @litchar|{@break}|
                    @litchar|{@continue}|
                    @litchar|{@input}|])]
@subsection{Eval Command}

@BNF[(list @nonterm{eval-command}
            @BNF-seq[@litchar|{eval!}| 
                     @nonterm{expression}])]


@subsection{Comments}

@BNF[(list @nonterm{comment}
           @BNF-seq[@litchar|{;;}| 
                    @nonterm{text} 
                    @nonterm{newline}])]
