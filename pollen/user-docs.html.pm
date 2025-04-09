#lang pollen
◊h1{LLM conversations as markdown-like files}

◊margin{Status: Alpha Release. The API may change significantly. ◊a[#:href "https://codeberg.org/anuna/llm-md"]{Checkout the llm-md git repo}}

llm-md provides a structured, readable way to define and manage interactions with large language models using a markdown-inspired syntax. llm-md is free and open-source software, licensed under Apache 2.0.

◊h2{Introduction}

llm-md is a domain-specific language for defining, orchestrating, and analyzing conversations with Large Language Models. llm-md provides  access to system and network resources, while keeping prompts and conversations clean and manageable.

◊margin{llm-md maintains a clean separation between conversation content and structural flow.}

◊p{llm-md allows you to:}
◊ul{
  ◊li{Define agent-based conversations with multiple agents}
  ◊li{Splice resources from your system or from the network into your conversations}
  ◊li{Orchestrate message flow between agents}
  ◊li{Manage context, state, and variables throughout conversations}
  ◊li{Process embedded commands and control structures}
  ◊li{Work with any LLM provider}
}


◊h2{Installation}

◊h3{Install Script (Linux/macOS)}

◊p{Use our one-line installation script:}

◊pre{◊code[#:class "bash"]{
curl -fsSL https://llm.md/install.sh | bash
}}

◊h3{Build from Source}

◊p{To build llm-md from source:}

◊margin{Make sure Racket is installed on your system before running these commands.}

◊pre{◊code[#:class "bash"]{
raco pkg update -a && raco pkg install --auto --no-docs
raco exe -o llm-md main.rkt
}}



◊h2{Basic Usage}

◊p{A simple llm-md file contains three types of  messages within a conversation; context, user, and agent}

◊margin{llm-md supports model urns in the form: llm:<provider>:<model>}
    
◊pre{◊code[#:class "markdown"]{
### context >>>
system = "You are a geography expert"
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"

### user >>>
What is the capital of France?

### assistant >>>
Paris is the capital of France.
}}

◊p{To run this conversation, save it to a file (e.g., ◊code{simple.md}) and execute:}

◊margin{By default, responses append to your input file, preserving the conversation history.}

◊pre{◊code[#:class "bash"]{
llm-md simple.md
}}

◊p{This parses the file as llm-md, evaluates the AST, and sends the user message to the LLM, appending the response to the file.}

◊h2{Core Concepts}

◊h3{Agents and Messages}

◊p{In llm-md, conversations happen between agents. An agent represents a participant in the conversation:}

◊margin{Think of agents as different personalities or roles in a conversation.}

◊ul{
  ◊li{Each message starts with ◊code{###} followed by the agent name and a flow-control operation (eg. >>>)}
  ◊li{The ◊code{user} agent typically represents your input}
  ◊li{Other agents (like ◊code{assistant}) represent LLM responses}
}

◊h3{Message Flow}

◊p{llm-md allows you to control the flow of messages between agents using operations:}

◊margin{Operations allow you to contstruct complex workflows of messages between agents}

◊ul{
  ◊li{◊code{>>>} (Sequential flow): Messages flow from one agent to the next}
  ◊li{◊code{>>=} (Fan-out): A message from one agent is sent to multiple agents}
  ◊li{◊code{=>>} (Fan-in): Messages from multiple agents are combined for a single agent}
}

◊p{For example:}

◊pre{◊code[#:class "markdown"]{
### user >>> assistant
What's the capital of France?
}}

◊p{This directs the user's message to the assistant, who will generate a response.}

◊h3{Context and Configuration}

◊p{You can define context and configuration at the beginning of your llm-md file using TOML:}

◊margin{Context is crucial for coherent LLM conversations, as it provides background for each message.}

◊pre{◊code[#:class "markdown"]{
### context >>>
system_message = "You are a helpful assistant specialized in geography."
temperature = 0.7
provider = "anthropic"
model = "claude-3-opus-20240229"
}}

◊p{You can also import context variables from a file or an array of files using the context keyword;}

◊pre{◊code[#:class "markdown"]{
### context >>>
lang = "llm-md"
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
context = ["examples/context.md", "examples/context3.md"]
}}

◊p{Or set global context variables as valid TOML data in ~/.llmmdrc;}

◊pre{◊code[#:class "markdown"]{
system = "You are an llm-md expert"
}}


◊h2{Commands and Variables}

◊p{llm-md allows you to embed commands and variables within your conversations:}

◊h3{Variables}

◊p{Define and use variables to make your prompts more dynamic:}

◊margin{Variables make prompts more reusable and parametrizable.}

◊pre{◊code[#:class "markdown"]{
### context >>>
lang = "llm-md"
model = "urn:llm:openai:gpt-4o-2024-08-06"
topic = "enterprise racket"

### user >>>
Tell me about {{@topic}}
}}

◊h3{Shell Commands}

◊p{Execute shell commands and use their output:}

◊margin{Use ◊code{!!} prefix to force execution of potentially dangerous commands: ◊code{{{!!$rm file.txt}}}}

◊pre{◊code[#:class "markdown"]{
### user >>>
Can you make my src code more "enterprise racket"?

{{$ (tree src; tree -if src | grep -E '\.rkt$' | grep -v '\..*\..*$' | while IFS= read -r file; do echo -e "\n\n===== FILE: $file =====\n"; cat "$file"; done)}}
}}

◊h3{Links}

◊p{Fetch URLs with markdown link syntax}

◊pre{◊code[#:class "markdown"]{
### user >>>

Please tell me how to use this llm-md cli?

Here are the docs;
[llmd-docs](https://llm.md/user-docs)

}}

◊h3{Images}
    
◊p{Include image files or image URLs into user-messages}

◊pre{◊code[#:class "markdown"]{
### user >>>

Which logo says "enterprise racket" best?

option 1:
![new logo](./logos/anuna-logo-4.png)

or;

option 2:
![current logo design](https://anuna.io/anuna-logo-3.jpg)
    
}}

◊h3{Input Splicing}

◊p{You can splice external content into your llm-md files using the input control statement:}

◊pre{◊code[#:class "markdown"]{
### user >>>
Here's the text to analyze: {{@input}}
}}

◊p{To provide the input content, you can use either:}

◊pre{◊code[#:class "bash"]{
# Using the --splice flag
llm-md evaluate input.md --splice content.txt

# Or piping from stdin
echo "This is the text to analyze" | llm-md evaluate input.md
}}

◊h2{Multi-Agent Conversations}

◊p{Complex reasoning often benefits from multiple perspectives. llm-md allows you to create multi-agent conversations:}

◊margin{Multi-agent conversations can model complex reasoning processes, with each agent representing a different thinking stage.}

◊pre{◊code[#:class "markdown"]{
### user >>> researcher >>> explainer

Explain quantum computing.

### researcher >>>

Quantum computing leverages quantum mechanical phenomena such as superposition and entanglement to perform calculations. Unlike classical bits that are either 0 or 1, quantum bits (qubits) can exist in multiple states simultaneously...

### explainer >>>

In simple terms, quantum computing is like having a massive parallel calculator. While normal computers work with bits (0s and 1s), quantum computers use qubits that can be 0, 1, or both at the same time - giving them the ability to explore multiple solutions simultaneously.
}}

◊h2{Advanced Features}

◊h3{Fan-out and Fan-in Operations}

◊p{Create sophisticated conversation patterns with fan-out and fan-in operations:}

◊margin{These operations can be combined to create powerful reasoning chains.}

◊pre{◊code[#:class "markdown"]{
### user >>> researcher
What are the latest advancements in quantum computing?

### researcher >>= expert1 expert2 expert3
Here are the key findings...

### expert1 expert2 expert3 =>> summarizer
[Expert responses...]

### summarizer >>> user
Based on the expert analysis, the main advancements are...
}}

◊h3{Custom Provider Configurations}

◊p{Configure different LLM providers for your conversation:}

◊pre{◊code[#:class "markdown"]{
### context >>>
provider = "anthropic"
model = "claude-3-opus-20240229"
temperature = 0.7
max_tokens = 1000
}}

◊p{You can also specify default providers and models from the command line:}

◊pre{◊code[#:class "bash"]{
llm-md -i conversation.md --provider anthropic --model claude-3-opus-20240229
}}

◊h2{Command-line Reference}

◊p{llm-md offers a modern command-based interface along with legacy flag-based options for backward compatibility:}

◊h3{Modern Command-based Usage}

◊pre{◊code[#:class "text"]{
llm-md <command> [<options>] [<file>]

Commands:
  parse     Parse an LLM-MD file and print its AST
  evaluate  Process an LLM-MD file (default if command omitted)
  run       Alias for 'evaluate'
  create    Wizard to generate a new llm-md file
  validate  Check syntax without executing the file
  update    Update to the latest version
  version   Display the current version
  help      Show this help message

Examples:
  llm-md parse file.md             Parse and print AST
  llm-md evaluate file.md          Evaluate file with default settings
  llm-md run file.md -o out.json   Evaluate and save to JSON
  llm-md create myfile.md          Create a new file with interactive wizard
  llm-md create file.md --template coding   Create with a template
  llm-md validate file.md          Check syntax without executing the file
}}

◊h3{Legacy Flag-based Usage}

◊margin{Legacy flags are maintained for backward compatibility.}

◊pre{◊code[#:class "text"]{
llm-md [<options>] [<file>]

Options:
  -p, --parse                  Only parse and print AST
  -i <file>, --input <file>    Input file to process
  -o <file>, --output <file>   Save output to specified file
  --no-append                  Don't append response to input file
  --template <template>        Template to use (basic, chat, coding, creative)
  -d, --debug                  Show detailed error information
  --provider <provider-name>   LLM provider to use (anthropic, openai)
  --model <model-name>         Model to use (defaults to provider's default)
  -v, --version                Display the current version
  -u, --update                 Update to the latest version
  --check-update               Check if a new version is available
  --help, -h                   Show this help

Examples:
  llm-md -p file.md            Parse and print AST
  llm-md file.md               Process file with default settings
}}

◊h2{Design Philosophy}

◊margin{Metacognition—thinking about thinking—is central to llm-md's approach to AI interaction.}

◊p{At its core, llm-md embraces principles of metacognition by making explicit what is often implicit in LLM interactions and hidden as 'magic'. Structuring agent conversations externally represents different thinking approaches, encouraging reflection on problems from multiple perspectives with llm-md files as an artefact. Problem solving patterns can be shared amongst peers as flat files.}

◊p{The design of llm-md prioritizes three key principles:}

◊ul{
  
  ◊li{◊strong{Process Transparency}: Unlike standard LLM interfaces that hide the machinery of thought, or disregard the intermediate steps to a solution, llm-md exposes thinking processes through its syntax, commands, and flow control}
  
  ◊li{◊strong{Separation of Concerns}: llm-md cleanly separates content from structure, logic from presentation, and configuration from execution—mirroring metacognitive discipline}
  
  ◊li{◊strong{Active Construction}: Users are transformed from passive consumers to active constructors, articulating information flow, reasoning processes, and contextual frameworks}
}

◊p{By treating LLMs as tools rather than black boxes, llm-md helps users become more aware of their own thinking processes, maintain control over their AI interactions, and meaningfully reflect on the outcomes.}

◊p{llm-md is free, open-source software with no vendor affiliations. We've designed it to be interoperable, with minimal dependencies on existing software.}

◊p{We believe in a future where AI technology is widely accessible and empowers individuals rather than limiting them.}


◊h3{Emacs integration}

◊p{Add this snippet to your init.el, then press F7 to evaluate the active llm-md file buffer:}

◊pre{◊code[#:class "elisp"]{
;; First, ensure exec-path-from-shell is installed
(unless (package-installed-p 'exec-path-from-shell)
  (package-install 'exec-path-from-shell))

;; Initialize exec-path-from-shell
(require 'exec-path-from-shell)
(exec-path-from-shell-initialize)

;; Import all LLM provider API keys
(dolist (env-var '(
                  ;; Major providers
                  "OPENAI_API_KEY"
                  "ANTHROPIC_API_KEY"
                  "GOOGLE_API_KEY"
                  
                  ;; Azure OpenAI
                  "AZURE_OPENAI_API_KEY"
                  "AZURE_OPENAI_RESOURCE"
                  "AZURE_OPENAI_DEPLOYMENT"
                  "AZURE_OPENAI_API_VERSION"
                  
                  ;; Other providers
                  "COHERE_API_KEY"
                  "MISTRAL_API_KEY"
                  "TOGETHER_API_KEY"
                  "PERPLEXITY_API_KEY"
                  "NOMIC_API_KEY" 
                  "AI21_API_KEY"
                  "STABILITY_API_KEY"
                  "DEEPINFRA_API_KEY"
                  "OLLAMA_API_KEY"
                  "LEMONFOX_API_KEY"
                  "MOONSHOT_API_KEY"
                  "SILICONFLOW_API_KEY"
                  "DEEPBRICKS_API_KEY"
                  "VOYAGE_API_KEY"
                  "NOVITA_API_KEY"))
  (exec-path-from-shell-copy-env env-var))

(defun llm-md-evaluate-buffer ()
  "Evaluate the current buffer with llm-md and refresh to show results."
  (interactive)
  
  ;; Check if buffer is modified and save if needed
  (when (and (buffer-modified-p)
             (y-or-n-p "Buffer has been modified. Save first? "))
    (save-buffer))
  
  ;; Get the current buffer's file name
  (let ((file-name (buffer-file-name)))
    (if file-name
        (progn
          ;; Warn if not a markdown file
          (when (not (string-match-p "\\.md$" file-name))
            (if (y-or-n-p "File doesn't appear to be a markdown file. Continue anyway? ")
                nil  ; Continue
              (message "Operation cancelled.")
              (keyboard-quit)))
          
          ;; Show a message to indicate processing
          (message "Running llm-md on %s..." file-name)
          
          ;; Call llm-md evaluate on the file, capturing output in a buffer
          (let ((output-buffer (get-buffer-create "*llm-md output*")))
            (with-current-buffer output-buffer
              (erase-buffer))
            
            ;; Run the command and capture output
            (if (= 0 (call-process "llm-md" nil output-buffer t "evaluate" file-name))
                (progn
                  ;; Refresh the buffer to show updated content
                  (let ((auto-revert-query nil)) ; Don't ask about reverting
                    (revert-buffer t t t))
                  ;; Show completion message
                  (message "llm-md evaluation completed successfully."))
              
              ;; If there was an error, show the output buffer
              (display-buffer output-buffer)
              (message "llm-md evaluation failed. See output buffer for details."))))
      
      (message "Buffer does not seem to be associated with a file."))))

;; Bind the function to F7
(global-set-key [f7] 'llm-md-evaluate-buffer)
}}

◊h3{Vim integration}

◊p{VimScript snippet that integrates the `llm-md` tool:}

◊pre{◊code[#:class "vim"]{
" Function to evaluate the current buffer with llm-md
function! LlmMdEvaluateBuffer()
    " Check if llm-md is installed
    if !executable('llm-md')
        echom "Error: llm-md not found in PATH. Please install it first."
        return
    endif

    " Save the current buffer if modified
    if &modified
        " Ask user if they want to save
        let save_choice = confirm("Buffer has been modified. Save first?", "&Yes\n&No", 1)
        if save_choice == 1
            write
        endif
    endif

    " Get the current buffer's file name
    let file_name = expand('%:p')
    if file_name == ''
        echom "Buffer does not seem to be associated with a file."
        return
    endif

    " Check if it's a markdown file
    if file_name !~ '\.md$'
        let continue_choice = confirm("File doesn't appear to be a markdown file. Continue anyway?", "&Yes\n&No", 1)
        if continue_choice != 1
            echom "Operation cancelled."
            return
        endif
    endif

    " Show a message to indicate processing
    echom "Running llm-md on " . file_name . "..."

    " Determine which shell to use
    let shell_type = executable('zsh') ? 'zsh' : 'bash'
    
    " List of API key environment variables to export
    let api_keys = [
                \ "OPENAI_API_KEY",
                \ "ANTHROPIC_API_KEY",
                \ "GOOGLE_API_KEY",
                \ "AZURE_OPENAI_API_KEY",
                \ "AZURE_OPENAI_RESOURCE",
                \ "AZURE_OPENAI_DEPLOYMENT",
                \ "AZURE_OPENAI_API_VERSION",
                \ "COHERE_API_KEY",
                \ "MISTRAL_API_KEY",
                \ "TOGETHER_API_KEY",
                \ "PERPLEXITY_API_KEY",
                \ "NOMIC_API_KEY",
                \ "AI21_API_KEY",
                \ "STABILITY_API_KEY",
                \ "DEEPINFRA_API_KEY",
                \ "OLLAMA_API_KEY",
                \ "LEMONFOX_API_KEY",
                \ "MOONSHOT_API_KEY",
                \ "SILICONFLOW_API_KEY",
                \ "DEEPBRICKS_API_KEY",
                \ "VOYAGE_API_KEY",
                \ "NOVITA_API_KEY"
                \ ]
    
    " Create export command for each API key
    let export_cmd = ""
    for key in api_keys
        let export_cmd .= "export " . key . "=\"$" . key . "\"; "
    endfor
    
    " Command to run
    if has('unix') || has('mac')
        " Source the profile to get environment variables, then export them and run llm-md
        let cmd = shell_type . ' -c "source $HOME/.' . shell_type . 'rc 2>/dev/null || true; ' . export_cmd . 'llm-md evaluate \"' . file_name . '\""'
    else
        " On Windows, just run the command directly
        let cmd = 'llm-md evaluate "' . file_name . '"'
    endif
    
    " Run the command
    let output = system(cmd)
    let exit_code = v:shell_error

    if exit_code == 0
        " Reload the file to show changes
        " Use 'edit!' to force reload without prompting
        edit!
        echom "llm-md evaluation completed successfully."
    else
        " Create a new buffer for the error output
        new
        setlocal buftype=nofile bufhidden=hide noswapfile
        call setline(1, split(output, '\n'))
        normal! gg
        " Name the buffer
        file *llm-md-output*
        echom "llm-md evaluation failed. See output buffer for details."
    endif
endfunction

" Map F7 to the function
nnoremap <F7> :call LlmMdEvaluateBuffer()<CR>
                                }}
                            

◊h3{Neovim integration}

◊p{Add this to your `init.lua` if you're using Neovim with a Lua configuration.:}

◊pre{◊code[#:class "lua"]{
-- Function to evaluate the current buffer with llm-md
function LlmMdEvaluateBuffer()
    -- Check if llm-md is installed
    if vim.fn.executable('llm-md') == 0 then
        vim.notify("Error: llm-md not found in PATH. Please install it first.", vim.log.levels.ERROR)
        return
    end

    -- Save the current buffer if modified
    if vim.bo.modified then
        -- Ask user if they want to save
        local save_choice = vim.fn.confirm("Buffer has been modified. Save first?", "&Yes\n&No", 1)
        if save_choice == 1 then
            vim.cmd('write')
        end
    end

    -- Get the current buffer's file name
    local file_name = vim.fn.expand('%:p')
    if file_name == '' then
        vim.notify("Buffer does not seem to be associated with a file.", vim.log.levels.WARN)
        return
    end

    -- Check if it's a markdown file
    if not string.match(file_name, "%.md$") then
        local continue_choice = vim.fn.confirm("File doesn't appear to be a markdown file. Continue anyway?", "&Yes\n&No", 1)
        if continue_choice ~= 1 then
            vim.notify("Operation cancelled.", vim.log.levels.INFO)
            return
        end
    end

    -- Show a message to indicate processing
    vim.notify("Running llm-md on " .. file_name .. "...", vim.log.levels.INFO)

    -- Determine which shell to use
    local shell_type = vim.fn.executable('zsh') == 1 and 'zsh' or 'bash'
    
    -- List of API key environment variables to export
    local api_keys = {
        "OPENAI_API_KEY",
        "ANTHROPIC_API_KEY",
        "GOOGLE_API_KEY",
        "AZURE_OPENAI_API_KEY",
        "AZURE_OPENAI_RESOURCE",
        "AZURE_OPENAI_DEPLOYMENT",
        "AZURE_OPENAI_API_VERSION",
        "COHERE_API_KEY",
        "MISTRAL_API_KEY",
        "TOGETHER_API_KEY",
        "PERPLEXITY_API_KEY",
        "NOMIC_API_KEY",
        "AI21_API_KEY",
        "STABILITY_API_KEY",
        "DEEPINFRA_API_KEY",
        "OLLAMA_API_KEY",
        "LEMONFOX_API_KEY",
        "MOONSHOT_API_KEY",
        "SILICONFLOW_API_KEY",
        "DEEPBRICKS_API_KEY",
        "VOYAGE_API_KEY",
        "NOVITA_API_KEY"
    }
    
    -- Create export command for each API key
    local export_cmd = ""
    for _, key in ipairs(api_keys) do
        export_cmd = export_cmd .. "export " .. key .. "=\"$" .. key .. "\"; "
    end
    
    -- Command to run
    local cmd = shell_type .. ' -c "source $HOME/.' .. shell_type .. 'rc 2>/dev/null || true; ' .. 
                export_cmd .. 'llm-md evaluate \\"' .. file_name .. '\\""'
    
    -- Run the command
    local output = vim.fn.system(cmd)
    local exit_code = vim.v.shell_error

    if exit_code == 0 then
        -- Reload the file to show changes
        vim.cmd('edit!')
        vim.notify("llm-md evaluation completed successfully.", vim.log.levels.INFO)
    else
        -- Create a new buffer for the error output
        vim.cmd('new')
        vim.bo.buftype = 'nofile'
        vim.bo.bufhidden = 'hide'
        vim.bo.swapfile = false
        
        -- Set buffer content
        vim.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(output, '\n'))
        
        vim.cmd('normal! gg')
        vim.cmd('file *llm-md-output*')
        vim.notify("llm-md evaluation failed. See output buffer for details.", vim.log.levels.ERROR)
    end
end

-- Map F7 to the function
vim.api.nvim_set_keymap('n', '<F7>', ':lua LlmMdEvaluateBuffer()<CR>', {noremap = true, silent = true})
                            }}
                            
◊h2{Additional Resources}
◊p{For developers and advanced users who want to explore the API or extend llm-md, please refer to our ◊a[#:href "http://llm.md/tech-docs"]{technical documentation}.}
