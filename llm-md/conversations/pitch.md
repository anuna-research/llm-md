### context >>>
lang = "llm-md"
system = "You are an expert technology communicator"
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
parameters = { temperature = 1, max_tokens = 64000, thinking = { type = "enabled", budget_tokens = 8000 } }
cli-guide = "llm-md/corpus/CLI-GUIDE.md"
dsl-guide = "llm-md/corpus/DSL-GUIDE.md"
main-app = "./main.rkt"
man-page = "man/llm-md.1.md"
readme = "README.md"
user-docs = "pollen/user-docs.html.pm"
tech-docs =  "scribblings/index.scrbl"
main-docs = "docs/llm-md.md"

### user >>>
 
Your task is to create a two sentence pitch to describe llm-md to an audience of screenwriters.

Here is the documentation for llm-md;

{{@input}}

{{$ }}

{{@main-docs}}

Here is the user docs;

[](https://llm.md)

Create 10 different versions of the pitch. Try many different approaches.


### Assistant >>>

```thinking

I need to create 10 different versions of a two-sentence pitch to describe llm-md to screenwriters. Let me first analyze what llm-md is based on the documentation provided, and then think about how to make it relevant and appealing to screenwriters specifically.

From the documentation, llm-md is:
- A domain-specific language for defining, orchestrating, and analyzing conversations with Large Language Models
- A markdown-inspired syntax for structuring LLM interactions
- A tool that allows for agent-based conversations with multiple "agents"
- A way to organize complex dialogue flows between different characters/entities
- A tool that provides transparency in the thinking process

For screenwriters specifically, I should emphasize aspects that would be most relevant to their work, such as:
- Creating and managing dialogue between characters
- Structuring complex narrative interactions
- Getting different character perspectives on a scene or plot point
- Developing character voices
- Getting feedback on scripts
- Exploring different plot directions

Now, let me create 10 different pitches, trying different approaches:

1. Focus on dialogue and character development
2. Focus on workflow and efficiency
3. Focus on creative exploration
4. Focus on the structural aspects that might appeal to screenwriters
5. Focus on the multi-agent aspect as character development
6. Focus on technical simplicity for non-technical users
7. Focus on the collaborative aspect
8. Focus on getting unstuck/overcoming writer's block
9. Focus on revision and feedback
10. Focus on the screenplay format connection to markdown

Now I'll write each pitch:
```

# 10 Two-Sentence Pitches for llm-md Targeting Screenwriters

1. **llm-md is like a writers' room in your computer that lets you orchestrate dialogue between multiple AI characters to workshop your screenplay ideas. It uses a simple markdown format familiar to screenwriters who already work with text-based scripts, allowing you to quickly test different character voices and plot directions without coding knowledge.**

2. **Imagine being able to create a virtual table read where AI characters with distinct personalities can improvise dialogue based on your screenplay outline. llm-md gives you this power through a simple text-based interface that feels like writing a script, letting you explore character dynamics and plot alternatives before committing them to your actual screenplay.**

3. **llm-md is the screenwriter's secret weapon for breaking through writer's block by creating structured conversations between different "agents" that can represent characters, critics, or even different aspects of your own creative process. These multi-character brainstorming sessions are saved as readable files you can reference later, creating a permanent record of your creative exploration that's as organized as a properly formatted screenplay.**

4. **For screenwriters who need a second opinion but don't want to share unfinished work, llm-md creates a private writers' room where AI agents with different perspectives can debate your plot points and character arcs. Just like screenplay formatting creates clarity in production, llm-md's markdown-inspired syntax creates clarity in your creative process, making complex AI interactions as readable as script pages.**

5. **llm-md transforms AI from a single-voice assistant into a dynamic ensemble cast that can help you workshop dialogue and explore character motivations from multiple perspectives. It's like having the power to direct a table read with AI actors who can improvise in the voice of your characters, giving you immediate feedback on how your dialogue flows and characters interact.**

6. **Screenwriters know that the best stories emerge from the friction between different character viewpoints, and llm-md brings this creative tension to AI interactions through multi-agent conversations. With a syntax as familiar as screenplay formatting, you can orchestrate virtual writer's room sessions where different AI personalities debate your plot points and help you find the dramatic heart of your story.**

7. **llm-md is a scriptable interface for creative collaboration with AI that lets you define character voices and orchestrate interactions between them, just like blocking a scene. Its markdown-based format feels intuitive to screenwriters who already think in terms of character exchanges, making it the perfect tool for testing dialogue and plot ideas before committing them to your screenplay.**

8. **For screenwriters who need to get inside their characters' heads, llm-md creates structured conversations between AI agents that can represent different character perspectives or narrative approaches. The clean, script-like format keeps these creative explorations organized and readable, so you can easily reference your breakthrough moments when crafting your final screenplay.**

9. **llm-md turns the typically one-sided conversation with AI into a dynamic writers' room where multiple AI agents with distinct personalities can debate your screenplay concepts. Its simple text-based format feels like writing a script, making it accessible to screenwriters who want powerful AI collaboration without dealing with complex technology.**

10. **Just as screenplays use a specific format to translate creative vision into production reality, llm-md uses a simple markdown-inspired syntax to transform complex AI interactions into readable, manageable conversations. Screenwriters can use it to create virtual table reads where AI agents take on different character voices, helping you hear how your dialogue sounds and how your characters interact before finalizing your script.**


### user >>>
