
#lang racket

;; @title LLM-MD Command-Line Interface
;; @description Parser and evaluator for LLM-MD files
;; @author Anuna Research
;; @version 0.1.0-alpha

(require racket/cmdline
         racket/pretty
         racket/port
         racket/file
         racket/string
         "./src/parser/parser.rkt"
         "./src/llms/api.rkt"
         "./src/interpreter/evaluation.rkt"
         "./src/interpreter/environment.rkt")

(provide
 (contract-out
  [parse-and-print-llm-md (-> path-string? void?)]
  [process-llm-md (->* (path-string?) 
                       ((or/c #f path-string?) boolean?)
                       void?)]
  [format-assistant-response (-> conversation? string?)]))

;; @function parse-and-print-llm-md
;; @description Parses an LLM-MD file and pretty-prints its AST.
;; @param file-path [path-string?] Path to the LLM-MD file to parse
;; @return [void?] Prints the AST to the current output port
(define/contract (parse-and-print-llm-md file-path)
  (-> path-string? void?)
  (unless (file-exists? file-path)
    (raise-user-error 'parse-and-print-llm-md "File does not exist: ~a" file-path))
  
  (displayln (format "Parsing file: ~a" file-path))
  (with-handlers ([exn:fail? (λ (e)
                               (eprintf "Error parsing file: ~a\n" (exn-message e))
                               (raise e))])
    (with-input-from-file file-path
      (λ ()
        (let-values ([(ast start-pos end-pos) (parse-llm-md (current-input-port))])
          (pretty-print ast))))))

;; @function format-assistant-response
;; @description Formats assistant messages from a conversation for appending to files.
;; @param conv [conversation?] The conversation containing messages
;; @return [string?] Formatted assistant messages in LLM-MD format
(define/contract (format-assistant-response conv)
  (-> conversation? string?)
  (string-join
   (for/list ([msg (conversation-messages conv)]
              #:when (equal? (hash-ref msg 'role) "assistant"))
     (format "\n\n### Assistant >>>\n\n~a\n" (hash-ref msg 'content)))
   ""))

;; @function process-llm-md
;; @description Process an LLM-MD file by parsing, evaluating, and optionally saving the results.
;; @param file-path [path-string?] Path to the input LLM-MD file
;; @param output-path [(or/c #f path-string?)] Optional path for JSON output file
;; @param append-to-input? [boolean?] Whether to append assistant response to input file (default: #t)
;; @return [void?]
(define/contract (process-llm-md file-path [output-path #f] [append-to-input? #t])
  (->* (path-string?) ((or/c #f path-string?) boolean?) void?)
  
  (unless (file-exists? file-path)
    (raise-user-error 'process-llm-md "File does not exist: ~a" file-path))
  
  (displayln (format "Processing file: ~a" file-path))
  
  (with-handlers ([exn:fail? (λ (e)
                               (eprintf "Error processing file: ~a\n" (exn-message e))
                               (raise e))])
    (with-input-from-file file-path
      (λ ()
        (let-values ([(ast start-pos end-pos) (parse-llm-md (current-input-port))])
          ;; Create environment and evaluate the AST
          (define env (make-environment))
          (define conv (evaluate-llm-md ast env))
          (define json-response (conversation->json conv))
          
          ;; Print to stdout
          (displayln json-response)
          
          ;; Save to specified output file
          (when output-path
            (displayln (format "Saving response to: ~a" output-path))
            (with-output-to-file output-path
              #:exists 'replace
              (λ () (displayln json-response))))
          
          ;; Append to input file by default unless disabled
          (when append-to-input?
            (displayln (format "Appending assistant response to: ~a" file-path))
            (with-output-to-file file-path
              #:exists 'append
              (λ () (display (format-assistant-response conv))))))))))

(module+ main
  (define parse-only? #f)
  (define input-file #f)
  (define output-file #f)
  (define no-append? #f)  ; Changed to no-append? from append-to-input?
  
  (command-line
   #:program "llm-md"
   #:once-each
   [("-i" "--input") file-path
    "Input LLM-MD file to process"
    (set! input-file file-path)]
   [("-p" "--parse") 
    "Only parse and print AST (don't evaluate)"
    (set! parse-only? #t)]
   [("-o" "--output") file-path
    "Save output to specified file"
    (set! output-file file-path)]
   [("--no-append")
    "Don't append response to input file (responses are appended by default)"
    (set! no-append? #t)]
   #:args ([file-arg #f]) 
   
   ;; If input file wasn't set with -i, use the positional argument
   (when (and (not input-file) file-arg)
     (set! input-file file-arg))
   
   ;; Ensure we have an input file
   (unless input-file
     (raise-user-error 'llm-md "Input file is required (-i/--input or as positional argument)"))
   
   ;; Process the file based on the specified mode
   (if parse-only?
       (parse-and-print-llm-md input-file)
       (process-llm-md input-file output-file (not no-append?)))))  ; Inverting no-append?

(module+ test
  (require rackunit)
  
  ;; Mock conversation for testing
  (define (make-test-conversation)
    (make-conversation
     (list 
      (hash 'role "user" 'content "Hello")
      (hash 'role "assistant" 'content "Hi there"))
     "You are a helpful assistant."))
  
  ;; Tests for format-assistant-response
  (test-case "format-assistant-response extracts assistant messages"
    (define conv (make-test-conversation))
    (define result (format-assistant-response conv))
    (check-equal? result "\n\n### Assistant >>>\n\nHi there\n"))
  
  ;; Tests for parse-and-print-llm-md
  (test-case "parse-and-print-llm-md fails on non-existent file"
    (check-exn
     exn:fail?
     (λ () (parse-and-print-llm-md "nonexistent-file.md"))))
  
  ;; Tests for process-llm-md
  (test-case "process-llm-md fails on non-existent file"
    (check-exn
     exn:fail?
     (λ () (process-llm-md "nonexistent-file.md")))))

;; @section Examples of usage
;;
;; Example 1: Parse an LLM-MD file and print the AST
;;   llm-md -p input.md
;;
;; Example 2: Process an LLM-MD file, print response, and append to input (default)
;;   llm-md -i input.md
;;   # or simply
;;   llm-md input.md
;;
;; Example 3: Process a file without appending the response
;;   llm-md input.md --no-append
;;
;; Example 4: Process a file, save output to JSON, and append to input (default)
;;   llm-md input.md -o output.json
