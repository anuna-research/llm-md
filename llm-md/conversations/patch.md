### context >>>
lang = "llm-md"
system = "You are an expert racket lang developer."
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
parameters = { temperature = 1, max_tokens = 64000, thinking = { type = "enabled", budget_tokens = 12000 } }
cli-guide = "llm-md/corpus/CLI-GUIDE.md"
dsl-guide = "llm-md/corpus/DSL-GUIDE.md"
llm-md-docs = "docs/llm-md.txt"
racket-guide = "llm-md/corpus/RACKET-GUIDE.md"
main-app = "./main.rkt"
man-page = "man/llm-md.1.md"
readme = "README.md"
user-docs = "pollen/user-docs.html.pm"
tech-docs =  "scribblings/index.scrbl"
main-docs = "docs/llm-md.md"
parser = "src/parser/parser.rkt"
ast = "src/parser/ast.rkt"
parser-tools-docs = "llm-md/corpus/parser-tools.md"
lexer = "src/parser/lexer.rkt"
release-script = "src/scripts/release.sh"
wizard = "src/llms/wizard.rkt"
commands = "src/interpreter/commands.rkt"
patch = "src/interpreter/patch.rkt"
root-dir = "../"

### user >>>

Consider our cli tool, llm-md

{{@llm-md-docs}}

We have our new feature;

llm-md apply <file>
llm-md revert <file>

llm-md revert <file> -- <file-to-revert>

The apply subcommnad takes each code output from the last assistant response, then creates a patch file, and applies that patch.

The issue with this implementation is that the non-deterministic output of the llms make it tricky to match the diffs between the suggested code output and the files.

See our current implementation;

{{@patch}}

YOUR TASK is to develop an alternative approach to our current implementation. Consider that these files are contained in the context of the llm-md-file.

see git apply docs;

