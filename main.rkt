#lang racket

(require "./src/parser/parser.rkt"
         "./src/parser/ast.rkt"
         "./src/interpreter/interpreter.rkt"
         "./src/interpreter/utils.rkt"
         "./src/llms/api.rkt"
         racket/cmdline
         racket/port
         racket/path)

;; @brief Process an LLM-MD file and append response
;; @param file-path Path to the LLM-MD file
(define (process-llm-md file-path)
  (define conversation-dir (path-only file-path))
  
  (unless (file-exists? file-path)
    (error "File does not exist:" file-path))

  (define-values (ast start end) 
    (with-input-from-file file-path
      (λ () (parse-llm-md (current-input-port)))))

  (define result (interpret-llm-md ast))
  
  ;; Append response to file
  (with-output-to-file file-path
    #:exists 'append
    (λ () (printf "\n\nai>>>\n~a\n\nuser>>>\n" result)))
  
  (printf "Response appended to ~a\n" file-path))

;; @brief Parse and print AST of an LLM-MD file
;; @param file-path Path to the LLM-MD file
(define (parse-and-print file-path)
  (unless (file-exists? file-path)
    (error "File does not exist:" file-path))

  (define-values (ast start end)
    (with-input-from-file file-path
      (λ () (parse-llm-md (current-input-port)))))
  
  (pretty-print-ast ast))

(module+ main
  (command-line
   #:program "llm-md"
   #:once-each
   [("-i" "--input") file-path
    "Process LLM-MD file and append response"
    (process-llm-md file-path)]
   [("-p" "--parse") file-path
    "Parse and print AST of LLM-MD file"
    (parse-and-print file-path)]
   #:args () 
   (void)))

;; For use as a library
(provide process-llm-md parse-and-print)
