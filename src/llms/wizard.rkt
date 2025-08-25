#lang racket

;; @title LLM-MD File Creation Wizard
;; @description Implements an interactive wizard for creating new LLM-MD files
;; @author Anuna Research
;; @version 0.1.0

(require racket/contract
         racket/match
         racket/format
         racket/string
         racket/port
         racket/system
         "models.rkt"
         "types.rkt"
         "providers.rkt"
         "custom-providers.rkt"
         "../interpreter/utils.rkt")

(provide (contract-out [create-llm-md-file (->* (path-string?) (#:template (or/c string? #f)) void?)]
                       [create-llm-md-file/interactive
                        (->* () ((or/c path-string? #f) #:template (or/c string? #f)) void?)]
                       [create-llm-md-file/params
                        (->* (path-string?)
                             (#:provider symbol?
                                         #:model (or/c string? #f)
                                         #:system-message string?
                                         #:user-message (or/c string? #f)
                                         #:parameters (or/c hash? #f)
                                         #:template (or/c string? #f))
                             void?)]
                       [get-template-defaults
                        (-> (or/c string? #f) (values string? (or/c string? #f)))]))

;; @function get-template-defaults
;; @description Get default system and user messages for a template
;; @param template-name [(or/c string? #f)] The template name
;; @returns [values (string?) ((or/c string? #f))] System message and optional user message
(define (get-template-defaults template-name)
  (case (and template-name (string->symbol template-name))
    [(basic) (values "You are a helpful assistant." "How can you help me today?")]
    [(chat) (values "You are a conversational chat assistant." "Hello! Let's have a conversation.")]
    [(coding)
     (values "You are a programming assistant specializing in software development."
             "I need help with the following code problem:")]
    [(creative)
     (values "You are a creative writing assistant." "Help me write a creative story about:")]
    [else (values "You are a helpful assistant." #f)]))

;; @function create-llm-md-file
;; @description Creates a new LLM-MD file, interactive if in terminal
;; @param file-path [path-string?] Path to the output file to create
;; @param template [(or/c string? #f)] Optional template name
;; @returns [void?]
(define (create-llm-md-file file-path #:template [template #f])
  (if (terminal-port? (current-input-port))
      (create-llm-md-file/interactive file-path #:template template)
      (let-values ([(system-message user-message) (get-template-defaults template)])
        (create-llm-md-file/params file-path
                                   #:provider 'anthropic
                                   #:model "claude-3-7-sonnet-20250219"
                                   #:system-message system-message
                                   #:user-message user-message
                                   #:template template))))

;; @function terminal-port?
;; @description Checks if a port is connected to a terminal
;; @param port [input-port?] The port to check
;; @returns [boolean?] True if connected to a terminal
(define (terminal-port? port)
  ;; Check if port is actually an interactive terminal
  ;; Return false for string ports, file ports, and redirected input
  (and (input-port? port) 
       (not (file-stream-port? port)) 
       (not (string-port? port))
       ;; Check port name for common non-terminal indicators
       (let ([name (object-name port)])
         (not (or (and (string? name) 
                       (or (string-contains? name "string")
                           (string-contains? name "file")))
                  (eq? name 'string))))))

; @function create-llm-md-file/interactive
;; @description Creates a new LLM-MD file through an interactive wizard
;; @param file-path [(or/c path-string? #f)] Optional path to the output file to create
;; @param template [(or/c string? #f)] Optional template name
;; @returns [void?]
;; @function create-llm-md-file/interactive
;; @description Creates a new LLM-MD file through an interactive wizard
;; @param file-path [(or/c path-string? #f)] Optional path to the output file to create
;; @param template [(or/c string? #f)] Optional template name
;; @returns [void?]
(define (create-llm-md-file/interactive [file-path #f] #:template [template #f])
  (define wizard-banner
    #<<EOF

                       *                 *             ✧
    ✧               .-"-.        .-·.    ✦                      ✧
       ✦   *       /     \  ✧   /   .\         *       ⋆               s
              ✧   (  ⍤⃝  ⍤⃝  ) /     \    ✧              *
 ⋆    *           \  ‿  /     /  👁️  👁️ \                           ⋆
           ✦ ⋆     `---´      \   ‿   /                  *
  ✧        _________|▼|________`--.--'________/|___
  *      ✧  /   ╭━━━|✦|━━━╮    ⚝ /|\⚝   ╭━━━/│\━━━╮
        ,´    │   |✿|   │      /|\     │   |╭|╮   │                      ✧
 *       /   ⚗️ │@@|♫|@@│       /|\   🔮│   | | |   │       *
    *   /      │˙⤙|◖|◗⤚˙│       |     🧪│     |    │                  ✧
       /  *    │⚘ |✺|⚘ │        |      │   | | |   │             *
 ⋆     /     __│  ⋆|✰|⋆ │        |      │   |⚝|⚝|   │           ⋆
     |     /@@\│* |༄|* │    ⋅   |   ⋅  │ * | | | * │         |
     |    @@()@│  |✨|  │ ⛤  ⋅⋅⋅ | ⋅⋅⋅  │⛤  | | |   │         |     ✦
     |     \@@/│⍟ |☯| ⍟│ ⛤⛤    /|\    ⛤│⛤  | | |   │         |
     |      \/╭┴━━━┷━━━┴╮    ╭━━━┻━━━╮ ╰━━━┯━━━┯━━━╯         |
  ✧  |       │╭╮ ╭╮ ╭╮ │    │ ╭╮ ╭╮ │     │ ╭╮│         ✧   |
     |       ││┃ │┃ │┃ │    │ │┃ │┃ │     │ │┃│             |
     |       ╰┴┴┴┴┴┴┴┴┴┴╯    ╰┴┴┴┴┴┴┴╯     ╰┴┴┴╯             |       ⋆
 ✨   |                                                     |   ✨
     |___/\_/\_/\_/\_/\_/\_/\_/\_/\_/\_/\_/\_/\_/\/\_/\_/\___|
    ⚜️                                                                     &*
   *         ⋆                  *                ⋆           *
.·:*¨༺☆༻¨*:·.·:*¨༺ WALK IN THE PEOPLES' DREAM OF YOU ༻¨*:·.·:*¨༺☆༻¨*:·.

EOF
    )

  (printf "~a\n" (colored-text "llm-md file creation wizard (pre-alpha)" 'bold))
  (printf wizard-banner)
  (printf "~a\n\n" (colored-text "Let's create a new LLM-MD file together" 'green))

  ;; Prompt for file path if not provided
  (define effective-file-path
    (if (and file-path (not (string=? file-path "")))
        file-path
        (prompt-text "Enter file name or path"
                     "output.md"
                     (lambda (path)
                       ;; Add .md extension if not present
                       (if (regexp-match? #rx"\\.md$" path)
                           path
                           (string-append path ".md"))))))

  ;; Check if file already exists
  (when (file-exists? effective-file-path)
    (printf "~a already exists. Overwrite? (y/n) " effective-file-path)
    (flush-output)
    (define response (read-line))
    (unless (or (equal? response "y") (equal? response "Y"))
      (printf "Operation cancelled.\n")
      (exit 0)))

  ;; Select provider with improved error handling to prevent hanging
  (define providers
    (with-handlers ([exn:fail? (lambda (e)
                                 (displayln (format "Warning: Error getting providers: ~a"
                                                    (exn-message e)))
                                 '())])
      (append (with-handlers ([exn:fail? (lambda (e) '())])
                (sort (list-custom-providers) symbol<?))
              (with-handlers ([exn:fail? (lambda (e) '())])
                (sort (hash-keys provider-configs) symbol<?)))))

  ;; Always ensure we have default providers even if listing fails
  (define provider-options
    (if (null? providers)
        (list 'anthropic 'openai) ;; Default providers if listing fails
        providers))

  (define default-provider
    (if (member 'anthropic provider-options)
        'anthropic
        (car provider-options)))

  (define selected-provider (prompt-select "Select a provider:" provider-options default-provider))

  ;; Select model with improved error handling
  (define models
    (with-handlers ([exn:fail? (lambda (e)
                                 (displayln (format "Warning: Error getting models: ~a"
                                                    (exn-message e)))
                                 '())])
      (append (with-handlers ([exn:fail? (lambda (e) '())])
                (list-custom-models selected-provider))
              (with-handlers ([exn:fail? (lambda (e) '())])
                (get-available-models selected-provider)))))

  ;; Always provide default models even if listing fails
  (define model-options
    (if (null? models)
        (list (case selected-provider
                [(openai) "gpt-4"]
                [(anthropic) "claude-3-7-sonnet-20250219"]
                [else "default-model"]))
        models))

  (define default-model
    (case selected-provider
      [(openai)
       (if (member "gpt-4" model-options)
           "gpt-4"
           (car model-options))]
      [(anthropic)
       (if (member "claude-3-7-sonnet-20250219" model-options)
           "claude-3-7-sonnet-20250219"
           (car model-options))]
      [else (car model-options)]))

  (define selected-model (prompt-select "Select a model:" model-options default-model))

  ;; Rest of the function remains unchanged
  (define-values (default-system-message default-user-message) (get-template-defaults template))
  (define system-message (prompt-input "Enter a system message:" default-system-message))
  (define user-message
    (prompt-input-multiline "Enter an initial user message (leave empty for none):"
                            (or default-user-message "")))

  (define parameters (prompt-parameters selected-model))

  ;; Create the file
  (create-llm-md-file/params effective-file-path
                             #:provider selected-provider
                             #:model selected-model
                             #:system-message system-message
                             #:user-message (if (string=? user-message "") #f user-message)
                             #:parameters parameters
                             #:template template)

  (printf "~a: ~a\n" (colored-text "Successfully created LLM-MD file" 'green) effective-file-path))

;; @function create-llm-md-file/params
;; @description Creates a new LLM-MD file with the specified parameters
;; @param file-path [path-string?] Path to the output file to create
;; @param provider [symbol?] The LLM provider to use
;; @param model [(or/c string? #f)] The model to use, or #f for provider default
;; @param system-message [string?] The system message
;; @param user-message [(or/c string? #f)] Optional initial user message
;; @param parameters [(or/c hash? #f)] Optional model parameters
;; @param template [(or/c string? #f)] Optional template name
;; @returns [void?]
(define (create-llm-md-file/params file-path
                                   #:provider [provider 'anthropic]
                                   #:model [model #f]
                                   #:system-message [system-message "You are a helpful assistant."]
                                   #:user-message [user-message #f]
                                   #:parameters [parameters #f]
                                   #:template [template #f])

  ;; Generate model URN if model is provided
  (define model-urn
    (if model
        (format "urn:llm:~a:~a" provider model)
        (format "urn:llm:~a" provider)))

  ;; Format parameters as TOML if provided
  (define parameters-toml
    (if (and parameters (not (hash-empty? parameters)))
        (format-hash-as-toml 'parameters parameters)
        ""))

  ;; Add template info to context if provided
  (define template-toml
    (if template
        (format "template = \"~a\"\n" template)
        ""))

  ;; Create file content
  (define content
    (string-append "### context >>>\n"
                   (format "system = \"~a\"\n" (escape-string system-message))
                   (format "model = \"~a\"\n" model-urn)
                   template-toml
                   parameters-toml
                   "\n"
                   (if user-message
                       (string-append "### user >>>\n\n" user-message "\n")
                       "")))

  ;; Write to file
  (with-output-to-file file-path (λ () (display content)) #:exists 'replace)

  ;; No need for a return value as we're printing feedback in the command handler
  (void))

;; @function prompt-text
;; @description Prompts user for text input with optional default value and transformation
;; @param prompt [string?] The prompt message to display
;; @param default [string?] Default value if user presses enter
;; @param transform [(or/c #f (-> string? string?))] Optional function to transform input
;; @returns [string?] The processed user input
(define (prompt-text prompt default [transform #f])
  (printf "~a (default: ~a): \n" prompt default)
  (flush-output) ; Ensure prompt is displayed before reading input
  (let* ([input (let ([line (read-line (current-input-port) 'any)])
                  (cond
                    [(eof-object? line) ""] ; Handle EOF as empty string
                    [else (string-trim line)]))]
         [result (if (string=? input "") default input)])
    (if transform
        (transform result)
        result)))

;; @function prompt-select
;; @description Prompts user to select an item from a list
;; @param prompt [string?] The prompt message
;; @param items [list?] List of items to select from
;; @param default-item [any/c] Default selection if user presses enter
;; @returns [any/c] The selected item
(define (prompt-select prompt items default-item)
  (printf "~a\n" prompt)

  ;; Handle empty items list gracefully
  (when (null? items)
    (error 'prompt-select "No items available to select from"))

  ;; Print options with default highlighted
  (for ([item items]
        [i (in-naturals 1)])
    (printf "~a. ~a~a\n"
            i
            item
            (if (equal? item default-item)
                (colored-text " (default)" 'cyan)
                "")))

  ;; Calculate default index properly
  (let ([default-index (let ([idx (index-of items default-item)])
                         (if idx
                             (+ idx 1)
                             1))])

    (printf "\nEnter number [default: ~a]: " default-index)
    (flush-output)

    (let ([input (let ([line (read-line (current-input-port) 'any)])
                   (cond
                     [(eof-object? line) ""] ; Handle EOF as empty string
                     [else (string-trim line)]))])
      (cond
        [(string=? input "")
         (if (member default-item items)
             default-item
             (begin
               (printf "Default value not in list, using first item.\n")
               (car items)))]
        [(regexp-match? #rx"^[0-9]+$" input)
         (let ([n (string->number input)])
           (if (and (> n 0) (<= n (length items)))
               (list-ref items (sub1 n))
               (begin
                 (printf "Invalid selection. Please try again.\n\n")
                 (prompt-select prompt items default-item))))]
        [else
         (printf "Invalid input. Please enter a number.\n\n")
         (prompt-select prompt items default-item)]))))

;; @function prompt-input
;; @description Prompts user for text input
;; @param prompt [string?] The prompt message
;; @param default [string?] Default value if user presses enter
;; @returns [string?] The user input
(define (prompt-input prompt default [multiline? #f])
  (printf "~a\n" prompt)
  (when (and default (not (string=? default "")))
    (printf "[default: ~a]\n" default))

  (if multiline?
      (begin
        (printf
         "Enter your text (can be multiple lines, finish with a line containing only '.'):\n> ")
        (flush-output)
        (let ([lines '()])
          (let read-loop ()
            (let ([line (let ([l (read-line (current-input-port) 'any)]) (if (eof-object? l) "" l))])
              (cond
                [(string=? (string-trim line) ".")
                 (let ([result (string-join (reverse lines) "\n")])
                   (if (string=? result "") default result))]
                [else
                 (set! lines (cons line lines))
                 (printf "> ")
                 (flush-output)
                 (read-loop)])))))
      (begin
        (printf "> ") ; Remove newline after prompt
        (flush-output) ; Ensure prompt is displayed before reading input
        (let ([input (let ([line (read-line (current-input-port) 'any)])
                       (cond
                         [(eof-object? line) ""] ; Handle EOF properly
                         [else (string-trim line)]))])
          (if (string=? input "") default input)))))

;; @function prompt-input-multiline
;; @description Prompts user for multi-line text input
;; @param prompt [string?] The prompt message
;; @param default [string?] Default value if user presses enter
;; @returns [string?] The user input as a multi-line string
(define (prompt-input-multiline prompt default)
  (printf "~a\n" prompt)
  (when (not (string=? default ""))
    (printf "[default: ~a]\n" default))
  (printf "Enter your message (can be multiple lines).\nType a line with just '.' to finish:\n> ")
  (flush-output)

  (define lines '())
  (let read-loop ()
    (define line (read-line))
    (cond
      [(string=? (string-trim line) ".")
       (let ([result (string-join (reverse lines) "\n")]) (if (string=? result "") default result))]
      [else
       (set! lines (cons line lines))
       (printf "> ")
       (flush-output)
       (read-loop)])))

;; @function prompt-parameters
;; @description Prompts for model parameters
;; @param model [string?] The model name
;; @returns [hash?] Hash of parameters
(define (prompt-parameters model)
  (define params (make-hash))

  (printf "Would you like to set model parameters? (y/n) [n]: ")
  (define response (string-downcase (string-trim (read-line))))

  (when (or (equal? response "y") (equal? response "yes"))
    (printf "\n~a\n" (colored-text "Temperature controls response randomness (0.0-2.0)" 'cyan))
    (printf "Enter temperature [0.7]: ")
    (define temp-input (string-trim (read-line)))
    (unless (string=? temp-input "")
      (hash-set! params 'temperature (string->number temp-input)))

    (printf "\n~a\n" (colored-text "Max completion tokens limits response length" 'cyan))
    (printf "Enter max completion tokens [leave empty for default]: ")
    (define tokens-input (string-trim (read-line)))
    (unless (string=? tokens-input "")
      (hash-set! params 'max_completion_tokens (string->number tokens-input)))
    ;; Conditionally prompt for reasoning effort for supported models
    (when (or (string-prefix? model "o") (string-prefix? model "gpt-4.1"))
      (printf "\n~a\n" (colored-text "Set reasoning effort (low, medium, high)" 'cyan))
      (printf "Enter reasoning effort [leave empty for default]: ")
      (define effort-input (string-trim (read-line)))
      (unless (string=? effort-input "")
        (hash-set! params 'reasoning (hash 'effort effort-input))))

    (printf "\nEnable thinking capabilities? (y/n) [n]: ")
    (define thinking-input (string-downcase (string-trim (read-line))))
    (when (or (equal? thinking-input "y") (equal? thinking-input "yes"))
      (define thinking-params (make-hash))
      (hash-set! thinking-params 'type "enabled")

      (printf "Enter thinking budget in tokens [4000]: ")
      (define budget-input (string-trim (read-line)))
      (hash-set! thinking-params
                 'budget_tokens
                 (if (string=? budget-input "")
                     4000
                     (string->number budget-input)))

      (hash-set! params 'thinking thinking-params)))

  params)

;; @function format-hash-as-toml
;; @description Formats a hash table as TOML-compatible string on a single line
;; @param name [symbol?] Name of the top-level object
;; @param hash [hash?] Hash to format
;; @returns [string?] TOML-formatted string
(define (format-hash-as-toml name hash)
  ;; Changed from "parameters = {\n" to use the name parameter without newline
  (define result (format "~a = { " name))

  (define (hash->toml-helper h indent)
    (define lines '())
    (for ([(k v) (in-hash h)])
      (define key-str
        (if (symbol? k)
            (symbol->string k)
            (format "~a" k)))

      (define value-str
        (cond
          [(hash? v) (string-append "{ " (hash->toml-helper v (+ indent 2)) " }")]
          [(number? v) (number->string v)]
          [(boolean? v) (if v "true" "false")]
          [(string? v) (format "\"~a\"" (escape-string v))]
          [else (format "\"~a\"" v)]))

      (set! lines (cons (format "~a = ~a" key-str value-str) lines)))

    (string-join (reverse lines) ", "))

  (string-append result (hash->toml-helper hash 2) " }"))

;; @function escape-string
;; @description Escapes a string for TOML format
;; @param str [string?] String to escape
;; @returns [string?] Escaped string
(define (escape-string str)
  (regexp-replace* #rx"\"" str "\\\""))

;; @function index-of
;; @description Finds the index of an item in a list
;; @param lst [list?] The list to search
;; @param item [any/c] The item to find
;; @returns [(or/c exact-nonnegative-integer? #f)] Index or #f if not found
(define (index-of lst item)
  (let loop ([i 0]
             [lst lst])
    (cond
      [(null? lst) #f]
      [(equal? (car lst) item) i]
      [else (loop (add1 i) (cdr lst))])))

(module+ test
  (require rackunit
           racket/file
           racket/path
           racket/port)

  (test-case "escape-string"
    (check-equal? (escape-string "Hello \"world\"") "Hello \"\"world\"\"")
    (check-equal? (escape-string "simple") "simple")
    (check-equal? (escape-string "") "")
    (check-equal? (escape-string "\"") "\"\"")
    (check-equal? (escape-string "line1\nline2") "line1\nline2"))

  (test-case "format-hash-as-toml"
    (define test-hash (make-hash))
    (hash-set! test-hash 'temperature 0.7)
    (hash-set! test-hash 'max_completion_tokens 2000)

    (define thinking (make-hash))
    (hash-set! thinking 'enabled #t)
    (hash-set! thinking 'budget_tokens 4000)
    (hash-set! test-hash 'thinking thinking)

    (define result (format-hash-as-toml 'parameters test-hash))
    (check-true (string? result))
    (check-true (regexp-match? #rx"temperature = 0.7" result))
    (check-true (regexp-match? #rx"thinking = \\{" result))
    (check-true (regexp-match? #rx"enabled = true" result))

    ;; Test empty hash
    (define empty-result (format-hash-as-toml 'empty (make-hash)))
    (check-equal? empty-result "empty = {  }")

    ;; Test different data types
    (define type-hash (make-hash))
    (hash-set! type-hash 'string-val "test")
    (hash-set! type-hash 'number-val 42)
    (hash-set! type-hash 'bool-val #f)
    (define type-result (format-hash-as-toml 'types type-hash))
    (check-true (string-contains? type-result "string-val = \"test\""))
    (check-true (string-contains? type-result "number-val = 42"))
    (check-true (string-contains? type-result "bool-val = false")))

  (test-case "get-template-defaults"
    ;; Test basic template
    (let-values ([(sys user) (get-template-defaults "basic")])
      (check-equal? sys "You are a helpful assistant.")
      (check-equal? user "How can you help me today?"))

    ;; Test chat template
    (let-values ([(sys user) (get-template-defaults "chat")])
      (check-equal? sys "You are a conversational chat assistant.")
      (check-equal? user "Hello! Let's have a conversation."))

    ;; Test coding template
    (let-values ([(sys user) (get-template-defaults "coding")])
      (check-equal? sys "You are a programming assistant specializing in software development.")
      (check-equal? user "I need help with the following code problem:"))

    ;; Test creative template
    (let-values ([(sys user) (get-template-defaults "creative")])
      (check-equal? sys "You are a creative writing assistant.")
      (check-equal? user "Help me write a creative story about:"))

    ;; Test unknown template
    (let-values ([(sys user) (get-template-defaults "unknown")])
      (check-equal? sys "You are a helpful assistant.")
      (check-false user))

    ;; Test #f template
    (let-values ([(sys user) (get-template-defaults #f)])
      (check-equal? sys "You are a helpful assistant.")
      (check-false user))

    ;; Test empty string template
    (let-values ([(sys user) (get-template-defaults "")])
      (check-equal? sys "You are a helpful assistant.")
      (check-false user)))

  (test-case "terminal-port?"
    ;; Test with standard input (should be true in normal terminal)
    (check-true (boolean? (terminal-port? (current-input-port))))

    ;; Test with string port
    (define str-port (open-input-string "test"))
    (check-false (terminal-port? str-port))
    (close-input-port str-port)

    ;; Test with file port
    (define temp-file (make-temporary-file "terminal-test-~a"))
    (when (file-exists? temp-file)
      (delete-file temp-file))
    (call-with-output-file temp-file (λ (out) (display "test" out)))
    (define file-port (open-input-file temp-file))
    (check-false (terminal-port? file-port))
    (close-input-port file-port)
    (delete-file temp-file))

  (test-case "create-llm-md-file/params - basic"
    ;; Create a temporary file for testing
    (define temp-file (make-temporary-file "test-llm-md-~a.md"))

    ;; Test file creation with minimal parameters
    (create-llm-md-file/params temp-file
                               #:provider 'anthropic
                               #:model "claude-3-7-sonnet-20250219"
                               #:system-message "Test system message"
                               #:user-message "Test user message")

    ;; Verify file was created and has content
    (check-true (file-exists? temp-file))
    (define content (file->string temp-file))
    (check-true (string-contains? content "Test system message"))
    (check-true (string-contains? content "Test user message"))
    (check-true (string-contains? content "urn:llm:anthropic:claude-3-7-sonnet-20250219"))

    ;; Clean up
    (delete-file temp-file))

  (test-case "create-llm-md-file/params - with parameters"
    (define temp-file (make-temporary-file "test-params-~a.md"))
    (define params (make-hash))
    (hash-set! params 'temperature 0.8)
    (hash-set! params 'max_tokens 1000)

    (create-llm-md-file/params temp-file
                               #:provider 'openai
                               #:model "gpt-4"
                               #:system-message "Test with params"
                               #:parameters params)

    (define content (file->string temp-file))
    (check-true (string-contains? content "urn:llm:openai:gpt-4"))
    (check-true (string-contains? content "parameters = {"))
    (check-true (string-contains? content "temperature = 0.8"))

    (delete-file temp-file))

  (test-case "create-llm-md-file/params - no model"
    (define temp-file (make-temporary-file "test-no-model-~a.md"))

    (create-llm-md-file/params temp-file #:provider 'anthropic #:system-message "Test without model")

    (define content (file->string temp-file))
    (check-true (string-contains? content "urn:llm:anthropic"))
    (check-false (string-contains? content "urn:llm:anthropic:"))

    (delete-file temp-file))

  (test-case "create-llm-md-file/params - with template"
    (define temp-file (make-temporary-file "test-template-~a.md"))

    (create-llm-md-file/params temp-file
                               #:provider 'anthropic
                               #:system-message "Test with template"
                               #:template "coding")

    (define content (file->string temp-file))
    (check-true (string-contains? content "template = \"coding\""))

    (delete-file temp-file))

  (test-case "create-llm-md-file/params - no user message"
    (define temp-file (make-temporary-file "test-no-user-~a.md"))

    (create-llm-md-file/params temp-file
                               #:provider 'anthropic
                               #:system-message "Test without user message")

    (define content (file->string temp-file))
    (check-true (string-contains? content "Test without user message"))
    (check-false (string-contains? content "### user >>>"))

    (delete-file temp-file))

  (test-case "index-of"
    ;; Test finding existing items
    (check-equal? (index-of '("a" "b" "c") "b") 1)
    (check-equal? (index-of '("a" "b" "c") "a") 0)
    (check-equal? (index-of '("a" "b" "c") "c") 2)

    ;; Test finding non-existing item
    (check-false (index-of '("a" "b" "c") "d"))

    ;; Test empty list
    (check-false (index-of '() "a"))

    ;; Test with different data types
    (check-equal? (index-of '(1 2 3) 2) 1)
    (check-equal? (index-of '(a b c) 'b) 1)
    (check-false (index-of '(1 2 3) "2")))

  (test-case "prompt-text - simulated input"
    ;; Test with mock input
    (parameterize ([current-input-port (open-input-string "test input\n")]
                   [current-output-port (open-output-string)])
      (define result (prompt-text "Enter text" "default"))
      (check-equal? result "test input")))

  (test-case "prompt-text - default value"
    ;; Test using default when empty input
    (parameterize ([current-input-port (open-input-string "\n")]
                   [current-output-port (open-output-string)])
      (define result (prompt-text "Enter text" "default"))
      (check-equal? result "default")))

  (test-case "prompt-text - with transform"
    (parameterize ([current-input-port (open-input-string "test\n")]
                   [current-output-port (open-output-string)])
      (define result (prompt-text "Enter text" "default" string-upcase))
      (check-equal? result "TEST")))

  (test-case "prompt-select - valid selection"
    (parameterize ([current-input-port (open-input-string "2\n")]
                   [current-output-port (open-output-string)])
      (define result (prompt-select "Choose:" '("a" "b" "c") "a"))
      (check-equal? result "b")))

  (test-case "prompt-select - default selection"
    (parameterize ([current-input-port (open-input-string "\n")]
                   [current-output-port (open-output-string)])
      (define result (prompt-select "Choose:" '("a" "b" "c") "b"))
      (check-equal? result "b")))

  (test-case "prompt-select - empty items error"
    (parameterize ([current-output-port (open-output-string)])
      (check-exn exn:fail? (λ () (prompt-select "Choose:" '() "default")))))

  (test-case "prompt-input - basic"
    (parameterize ([current-input-port (open-input-string "user input\n")]
                   [current-output-port (open-output-string)])
      (define result (prompt-input "Enter:" "default"))
      (check-equal? result "user input")))

  (test-case "prompt-input - default"
    (parameterize ([current-input-port (open-input-string "\n")]
                   [current-output-port (open-output-string)])
      (define result (prompt-input "Enter:" "default"))
      (check-equal? result "default")))

  (test-case "prompt-input-multiline"
    (parameterize ([current-input-port (open-input-string "line1\nline2\n.\n")]
                   [current-output-port (open-output-string)])
      (define result (prompt-input-multiline "Enter multiline:" "default"))
      (check-equal? result "line1\nline2")))

  (test-case "prompt-input-multiline - default"
    (parameterize ([current-input-port (open-input-string ".\n")]
                   [current-output-port (open-output-string)])
      (define result (prompt-input-multiline "Enter multiline:" "default"))
      (check-equal? result "default")))

  (test-case "create-llm-md-file - non-terminal"
    ;; Test non-interactive mode
    (define temp-file (make-temporary-file "test-non-terminal-~a.md"))

    ;; Mock non-terminal input
    (parameterize ([current-input-port (open-input-string "")])
      (create-llm-md-file temp-file #:template "basic"))

    (check-true (file-exists? temp-file))
    (define content (file->string temp-file))
    (check-true (string-contains? content "You are a helpful assistant"))
    (check-true (string-contains? content "How can you help me today"))

    (delete-file temp-file))

  ;; Additional test cases to improve coverage
  (test-case "format-hash-as-toml - nested structures"
    ;; Test complex nested hash structures
    (define complex-hash (make-hash))
    (define inner-hash (make-hash))
    (hash-set! inner-hash 'inner-key "inner-value")
    (hash-set! complex-hash 'outer-key inner-hash)
    (hash-set! complex-hash 'simple-key "simple-value")
    
    (define result (format-hash-as-toml 'complex complex-hash))
    (check-true (string-contains? result "outer-key = {"))
    (check-true (string-contains? result "inner-key = \"inner-value\"")))

  (test-case "escape-string - special characters"
    ;; Test escaping of various special characters
    (check-equal? (escape-string "tab\there") "tab\there")
    (check-equal? (escape-string "newline\nhere") "newline\nhere")  
    (check-equal? (escape-string "quotes\"and\"more") "quotes\"\"and\"\"more"))

  (test-case "terminal-port? - various port types"
    ;; Test different port types for comprehensive coverage
    (define test-ports 
      (list (open-output-string)
            (open-input-string "test")))
    
    (for ([port test-ports])
      (when (input-port? port)
        (check-false (terminal-port? port))
        (close-input-port port))
      (when (output-port? port)
        (close-output-port port))))

  (test-case "prompt-select - edge cases"
    ;; Test edge cases that might not be covered
    (parameterize ([current-input-port (open-input-string "invalid\n-1\n2\n")]
                   [current-output-port (open-output-string)])
      (define result (prompt-select "Choose:" '("a" "b") "b"))
      (check-equal? result "b")))

  (test-case "prompt-text - EOF and edge cases"
    ;; Test EOF handling
    (parameterize ([current-input-port (open-input-string "")]
                   [current-output-port (open-output-string)])
      (define result (prompt-text "Enter:" "default"))
      (check-equal? result "default")))

  (test-case "index-of - edge cases"
    ;; Test edge cases for index-of function
    (check-false (index-of '() "anything"))
    (check-equal? (index-of '("single") "single") 0)
    (check-equal? (index-of '(1 2 3 4 5) 5) 4)
    (check-false (index-of '("case" "sensitive") "Case")))

  (test-case "create-llm-md-file/params - edge cases"
    ;; Test parameter edge cases
    (define temp-file (make-temporary-file "test-edge-~a.md"))
    
    ;; Test with empty parameters hash
    (create-llm-md-file/params temp-file 
                               #:provider 'test-provider 
                               #:parameters (hash))
    
    (check-true (file-exists? temp-file))
    (define content (file->string temp-file))
    (check-true (string-contains? content "urn:llm:test-provider"))
    
    (delete-file temp-file))

  (test-case "format-hash-as-toml - data type coverage"
    ;; Test different data types in TOML formatting
    (define type-test-hash (make-hash))
    (hash-set! type-test-hash 'boolean-true #t)
    (hash-set! type-test-hash 'boolean-false #f)  
    (hash-set! type-test-hash 'integer 42)
    (hash-set! type-test-hash 'float 3.14)
    
    (define result (format-hash-as-toml 'types type-test-hash))
    (check-true (string-contains? result "boolean-true = true"))
    (check-true (string-contains? result "boolean-false = false"))
    (check-true (string-contains? result "integer = 42"))))
