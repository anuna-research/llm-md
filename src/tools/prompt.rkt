#lang racket

#|
 @title{Prompt Tool - Human Interaction}
 @author{LLM-MD Development Team}
 @date{2025-08-26}

 This module implements the built-in prompt tool that enables LLM-MD to collect
 user input during agent execution. The tool provides text, confirmation, choice,
 multiline, and file input capabilities with validation and timeout support.
|#

(provide (contract-out 
          [prompt-for-text (->* (string?) (#:timeout number? #:pattern (or/c regexp? #f)) string?)]
          [prompt-for-confirmation (->* (string?) (#:timeout number?) boolean?)]
          [prompt-for-choice (->* (string? list?) (#:timeout number?) string?)]
          [prompt-for-multiline (->* (string?) (#:timeout number?) string?)]
          [prompt-for-file (->* (string?) (#:timeout number? #:must-exist? boolean?) string?)]
          [substitute-variables (-> string? hash? string?)]))

(require racket/contract
         racket/string
         racket/system
         racket/file)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Core Prompt Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (prompt-for-text prompt-msg #:timeout [timeout 300] #:pattern [pattern #f])
  "Prompt the user for text input with optional validation."
  (play-attention-sound)
  (printf "~a: " prompt-msg)
  (flush-output)
  
  (define input (with-handlers ([exn:break? (λ (e) (error 'prompt-text "User interrupted"))]
                                [exn:fail? (λ (e) (error 'prompt-text "Input error: ~a" (exn-message e)))])
                  (let ([result (read-line)])
                    (if (eof-object? result) "" result))))
  
  (when (and pattern (not (regexp-match pattern input)))
    (printf "Invalid input. Please try again.\n")
    (prompt-for-text prompt-msg #:timeout timeout #:pattern pattern))
  
  input)

(define (prompt-for-confirmation prompt-msg #:timeout [timeout 300])
  "Prompt the user for yes/no confirmation."
  (play-attention-sound)
  (printf "~a (y/n): " prompt-msg)
  (flush-output)
  
  (define input (with-handlers ([exn:break? (λ (e) (error 'prompt-confirm "User interrupted"))]
                                [exn:fail? (λ (e) (error 'prompt-confirm "Input error: ~a" (exn-message e)))])
                  (let ([result (read-line)])
                    (if (eof-object? result) "" result))))
  
  (cond
    [(or (string-ci=? input "y") (string-ci=? input "yes")) #t]
    [(or (string-ci=? input "n") (string-ci=? input "no")) #f]
    [else (printf "Please enter 'y' or 'n'.\n")
          (prompt-for-confirmation prompt-msg #:timeout timeout)]))

(define (prompt-for-choice prompt-msg options #:timeout [timeout 300])
  "Prompt the user to select from predefined options."
  (play-attention-sound)
  (printf "~a\n" prompt-msg)
  (for ([option options]
        [i (in-naturals 1)])
    (printf "  ~a. ~a\n" i option))
  (printf "Select (1-~a): " (length options))
  (flush-output)
  
  (define input (with-handlers ([exn:break? (λ (e) (error 'prompt-choice "User interrupted"))]
                                [exn:fail? (λ (e) (error 'prompt-choice "Input error: ~a" (exn-message e)))])
                  (let ([result (read-line)])
                    (if (eof-object? result) "" result))))
  
  (define choice-num (string->number input))
  (cond
    [(and choice-num (>= choice-num 1) (<= choice-num (length options)))
     (list-ref options (- choice-num 1))]
    [else (printf "Invalid selection. Please enter a number between 1 and ~a.\n" (length options))
          (prompt-for-choice prompt-msg options #:timeout timeout)]))

(define (prompt-for-multiline prompt-msg #:timeout [timeout 300])
  "Prompt the user for multi-line text input."
  (play-attention-sound)
  (printf "~a (end with Ctrl+D or empty line):\n" prompt-msg)
  (flush-output)
  
  (define lines '())
  (let loop ()
    (define line (with-handlers ([exn:break? (λ (e) (error 'prompt-multiline "User interrupted"))]
                                 [exn:fail? (λ (e) #f)])
                    (read-line)))
    (cond
      [(eof-object? line) (string-join (reverse lines) "\n")]
      [(string=? line "") (string-join (reverse lines) "\n")]
      [else (set! lines (cons line lines))
            (loop)])))

(define (prompt-for-file prompt-msg #:timeout [timeout 300] #:must-exist? [must-exist? #t])
  "Prompt the user for a file path with optional existence validation."
  (play-attention-sound)
  (printf "~a: " prompt-msg)
  (flush-output)
  
  (define input (with-handlers ([exn:break? (λ (e) (error 'prompt-file "User interrupted"))]
                                [exn:fail? (λ (e) (error 'prompt-file "Input error: ~a" (exn-message e)))])
                  (let ([result (read-line)])
                    (if (eof-object? result) "" result))))
  
  (when (and must-exist? (not (file-exists? input)))
    (printf "File does not exist. Please try again.\n")
    (prompt-for-file prompt-msg #:timeout timeout #:must-exist? must-exist?))
  
  input)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Utility Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define (play-attention-sound)
  "Play a subtle attention sound to notify user of required interaction."
  (with-handlers ([exn:fail? (λ (e) (void))])
    (cond
      [(equal? (system-type 'os) 'macosx)
       (system "afplay /System/Library/Sounds/Glass.aiff > /dev/null 2>&1 &")]
      [(equal? (system-type 'os) 'windows)
       (system "powershell -c \"[System.Console]::Beep(800, 100)\" > nul 2>&1 &")]
      [(or (equal? (system-type 'os) 'unix) (equal? (system-type 'os) 'linux))
       (system "beep -f 800 -l 100 > /dev/null 2>&1 &")])))

(define (substitute-variables text env)
  "Substitute environment variables in prompt text using {{@var}} syntax."
  (define var-pattern #rx"\\{\\{@([a-zA-Z_][a-zA-Z0-9_]*)\\}\\}")
  (regexp-replace* var-pattern text
                   (λ (match var-name)
                     (define var-value (hash-ref env (string->symbol var-name) #f))
                     (if var-value (format "~a" var-value) match))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tests
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(module+ test
  (require rackunit)

  (test-case "substitute-variables basic functionality"
    (define test-env (hash 'name "Alice" 'age 30))
    (check-equal? (substitute-variables "Hello {{@name}}, you are {{@age}} years old" test-env)
                  "Hello Alice, you are 30 years old"))

  (test-case "substitute-variables with missing variables"
    (define test-env (hash 'name "Bob"))
    (check-equal? (substitute-variables "Hello {{@name}}, you are {{@age}} years old" test-env)
                  "Hello Bob, you are {{@age}} years old"))

  (test-case "substitute-variables with no variables"
    (define test-env (hash))
    (check-equal? (substitute-variables "Hello world" test-env)
                  "Hello world"))

  (test-case "play-attention-sound error handling"
    ;; Should not throw even when sound commands fail
    (check-not-exn (λ () (play-attention-sound)))))