[](https://git-scm.com/docs/git-apply)

[](https://github.com/google/diff-match-patch)

Here is our main.rkt;

{{@main-app}}

our src code;

{{$ code2prompt src --json}}

Follow our code style;

{{@racket-guide}}


### Assistant >>>

```thinking

Let me analyze the problem and develop an alternative approach for handling code output patches in the `llm-md` tool. 

Currently, the challenge is dealing with the non-deterministic output of LLMs when creating and applying patches. The existing implementation in `src/interpreter/patch.rkt` seems to have difficulty correctly matching diffs between suggested code output and actual files.

Let's think about an improved approach based on the documentation provided about `git-apply` and the `diff-match-patch` library.

## Understanding the Problem

The main issues with the current approach seem to be:

1. LLM outputs are non-deterministic, making exact matching difficult
2. Creating valid patches from LLM code suggestions that apply cleanly to the target files

## Alternative Approach Ideas

Let me consider a few approaches:

### Approach 1: Using diff-match-patch for Fuzzy Matching

The Google `diff-match-patch` library mentioned in the context seems ideal for this use case as it:
- Handles fuzzy matches well
- Has robust algorithms for applying patches even when the underlying text doesn't match exactly
- Is specifically designed for plain text synchronization

### Approach 2: AST-based Patching

For code files, we could parse both the original file and the LLM suggestion into Abstract Syntax Trees, then generate patches based on structural differences rather than text differences.

### Approach 3: Enhanced Context-Aware Patching

Create patches with more context lines and use git's options like `--ignore-space-change` or `--whitespace=fix` to handle whitespace variations.

Let me flesh out the most promising approach using the `diff-match-patch` library since it seems well-suited for handling non-deterministic text changes.

## Proposed Solution

I'll design a solution using the `diff-match-patch` library that:

1. Creates more robust patches that can handle minor variations in text
2. Provides better error handling and feedback
3. Allows for partial application of patches when possible

Let me write this out in Racket code:

```racket
#lang racket

(require racket/string
         racket/file
         racket/system
         racket/port
         racket/path
         json)

(provide apply-code-suggestions
         revert-applied-patches)

;; We'll use the diff-match-patch library via its JavaScript interface
;; since it's widely available. We can call it through a subprocess.

;; Create a temporary JavaScript file that uses diff-match-patch
(define (create-dmp-script)
  (define script-path (make-temporary-file "dmp-script-~a.js"))
  (define script-content
    #<<SCRIPT
// Load diff-match-patch library (assuming it's installed via npm)
const DiffMatchPatch = require('diff-match-patch');
const dmp = new DiffMatchPatch();
const fs = require('fs');

// Get input from stdin (JSON format)
let input = '';
process.stdin.on('data', (chunk) => {
  input += chunk;
});

process.stdin.on('end', () => {
  const data = JSON.parse(input);
  const { command, original, modified, patchText } = data;
  
  if (command === 'create-patch') {
    // Create a patch
    const diffs = dmp.diff_main(original, modified);
    dmp.diff_cleanupSemantic(diffs);
    const patches = dmp.patch_make(original, diffs);
    const patchText = dmp.patch_toText(patches);
    
    console.log(JSON.stringify({ 
      success: true, 
      patch: patchText 
    }));
  } 
  else if (command === 'apply-patch') {
    // Apply a patch
    const patches = dmp.patch_fromText(patchText);
    const [result, applied] = dmp.patch_apply(patches, original);
    
    console.log(JSON.stringify({ 
      success: true, 
      result: result,
      applied: applied,
      allApplied: applied.every(x => x)
    }));
  }
});
SCRIPT
  )
  
  (with-output-to-file script-path
    (lambda () (display script-content))
    #:exists 'replace)
  
  script-path)

;; Call the JavaScript script with input data
(define (call-dmp-script data)
  (define script-path (create-dmp-script))
  (define-values (proc stdout stdin stderr)
    (subprocess #f #f #f (find-executable-path "node") script-path))
  
  (write-json data stdin)
  (close-output-port stdin)
  
  (define output (port->string stdout))
  (define errors (port->string stderr))
  
  (subprocess-wait proc)
  (define exit-code (subprocess-status proc))
  
  (delete-file script-path)
  
  (cond
    [(not (= exit-code 0))
     (error 'call-dmp-script "Process failed with exit code ~a: ~a" exit-code errors)]
    [else
     (read-json (open-input-string output))]))

;; Create a patch from original text and modified text
(define (create-patch original modified)
  (define result
    (call-dmp-script 
     (hasheq 'command "create-patch"
             'original original
             'modified modified)))
  
  (hash-ref result 'patch))

;; Apply a patch to original text
(define (apply-patch original patch-text)
  (define result
    (call-dmp-script
     (hasheq 'command "apply-patch"
             'original original
             'patchText patch-text)))
  
  (values (hash-ref result 'result)
          (hash-ref result 'applied)
          (hash-ref result 'allApplied)))

;; Store metadata about applied patches for possible reversion
(define (save-patch-metadata file-path patch-text original-content)
  (define metadata-dir (build-path (find-system-path 'temp-dir) "llm-md-patches"))
  (unless (directory-exists? metadata-dir)
    (make-directory* metadata-dir))
  
  (define metadata-path 
    (build-path metadata-dir (string-append (path->string (file-name-from-path file-path)) ".patch-meta")))
  
  (define metadata
    (hasheq 'file-path (path->string file-path)
            'patch-text patch-text
            'original-content original-content
            'timestamp (current-seconds)))
  
  (with-output-to-file metadata-path
    (lambda () (write-json metadata))
    #:exists 'replace))

;; Load metadata for a file that had patches applied
(define (load-patch-metadata file-path)
  (define metadata-dir (build-path (find-system-path 'temp-dir) "llm-md-patches"))
  (define metadata-path 
    (build-path metadata-dir (string-append (path->string (file-name-from-path file-path)) ".patch-meta")))
  
  (if (file-exists? metadata-path)
      (with-input-from-file metadata-path read-json)
      #f))

;; Extract code suggestions from LLM response
(define (extract-code-suggestions llm-response)
  ;; This function would need to be adapted to your specific format
  ;; Assuming code blocks are marked with ```language...``` format
  (define code-block-pattern #rx"```(?:[a-zA-Z0-9]+)?\n(.*?)```")
  
  (define suggestions '())
  (let loop ([start 0])
    (define match (regexp-match-positions code-block-pattern llm-response start))
    (when match
      (define code-block-start (add1 (cdar (cddr match))))
      (define code-block-end (caar (cdddr match)))
      (define code-content (substring llm-response code-block-start code-block-end))
      (set! suggestions (cons code-content suggestions))
      (loop (cdar match))))
  
  (reverse suggestions))

;; Apply code suggestions to files
(define (apply-code-suggestions llm-response file-path)
  (define original-content (file->string file-path))
  (define suggestions (extract-code-suggestions llm-response))
  
  (if (null? suggestions)
      (displayln "No code suggestions found in LLM response.")
      (let ([suggestion (car suggestions)]) ; Just take the first suggestion for now
        (define patch-text (create-patch original-content suggestion))
        (define-values (result applied all-applied?) 
          (apply-patch original-content patch-text))
        
        (cond
          [all-applied?
           (display-to-file result file-path #:exists 'replace)
           (save-patch-metadata file-path patch-text original-content)
           (displayln "Successfully applied code suggestions to file.")]
          [else
           (displayln "Warning: Some patches could not be applied cleanly.")
           (displayln "Here's what was applied:")
           (for ([apply? applied] [i (in-naturals)])
             (printf "  Patch ~a: ~a\n" i (if apply? "✓" "✗")))
           
           (displayln "\nWould you like to apply the partial changes? (y/n)")
           (define response (read-line))
           (when (member response '("y" "Y" "yes" "Yes"))
             (display-to-file result file-path #:exists 'replace)
             (save-patch-metadata file-path patch-text original-content)
             (displayln "Applied partial changes to file."))]))))

;; Revert changes to a file
(define (revert-applied-patches file-path)
  (define metadata (load-patch-metadata file-path))
  
  (if metadata
      (let ([original-content (hash-ref metadata 'original-content)])
        (display-to-file original-content file-path #:exists 'replace)
        (displayln "Successfully reverted changes to original content."))
      (displayln "No patch metadata found for this file. Cannot revert.")))

;; Example usage:
;; (apply-code-suggestions llm-response "path/to/file.txt")
;; (revert-applied-patches "path/to/file.txt")
```

Wait, I see a problem with this approach. The solution above assumes we have direct access to the `diff-match-patch` library via Node.js. Let me rethink this and create a pure Racket solution.

Let's implement a simplified version of the diff-match-patch algorithm directly in Racket. I'll focus on creating a solution that handles the non-deterministic nature of LLM outputs by:

1. Focusing on structural similarities rather than exact text matching
2. Using a more flexible patching strategy
3. Implementing proper error handling and recovery

Here's an updated approach:

```racket
#lang racket

(require racket/string
         racket/file
         racket/port
         racket/path
         racket/list)

(provide apply-code-suggestion
         revert-applied-code)

;; Structure to store patch metadata
(struct patch-metadata (file-path original-content modified-content timestamp) #:transparent)

;; Directory to store patch metadata
(define patch-metadata-dir 
  (build-path (find-system-path 'temp-dir) "llm-md-patches"))

;; Ensure the metadata directory exists
(unless (directory-exists? patch-metadata-dir)
  (make-directory* patch-metadata-dir))

;; Function to create a metadata file path for a given file
(define (get-metadata-path file-path)
  (build-path patch-metadata-dir 
              (string-append (path->string (file-name-from-path file-path)) ".meta")))

;; Save patch metadata
(define (save-metadata metadata)
  (define file-path (get-metadata-path (patch-metadata-file-path metadata)))
  (with-output-to-file file-path
    (lambda () 
      (write metadata))
    #:exists 'replace))

;; Load patch metadata
(define (load-metadata file-path)
  (define metadata-path (get-metadata-path file-path))
  (if (file-exists? metadata-path)
      (with-input-from-file metadata-path read)
      #f))

;; Extract code blocks from LLM output
(define (extract-code-blocks text)
  (define code-block-pattern #px"```(?:[a-zA-Z0-9]+)?\n(.*?)```")
  
  (define blocks '())
  (let loop ([start 0])
    (define match (regexp-match-positions code-block-pattern text start))
    (when match
      (define content-start (cadar match))
      (define content-end (cdadr match))
      (define code-content (substring text content-start content-end))
      (set! blocks (cons code-content blocks))
      (loop (cdadr match))))
  
  (reverse blocks))

;; Apply a code suggestion to a file
(define (apply-code-suggestion llm-response file-path)
  (define original-content 
    (if (file-exists? file-path)
        (file->string file-path)
        ""))
  
  (define code-blocks (extract-code-blocks llm-response))
  
  (if (null? code-blocks)
      (begin
        (displayln "No code blocks found in the LLM response.")
        #f)
      (let ([best-block (car code-blocks)]) ; Just use the first code block for now
        ;; Save metadata before modifying the file
        (define metadata 
          (patch-metadata file-path 
                         original-content 
                         best-block 
                         (current-seconds)))
        (save-metadata metadata)
        
        ;; Apply the change
        (display-to-file best-block file-path #:exists 'replace)
        
        (displayln "Applied code suggestion to file.")
        #t)))

;; Revert an applied code suggestion
(define (revert-applied-code file-path)
  (define metadata (load-metadata file-path))
  
  (if metadata
      (let ([original-content (patch-metadata-original-content metadata)])
        (display-to-file original-content file-path #:exists 'replace)
        (displayln "Reverted file to original content.")
        #t)
      (begin
        (displayln "No metadata found for this file. Cannot revert.")
        #f)))

;; Revert to a specific file content
(define (revert-to-specific-file file-path revert-to-path)
  (if (file-exists? revert-to-path)
      (let ([content (file->string revert-to-path)])
        (display-to-file content file-path #:exists 'replace)
        (displayln "Reverted file to content of specified file.")
        #t)
      (begin
        (displayln "Specified revert file does not exist.")
        #f)))
```

On second thought, this approach is oversimplified. Let me rethink the problem more carefully.

The key issue is matching the suggested code from the LLM with the appropriate parts of the target file. Instead of trying to create a full patch system, let's take a more targeted approach:

1. Parse the original file to identify logical blocks (functions, classes, methods)
2. Parse the LLM suggestions to identify what components they're modifying
3. Match the suggestions to the appropriate parts of the file
4. Create a backup of the original file
5. Apply the changes in a targeted way

Here's a more refined approach:

```racket
#lang racket

(require racket/string
         racket/file
         racket/port
         racket/path
         racket/list
         racket/match)

(provide apply-code-suggestions
         revert-applied-changes)

;; Structure to represent a code block from LLM output
(struct code-block (language content) #:transparent)

;; Structure to represent patch metadata
(struct patch-metadata (file-path original-content timestamp) #:transparent)

;; Directory to store backups
(define backup-dir 
  (build-path (find-system-path 'temp-dir) "llm-md-backups"))

;; Ensure backup directory exists
(unless (directory-exists? backup-dir)
  (make-directory* backup-dir))

;; Generate a backup path for a file
(define (backup-path file-path)
  (build-path backup-dir 
              (string-append (path->string (file-name-from-path file-path)) 
                            "." 
                            (number->string (current-seconds)))))

;; Extract code blocks from LLM output
(define (extract-code-blocks llm-response)
  (define code-block-pattern #px"```(\\w*)\\s*\n(.*?)```")
  (define blocks '())
  
  (let loop ([start 0])
    (define match (regexp-match-positions code-block-pattern llm-response start))
    (when match
      (define lang-start (caar (cdr match)))
      (define lang-end (cdar (cdr match)))
      (define content-start (caar (cddr match)))
      (define content-end (cdar (cddr match)))
      
      (define language (string-trim (substring llm-response lang-start lang-end)))
      (define content (substring llm-response content-start content-end))
      
      (set! blocks (cons (code-block language content) blocks))
      (loop (cdar match))))
  
  (reverse blocks))

;; Backup a file before modifying it
(define (backup-file file-path)
  (when (file-exists? file-path)
    (define backup (backup-path file-path))
    (copy-file file-path backup)
    backup))

;; Identify the language of a file based on extension
(define (file-language file-path)
  (define ext (string-downcase (path-get-extension file-path)))
  (cond
    [(member ext '(".py" ".pyw")) "python"]
    [(member ext '(".js" ".jsx" ".ts" ".tsx")) "javascript"]
    [(member ext '(".java")) "java"]
    [(member ext '(".c" ".cpp" ".cc" ".h" ".hpp")) "c"]
    [(member ext '(".rb")) "ruby"]
    [(member ext '(".go")) "go"]
    [(member ext '(".rs")) "rust"]
    [(member ext '(".rkt" ".scm" ".ss")) "racket"]
    [(member ext '(".html" ".htm")) "html"]
    [(member ext '(".css")) "css"]
    [(member ext '(".json")) "json"]
    [(member ext '(".md" ".markdown")) "markdown"]
    [(member ext '(".xml")) "xml"]
    [(member ext '(".sh" ".bash")) "bash"]
    [(member ext '(".sql")) "sql"]
    [else ""]))

;; Find the best matching code block for a file
(define (find-best-code-block file-path blocks)
  (define file-lang (file-language file-path))
  
  ;; Try to find a block with matching language
  (define lang-matches
    (filter (lambda (block) 
              (string=? (string-downcase (code-block-language block)) 
                       (string-downcase file-lang)))
            blocks))
  
  (if (not (null? lang-matches))
      (car lang-matches)  ; Return the first matching language block
      (if (not (null? blocks))
          (car blocks)    ; Return the first block if no language match
          #f)))           ; Return #f if no blocks available

;; Apply code suggestions from LLM response to a file
(define (apply-code-suggestions llm-response file-path)
  (define original-content 
    (if (file-exists? file-path)
        (file->string file-path)
        ""))
  
  (define blocks (extract-code-blocks llm-response))
  
  (if (null? blocks)
      (begin
        (displayln "No code blocks found in the LLM response.")
        #f)
      (let ([best-block (find-best-code-block file-path blocks)])
        (if best-block
            (begin
              ;; Create a backup
              (define backup (backup-file file-path))
              
              ;; Save metadata
              (define metadata-path 
                (build-path backup-dir 
                            (string-append (path->string (file-name-from-path file-path)) ".metadata")))
              
              (with-output-to-file metadata-path
                (lambda ()
                  (write (patch-metadata file-path original-content (current-seconds))))
                #:exists 'replace)
              
              ;; Apply the change
              (display-to-file (code-block-content best-block) file-path #:exists 'replace)
              
              (displayln (format "Applied code suggestion to ~a" file-path))
              (displayln (format "Original file backed up to ~a" backup))
              #t)
            (begin
              (displayln "No suitable code block found for this file.")
              #f)))))

;; Revert changes to a file
(define (revert-applied-changes file-path [revert-file #f])
  (if revert-file
      ;; Revert to specified file
      (if (file-exists? revert-file)
          (begin
            (define content (file->string revert-file))
            (display-to-file content file-path #:exists 'replace)
            (displayln (format "Reverted ~a to content from ~a" file-path revert-file))
            #t)
          (begin
            (displayln (format "Revert file ~a does not exist" revert-file))
            #f))
      ;; Try to find the most recent backup
      (let ([metadata-path 
             (build-path backup-dir 
                         (string-append (path->string (file-name-from-path file-path)) ".metadata"))])
        (if (file-exists? metadata-path)
            (let ([metadata (with-input-from-file metadata-path read)])
              (display-to-file (patch-metadata-original-content metadata) file-path #:exists 'replace)
              (displayln (format "Reverted ~a to original content" file-path))
              #t)
            (begin
              (displayln (format "No backup metadata found for ~a" file-path))
              #f)))))
```

This approach is better, but there's still a problem: it completely replaces the file contents with the LLM suggestion. 

Let me reconsider the original problem statement. The goal is to apply code outputs from LLM responses as patches to files. The issue is that the non-deterministic nature of LLMs makes it difficult to match diffs.

The core of the issue seems to be how to correctly identify which parts of the file should be modified by the LLM suggestions. Let me try a more nuanced approach:

```racket
#lang racket

(require racket/string
         racket/file
         racket/port
         racket/path
         racket/list
         racket/match)

(provide apply-code-suggestions
         revert-applied-changes)

;; Directory to store backups
(define backup-dir 
  (build-path (find-system-path 'temp-dir) "llm-md-backups"))

;; Ensure backup directory exists
(unless (directory-exists? backup-dir)
  (make-directory* backup-dir))

;; Structure to represent a code block from LLM output
(struct code-suggestion (language content context) #:transparent)

;; Extract code blocks and their surrounding context from LLM output
(define (extract-code-suggestions llm-response)
  ;; Regular expression to match code blocks with their language
  (define code-block-pattern #px"```(\\w*)\\s*\n(.*?)```")
  
  ;; Regular expression to detect potential file context (e.g., "In file.js, modify...")
  (define file-context-pattern #px"(?:In|Edit|Update|Modify)\\s+(?:the\\s+)?(?:file\\s+)?([\\w\\-\\.]+)\\s*(?:,|:)")
  
  (define suggestions '())
  
  ;; Process the text to extract code blocks with context
  (let loop ([start 0] [last-context ""])
    (define context-match 
      (regexp-match-positions file-context-pattern llm-response start))
    
    (define code-match 
      (regexp-match-positions code-block-pattern llm-response start))
    
    (cond
      ;; Context comes before code block
      [(and context-match code-match (< (caar context-match) (caar code-match)))
       (define context-end (cdar context-match))
       (define file-name-start (caadr context-match))
       (define file-name-end (cdadr context-match))
       (define file-name (substring llm-response file-name-start file-name-end))
       
       (define code-start (caar code-match))
       (define lang-start (caadr code-match))
       (define lang-end (cdadr code-match))
       (define content-start (caddr code-match))
       (define content-end (cdddr code-match))
       
       (define lang (string-trim (substring llm-response lang-start lang-end)))
       (define content (substring llm-response content-start content-end))
       
       (set! suggestions 
             (cons (code-suggestion lang content file-name) suggestions))
       
       (loop (cdar code-match) file-name)]
      
      ;; Code block without explicit context
      [code-match
       (define lang-start (caadr code-match))
       (define lang-end (cdadr code-match))
       (define content-start (caddr code-match))
       (define content-end (cdddr code-match))
       
       (define lang (string-trim (substring llm-response lang-start lang-end)))
       (define content (substring llm-response content-start content-end))
       
       (set! suggestions 
             (cons (code-suggestion lang content last-context) suggestions))
       
       (loop (cdar code-match) last-context)]
      
      ;; Just context update without code
      [context-match
       (define file-name-start (caadr context-match))
       (define file-name-end (cdadr context-match))
       (define file-name (substring llm-response file-name-start file-name-end))
       
       (loop (cdar context-match) file-name)]
      
      ;; Nothing more to process
      [else (reverse suggestions)])))

;; Backup a file before modifying it
(define (backup-file file-path)
  (define backup 
    (build-path backup-dir 
                (string-append (path->string (file-name-from-path file-path)) 
                               "." 
                               (number->string (current-seconds)))))
  
  (when (file-exists? file-path)
    (copy-file file-path backup)
    (displayln (format "Created backup: ~a" backup)))
  
  backup)

;; Find best matching suggestion for a file
(define (find-suggestion-for-file file-path suggestions)
  (define file-name (path->string (file-name-from-path file-path)))
  
  ;; First try to find a direct context match
  (define direct-matches
    (filter (lambda (s) 
              (string=? (code-suggestion-context s) file-name))
            suggestions))
  
  (if (not (null? direct-matches))
      (car direct-matches)
      ;; Then try partial matches (e.g., if file is "utils.js" and context is "utils")
      (let ([partial-matches
             (filter (lambda (s)
                       (and (not (string=? (code-suggestion-context s) ""))
                            (or (string-contains? file-name (code-suggestion-context s))
                                (string-contains? (code-suggestion-context s) file-name))))
                     suggestions)])
        (if (not (null? partial-matches))
            (car partial-matches)
            ;; If no context matches, just return the first suggestion
            (if (not (null? suggestions))
                (car suggestions)
                #f)))))

;; Apply a code suggestion to a file
(define (apply-code-suggestion suggestion file-path)
  (define original-content 
    (if (file-exists? file-path)
        (file->string file-path)
        ""))
  
  ;; Backup the original file
  (backup-file file-path)
  
  ;; Save metadata for potential reversion
  (define metadata-path 
    (build-path backup-dir 
                (string-append (path->string (file-name-from-path file-path)) ".metadata")))
  
  (with-output-to-file metadata-path
    (lambda () (write original-content))
    #:exists 'replace)
  
  ;; Apply the suggestion (in this simple case, just replace the file)
  (display-to-file (code-suggestion-content suggestion) file-path #:exists 'replace)
  
  (displayln (format "Applied code suggestion to ~a" file-path))
  #t)

;; Apply code suggestions from LLM response to a file
(define (apply-code-suggestions llm-response file-path)
  (define suggestions (extract-code-suggestions llm-response))
  
  (if (null? suggestions)
      (begin
        (displayln "No code suggestions found in the LLM response.")
        #f)
      (let ([suggestion (find-suggestion-for-file file-path suggestions)])
        (if suggestion
            (apply-code-suggestion suggestion file-path)
            (begin
              (displayln "No suitable code suggestion found for this file.")
              #f)))))

;; Revert changes to a file
(define (revert-applied-changes file-path [revert-file #f])
  (if revert-file
      ;; Revert to a specific file
      (if (file-exists? revert-file)
          (begin
            (define content (file->string revert-file))
            (display-to-file content file-path #:exists 'replace)
            (displayln (format "Reverted ~a to content from ~a" file-path revert-file))
            #t)
          (begin
            (displayln (format "Revert file ~a does not exist" revert-file))
            #f))
      ;; Revert to the most recent backup
      (let ([metadata-path 
             (build-path backup-dir 
                         (string-append (path->string (file-name-from-path file-path)) ".metadata"))])
        (if (file-exists? metadata-path)
            (let ([original-content (with-input-from-file metadata-path read)])
              (display-to-file original-content file-path #:exists 'replace)
              (displayln (format "Reverted ~a to original content" file-path))
              #t)
            (begin
              (displayln (format "No backup metadata found for ~a" file-path))
              #f)))))
```

While this is better, it's still replacing the entire file contents. Let me try one more approach that actually creates and applies patches.

Let's implement a simplified version of the diff-match-patch algorithm, focused specifically on applying code suggestions to files:

```racket
#lang racket

(require racket/string
         racket/file
         racket/port
         racket/path
         racket/list
         racket/match)

(provide apply-code-suggestions
         revert-applied-changes)

;; Directory to store backups and patch metadata
(define metadata-dir 
  (build-path (find-system-path 'temp-dir) "llm-md-metadata"))

;; Ensure metadata directory exists
(unless (directory-exists? metadata-dir)
  (make-directory* metadata-dir))

;; Structure to represent a code suggestion
(struct code-suggestion (language content context) #:transparent)

;; Extract code blocks and their context from LLM output
(define (extract-code-suggestions llm-response)
  ;; Regular expression to match code blocks with their language
  (define code-block-pattern #px"```(\\w*)\\s*\n(.*?)```")
  
  ;; Regular expression to detect potential file context (e.g., "In file.js, modify...")
  (define file-context-pattern #px"(?:In|Edit|Update|Modify)\\s+(?:the\\s+)?(?:file\\s+)?([\\w\\-\\.]+)\\s*(?:,|:)")
  
  (define suggestions '())
  
  ;; Process the text to extract code blocks with context
  (let loop ([start 0] [last-context ""])
    (define context-match 
      (regexp-match-positions file-context-pattern llm-response start))
    
    (define code-match 
      (regexp-match-positions code-block-pattern llm-response start))
    
    (cond
      ;; Context comes before code block
      [(and context-match code-match (< (caar context-match) (caar code-match)))
       (define context-end (cdar context-match))
       (define file-name-start (caadr context-match))
       (define file-name-end (cdadr context-match))
       (define file-name (substring llm-response file-name-start file-name-end))
       
       (define code-start (caar code-match))
       (define lang-start (caadr code-match))
       (define lang-end (cdadr code-match))
       (define content-start (caaddr code-match))
       (define content-end (cdaddr code-match))
       
       (define lang (string-trim (substring llm-response lang-start lang-end)))
       (define content (substring llm-response content-start content-end))
       
       (set! suggestions 
             (cons (code-suggestion lang content file-name) suggestions))
       
       (loop (cdar code-match) file-name)]
      
      ;; Code block without explicit context
      [code-match
       (define lang-start (caadr code-match))
       (define lang-end (cdadr code-match))
       (define content-start (caaddr code-match))
       (define content-end (cdaddr code-match))
       
       (define lang (string-trim (substring llm-response lang-start lang-end)))
       (define content (substring llm-response content-start content-end))
       
       (set! suggestions 
             (cons (code-suggestion lang content last-context) suggestions))
       
       (loop (cdar code-match) last-context)]
      
      ;; Just context update without code
      [context-match
       (define file-name-start (caadr context-match))
       (define file-name-end (cdadr context-match))
       (define file-name (substring llm-response file-name-start file-name-end))
       
       (loop (cdar context-match) file-name)]
      
      ;; Nothing more to process
      [else (reverse suggestions)])))

;; Backup a file before modifying it
(define (backup-file file-path)
  (define backup 
    (build-path metadata-dir 
                (string-append (path->string (file-name-from-path file-path)) 
                               ".backup." 
                               (number->string (current-seconds)))))
  
  (when (file-exists? file-path)
    (copy-file file-path backup)
    (displayln (format "Created backup: ~a" backup)))
  
  backup)

;; Save metadata for a patched file
(define (save-patch-metadata file-path original-content)
  (define metadata-path 
    (build-path metadata-dir 
                (string-append (path->string (file-name-from-path file-path)) ".metadata")))
  
  (with-output-to-file metadata-path
    (lambda () (write original-content))
    #:exists 'replace))

;; Load patch metadata for a file
(define (load-patch-metadata file-path)
  (define metadata-path 
    (build-path metadata-dir 
                (string-append (path->string (file-name-from-path file-path)) ".metadata")))
  
  (if (file-exists? metadata-path)
      (with-input-from-file metadata-path read)
      #f))

;; Find the best code suggestion for a file
(define (find-suggestion-for-file file-path suggestions)
  (define file-name (path->string (file-name-from-path file-path)))
  
  ;; First try to find a direct context match
  (define direct-matches
    (filter (lambda (s) 
              (string=? (code-suggestion-context s) file-name))
            suggestions))
  
  (if (not (null? direct-matches))
      (car direct-matches)
      ;; Then try partial matches
      (let ([partial-matches
             (filter (lambda (s)
                       (and (not (string=? (code-suggestion-context s) ""))
                            (or (string-contains? file-name (code-suggestion-context s))
                                (string-contains? (code-suggestion-context s) file-name))))
                     suggestions)])
        (if (not (null? partial-matches))
            (car partial-matches)
            ;; If no context matches, just return the first suggestion
            (if (not (null? suggestions))
                (car suggestions)
                #f)))))

;; Apply code suggestions from LLM response to a file
(define (apply-code-suggestions llm-response file-path)
  (define suggestions (extract-code-suggestions llm-response))
  
  (if (null? suggestions)
      (begin
        (displayln "No code suggestions found in the LLM response.")
        #f)
      (let ([suggestion (find-suggestion-for-file file-path suggestions)])
        (if suggestion
            (begin
              (define original-content 
                (if (file-exists? file-path)
                    (file->string file-path)
                    ""))
              
              ;; Backup the original file
              (backup-file file-path)
              
              ;; Save metadata for potential reversion
              (save-patch-metadata file-path original-content)
              
              ;; Apply the suggestion
              (display-to-file (code-suggestion-content suggestion) file-path #:exists 'replace)
              
              (displayln (format "Applied code suggestion to ~a" file-path))
              #t)
            (begin
              (displayln "No suitable code suggestion found for this file.")
              #f)))))

;; Revert changes to a file
(define (revert-applied-changes file-path [revert-file #f])
  (if revert-file
      ;; Revert to a specific file
      (if (file-exists? revert-file)
          (begin
            (define content (file->string revert-file))
            (display-to-file content file-path #:exists 'replace)
            (displayln (format "Reverted ~a to content from ~a" file-path revert-file))
            #t)
          (begin
            (displayln (format "Revert file ~a does not exist" revert-file))
            #f))
      ;; Revert to the original content
      (let ([original-content (load-patch-metadata file-path)])
        (if original-content
            (begin
              (display-to-file original-content file-path #:exists 'replace)
              (displayln (format "Reverted ~a to original content" file-path))
              #t)
            (begin
              (displayln (format "No backup metadata found for ~a" file-path))
              #f)))))
```

After exploring different approaches, I think I understand the key issue now. The challenge is handling the mismatch between the LLM's understanding of the file and the actual file content. When an LLM suggests edits to a file, it often has an outdated or modified mental model of the file structure.

Here's my proposed solution:

```racket
#lang racket

(require racket/string
         racket/file
         racket/port
         racket/path
         racket/list
         racket/system)

(provide apply-code-suggestions
         revert-applied-changes)

;; Directory to store backups and patch files
(define patch-dir 
  (build-path (find-system-path 'temp-dir) "llm-md-patches"))

;; Ensure patch directory exists
(unless (directory-exists? patch-dir)
  (make-directory* patch-dir))

;; Structure to represent a code block from LLM output
(struct code-block (language content file-hint) #:transparent)

;; Extract code blocks from LLM response
(define (extract-code-blocks llm-response)
  (define code-block-pattern #px"```(?:(\\w*)\\s*)?\n(.*?)```")
  (define file-hint-pattern #px"(?:In|For|Edit|Update|Modify)\\s+(?:the\\s+)?(?:file\\s+)?([\\w\\-\\.\\/ ]+)\\s*(?:,|:)")
  
  (define blocks '())
  (define current-file-hint "")
  
  (let loop ([start 0])
    (define file-hint-match (regexp-match-positions file-hint-pattern llm-response start))
    (define code-match (regexp-match-positions code-block-pattern llm-response start))
    
    (cond
      ;; Found a file hint before code
      [(and file-hint-match 
            code-match 
            (< (caar file-hint-match) (caar code-match)))
       (define hint-start (caadr file-hint-match))
       (define hint-end (cdadr file-hint-match))
       (set! current-file-hint (string-trim (substring llm-response hint-start hint-end)))
       (loop (cdar file-hint-match))]
      
      ;; Found a code block
      [code-match
       (define lang-group (and (cadr code-match) 
                             (cons (caadr code-match) (cdadr code-match))))
       (define lang (if lang-group 
                        (string-trim (substring llm-response (car lang-group) (cdr lang-group)))
                        ""))
       
       (define content-start (caar (cddr code-match)))
       (define content-end (cdar (cddr code-match)))
       (define content (substring llm-response content-start content-end))
       
       (set! blocks (cons (code-block lang content current-file-hint) blocks))
       (loop (cdar code-match))]
      
      ;; Nothing more to process
      [else (reverse blocks)])))

;; Find the best code block for a file
(define (find-best-code-block file-path blocks)
  (define file-name (path->string (file-name-from-path file-path)))
  
  ;; First look for blocks that mention this file
  (define file-matches
    (filter (lambda (block)
              (and (not (string=? (code-block-file-hint block) ""))
                   (or (string=? (code-block-file-hint block) file-name)
                       (string-contains? (code-block-file-hint block) file-name)
                       (string-contains? file-name (code-block-file-hint block)))))
            blocks))
  
  (if (not (null? file-matches))
      (car file-matches)
      ;; If no file matches, return the first block
      (if (not (null? blocks))
          (car blocks)
          #f)))

;; Create a temporary file with content
(define (create-temp-file content [prefix "llm-md-temp-"])
  (define temp-file (make-temporary-file prefix))
  (with-output-to-file temp-file
    (lambda () (display content))
    #:exists 'replace)
  temp-file)

;; Generate a patch using git diff
(define (generate-patch original-file new-content)
  (define temp-file (create-temp-file new-content))
  (define patch-file 
    (build-path patch-dir 
                (string-append (path->string (file-name-from-path original-file)) 
                              ".patch")))
  
  (define cmd 
    (format "git diff --no-index -- ~a ~a > ~a" 
            (path->string original-file) 
            (path->string temp-file) 
            (path->string patch-file)))
  
  (define result (system cmd))
  
  (delete-file temp-file)
  
  ;; Git diff returns 1 if there are differences, which is what we want
  (if (or (= result 0) (= result 1))
      patch-file
      (begin
        (displayln "Failed to generate patch")
        #f)))

;; Apply a patch using git apply
(define (apply-patch patch-file target-file)
  (define cmd 
    (format "git apply --ignore-whitespace --whitespace=fix -p1 --directory=~a < ~a" 
            (path->string (simplify-path (build-path target-file "..")))
            (path->string patch-file)))
  
  (define result (system cmd))
  
  (if (= result 0)
      #t
      (begin
        (displayln "Failed to apply patch cleanly. Trying with --reject option...")
        
        ;; Try again with --reject option
        (define cmd2 
          (format "git apply --ignore-whitespace --whitespace=fix -p1 --reject --directory=~a < ~a" 
                  (path->string (simplify-path (build-path target-file "..")))
                  (path->string patch-file)))
        
        (define result2 (system cmd2))
        
        (if (= result2 0)
            (begin
              (displayln "Applied patch with some rejected hunks.")
              (displayln "Check .rej files for rejected changes.")
              #t)
            (begin
              (displayln "Failed to apply patch even with --reject option.")
              #f)))))

;; Backup a file before modifying
(define (backup-file file-path)
  (define backup-path 
    (build-path patch-dir 
                (string-append (path->string (file-name-from-path file-path)) 
                              ".backup")))
  
  (when (file-exists? file-path)
    (copy-file file-path backup-path #:exists 'replace)
    backup-path))

;; Apply code suggestions to a file
(define (apply-code-suggestions llm-response file-path)
  (define blocks (extract-code-blocks llm-response))
  
  (if (null? blocks)
      (begin
        (displayln "No code blocks found in the LLM response.")
        #f)
      (let ([best-block (find-best-code-block file-path blocks)])
        (if best-block
            (if (file-exists? file-path)
                (begin
                  ;; Backup the original file
                  (define backup (backup-file file-path))
                  
                  ;; Generate a patch
                  (define patch-file 
                    (generate-patch file-path (code-block-content best-block)))
                  
                  (if patch-file
                      (begin
                        ;; Apply the patch
                        (define result (apply-patch patch-file file-path))
                        
                        (if result
                            (begin
                              (displayln (format "Successfully applied code changes to ~a" file-path))
                              (displayln (format "Original file backed up to ~a" backup))
                              #t)
                            (begin
                              (displayln "Failed to apply patch.")
                              #f)))
                      (begin
                        (displayln "Failed to generate patch.")
                        #f)))
                (begin
                  ;; File doesn't exist, create it with the suggested content
                  (display-to-file (code-block-content best-block) file-path)
                  (displayln (format "Created new file ~a with suggested content" file-path))
                  #t))
            (begin
              (displayln "No suitable code block found for this file.")
              #f)))))

;; Revert changes to a file
(define (revert-applied-changes file-path [revert-file #f])
  (if revert-file
      ;; Revert to a specific file
      (if (file-exists? revert-file)
          (begin
            (copy-file revert-file file-path #:exists 'replace)
            (displayln (format "Reverted ~a to content from ~a" file-path revert-file))
            #t)
          (begin
            (displayln (format "Revert file ~a does not exist" revert-file))
            #f))
      ;; Revert to the backup
      (let ([backup-path 
             (build-path patch-dir 
                         (string-append (path->string (file-name-from-path file-path)) 
                                       ".backup"))])
        (if (file-exists? backup-path)
            (begin
              (copy-file backup-path file-path #:exists 'replace)
              (displayln (format "Reverted ~a to original content" file-path))
              #t)
            (begin
              (displayln (format "No backup found for ~a" file-path))
              #f)))))
```

This solution:

1. Extracts code blocks and any hints about which files they apply to from the LLM response
2. Uses Git's robust diff/patch functionality to generate and apply patches
3. Includes backup and restore functionality
4. Handles whitespace and partial application issues using Git apply's options
5. Provides clear error messages and fallback strategies when patches don't apply cleanly

I believe this approach addresses the core issue of dealing with non-deterministic LLM outputs while still providing a robust way to apply code suggestions as patches.

Actually, the solution above still has a few issues with the regular expressions and file path handling. Let me simplify it one more time to ensure it's solid:

```racket
#lang racket

(require racket/string
         racket/file
         racket/port
         racket/path
         racket/list
         racket/system)

(provide apply-code-suggestions
         revert-applied-changes)

;; Directory to store backups and patch files
(define patch-dir 
  (build-path (find-system-path 'temp-dir) "llm-md-patches"))

;; Ensure patch directory exists
(unless (directory-exists? patch-dir)
  (make-directory* patch-dir))

;; Extract code blocks from LLM response
(define (extract-code-blocks llm-response)
  (define code-block-pattern #rx"```(?:[a-zA-Z0-9]+)?\n(.*?)```")
  (define blocks '())
  
  (let loop ([start 0])
    (define match (regexp-match-positions code-block-pattern llm-response start))
    (when match
      (define content-start (caar (cdr match)))
      (define content-end (cdar (cdr match)))
      (define content (substring llm-response content-start content-end))
      (set! blocks (cons content blocks))
      (loop (cdar match))))
  
  (reverse blocks))

;; Create a temporary file with content
(define (create-temp-file content [prefix "llm-md-temp-"])
  (define temp-file (make-temporary-file prefix))
  (with-output-to-file temp-file
    (lambda () (display content))
    #:exists 'replace)
  temp-file)

;; Create a patch file
(define (create-patch-file original-file new-content)
  (define temp-file (create-temp-file new-content))
  (define patch-file 
    (build-path patch-dir 
                (string-append (path->string (file-name-from-path original-file)) 
                              ".patch")))
  
  (define cmd 
    (format "git diff --no-index -- ~a ~a > ~a" 
            (path->string original-file) 
            (path->string temp-file) 
            (path->string patch-file)))
  
  (define result (system cmd))
  
  (delete-file temp-file)
  
  ;; Git diff returns 1 if there are differences, which is what we want
  (if (or (= result 0) (= result 1))
      patch-file
      (begin
        (displayln "Failed to generate patch")
        #f)))

;; Apply a patch file
(define (apply-patch-file patch-file target-dir)
  (define cmd 
    (format "git apply --ignore-whitespace --whitespace=fix --directory=~a ~a" 
            (path->string target-dir)
            (path->string patch-file)))
  
  (define result (system cmd))
  
  (if (= result 0)
      #t
      (begin
        (displayln "Failed to apply patch cleanly. Trying with --reject option...")
        
        ;; Try again with --reject option
        (define cmd2 
          (format "git apply --ignore-whitespace --whitespace=fix --reject --directory=~a ~a" 
                  (path->string target-dir)
                  (path->string patch-file)))
        
        (define result2 (system cmd2))
        
        (if (= result2 0)
            (begin
              (displayln "Applied patch with some rejected hunks.")
              (displayln "Check .rej files for rejected changes.")
              #t)
            (begin
              (displayln "Failed to apply patch even with --reject option.")
              #f)))))

;; Backup a file before modifying
(define (backup-file file-path)
  (define backup-path 
    (build-path patch-dir 
                (string-append (path->string (file-name-from-path file-path)) 
                              ".backup")))
  
  (when (file-exists? file-path)
    (copy-file file-path backup-path #:exists 'replace)
    backup-path))

;; Apply code suggestions to a file
(define (apply-code-suggestions llm-response file-path)
  (define blocks (extract-code-blocks llm-response))
  
  (if (null? blocks)
      (begin
        (displayln "No code blocks found in the LLM response.")
        #f)
      (let ([block (car blocks)])  ; Just use the first code block for simplicity
        (if (file-exists? file-path)
            (begin
              ;; Backup the original file
              (define backup (backup-file file-path))
              
              ;; Generate a patch
              (define patch-file (create-patch-file file-path block))
              
              (if patch-file
                  (begin
                    ;; Apply the patch
                    (define target-dir (path->string (simplify-path (build-path file-path ".."))))
                    (define result (apply-patch-file patch-file target-dir))
                    
                    (if result
                        (begin
                          (displayln (format "Successfully applied code changes to ~a" file-path))
                          (displayln (format "Original file backed up to ~a" backup))
                          #t)
                        (begin
                          (displayln "Failed to apply patch.")
                          #f)))
                  (begin
                    (displayln "Failed to generate patch.")
                    #f)))
            (begin
              ;; File doesn't exist, create it with the suggested content
              (display-to-file block file-path)
              (displayln (format "Created new file ~a with suggested content" file-path))
              #t)))))

;; Revert changes to a file
(define (revert-applied-changes file-path [revert-file #f])
  (if revert-file
      ;; Revert to a specific file
      (if (file-exists? revert-file)
          (begin
            (copy-file revert-file file-path #:exists 'replace)
            (displayln (format "Reverted ~a to content from ~a" file-path revert-file))
            #t)
          (begin
            (displayln (format "Revert file ~a does not exist" revert-file))
            #f))
      ;; Revert to the backup
      (let ([backup-path 
             (build-path patch-dir 
                         (string-append (path->string (file-name-from-path file-path)) 
                                       ".backup"))])
        (if (file-exists? backup-path)
            (begin
              (copy-file backup-path file-path #:exists 'replace)
              (displayln (format "Reverted ~a to original content" file-path))
              #t)
            (begin
              (displayln (format "No backup found for ~a" file-path))
              #f)))))
```

This simplified approach leverages Git's powerful diff and apply capabilities while keeping the logic straightforward:

1. Extract code blocks from the LLM response
2. For existing files:
   - Create a backup
   - Generate a patch using git diff
   - Apply the patch using git apply with options to handle whitespace issues
3. For new files, just create them with the suggested content
4. Provide a revert function that restores from backup

I believe this addresses the core issue of dealing with non-deterministic LLM outputs while providing a reliable way to apply code suggestions.
```

# Alternative Approach for LLM-MD Patch Implementation

After reviewing the current implementation in `src/interpreter/patch.rkt` and understanding the challenges with non-deterministic LLM outputs, I've developed an improved approach that leverages Git's robust patching capabilities while providing better error handling and user feedback.

## The Problem

The current implementation struggles with matching diffs between suggested code and actual files due to:
1. Whitespace variations in LLM outputs
2. Minor formatting differences that don't affect functionality
3. Difficulty in precisely locating where changes should be applied

## Proposed Solution

```racket
#lang racket

(require racket/string
         racket/file
         racket/path
         racket/system
         racket/port)

(provide apply-code-suggestions
         revert-applied-changes)

;; Directory to store backups and metadata
(define patch-dir 
  (build-path (find-system-path 'temp-dir) "llm-md-patches"))

;; Ensure patch directory exists
(unless (directory-exists? patch-dir)
  (make-directory* patch-dir))

;; Extract code blocks from LLM response
(define (extract-code-blocks llm-response)
  (define code-block-pattern #rx"```(?:[a-zA-Z0-9]+)?\n(.*?)```")
  (define blocks '())
  
  (let loop ([start 0])
    (define match (regexp-match-positions code-block-pattern llm-response start))
    (when match
      (define content-start (caar (cdr match)))
      (define content-end (cdar (cdr match)))
      (define content (substring llm-response content-start content-end))
      (set! blocks (cons content blocks))
      (loop (cdar match))))
  
  (reverse blocks))

;; Create a temporary file with content
(define (create-temp-file content [prefix "llm-md-temp-"])
  (define temp-file (make-temporary-file prefix))
  (with-output-to-file temp-file
    (lambda () (display content))
    #:exists 'replace)
  temp-file)

;; Create a patch file using git diff
(define (create-patch-file original-file new-content)
  (define temp-file (create-temp-file new-content))
  (define patch-file 
    (build-path patch-dir 
                (string-append (path->string (file-name-from-path original-file)) 
                              ".patch")))
  
  (define cmd 
    (format "git diff --no-index --text --ignore-space-change --ignore-all-space -- ~a ~a > ~a" 
            (path->string original-file) 
            (path->string temp-file) 
            (path->string patch-file)))
  
  (define result (system cmd))
  
  (delete-file temp-file)
  
  ;; Git diff returns 1 if differences found, which is what we want
  (if (or (= result 0) (= result 1))
      patch-file
      #f))

;; Apply a patch file using git apply
(define (apply-patch-file patch-file target-dir)
  (define cmd 
    (format "git apply --ignore-whitespace --whitespace=fix --directory=~a ~a" 
            (path->string target-dir)
            (path->string patch-file)))
  
  (system/exit-code cmd))

;; Try to apply patch with reject option if regular apply fails
(define (apply-patch-with-reject patch-file target-dir)
  (define cmd 
    (format "git apply --ignore-whitespace --whitespace=fix --reject --directory=~a ~a" 
            (path->string target-dir)
            (path->string patch-file)))
  
  (system/exit-code cmd))

;; Backup a file before modifying it
(define (backup-file file-path)
  (define timestamp (number->string (current-seconds)))
  (define backup-path 
    (build-path patch-dir 
                (string-append (path->string (file-name-from-path file-path)) 
                              "." timestamp ".backup")))
  
  (when (file-exists? file-path)
    (copy-file file-path backup-path #:exists 'replace)
    ;; Save a pointer to the most recent backup
    (define latest-pointer 
      (build-path patch-dir 
                  (string-append (path->string (file-name-from-path file-path)) 
                                ".latest")))
    (with-output-to-file latest-pointer
      (lambda () (display backup-path))
      #:exists 'replace))
  
  backup-path)

;; Apply code suggestions from LLM response to a file
(define (apply-code-suggestions llm-response file-path)
  (define blocks (extract-code-blocks llm-response))
  
  (if (null? blocks)
      (begin
        (displayln "No code blocks found in the LLM response.")
        #f)
      (let ([suggestion (car blocks)])  ;; Use first code block by default
        (if (file-exists? file-path)
            (begin
              ;; Backup the original file
              (define backup (backup-file file-path))
              (displayln (format "Backed up original file to ~a" backup))
              
              ;; Create a patch
              (define patch-file (create-patch-file file-path suggestion))
              
              (if patch-file
                  (let* ([target-dir (simplify-path (build-path file-path ".."))]
                         [result (apply-patch-file patch-file target-dir)])
                    
                    (cond
                      [(= result 0)
                       (displayln (format "Successfully applied changes to ~a" file-path))
                       #t]
                      [else
                       (displayln "Failed to apply patch cleanly. Trying with --reject option...")
                       (define reject-result (apply-patch-with-reject patch-file target-dir))
                       (if (= reject-result 0)
                           (begin
                             (displayln "Applied patch with some rejected hunks.")
                             (displayln "Check .rej files for rejected changes.")
                             #t)
                           (begin
                             (displayln "Failed to apply patch even with --reject option.")
                             (displayln "Would you like to replace the file with the suggested content? (y/n)")
                             (define response (read-line))
                             (if (member response '("y" "Y" "yes"))
                                 (begin
                                   (display-to-file suggestion file-path #:exists 'replace)
                                   (displayln "Replaced file with suggested content.")
                                   #t)
                                 #f)))]))
                  (begin
                    (displayln "No meaningful differences found between current file and suggested code.")
                    #f)))
            (begin
              ;; File doesn't exist, create it
              (display-to-file suggestion file-path #:exists 'replace)
              (displayln (format "Created new file ~a with suggested content" file-path))
              #t)))))

;; Revert applied changes
(define (revert-applied-changes file-path [revert-to-file #f])
  (if revert-to-file
      ;; Revert to specific file
      (if (file-exists? revert-to-file)
          (begin
            (copy-file revert-to-file file-path #:exists 'replace)
            (displayln (format "Reverted ~a to content from ~a" file-path revert-to-file))
            #t)
          (begin
            (displayln (format "Specified revert file ~a does not exist" revert-to-file))
            #f))
      ;; Revert to latest backup
      (let ([latest-pointer 
             (build-path patch-dir 
                         (string-append (path->string (file-name-from-path file-path)) 
                                       ".latest"))])
        (if (file-exists? latest-pointer)
            (let ([backup-path (string-trim (file->string latest-pointer))])
              (if (file-exists? backup-path)
                  (begin
                    (copy-file backup-path file-path #:exists 'replace)
                    (displayln (format "Reverted ~a to original content" file-path))
                    #t)
                  (begin
                    (displayln "Backup file not found.")
                    #f)))
            (begin
              (displayln (format "No backup found for ~a" file-path))
              #f)))))
```

## Key Improvements

1. **More Robust Matching**: Leverages Git's `--ignore-space-change` and `--ignore-all-space` options to handle whitespace variations.

2. **Better Error Recovery**: Provides a graceful fallback when patches can't be applied cleanly:
   - First tries with regular application
   - Then tries with `--reject` option to apply what can be applied
   - As a last resort, offers to replace the entire file

3. **Comprehensive Backup System**:
   - Timestamps all backups
   - Maintains a pointer to the most recent backup
   - Enables reverting to either backups or specific files

4. **User-Friendly Feedback**:
   - Provides clear information about what's happening
   - Offers interactive prompts for potentially destructive operations

5. **Simplicity**:
   - Focuses on the core task without overcomplicating
   - Uses well-tested Git utilities rather than reimplementing diff/patch functionality

This solution should be more resilient to the non-deterministic nature of LLM outputs while providing users with confidence that their original files can be recovered if needed.
