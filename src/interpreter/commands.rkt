#lang racket

(require racket/contract
         racket/match
         racket/system
         racket/port
         "types.rkt"
         "environment.rkt"
         "context.rkt"
         "utils.rkt"
         "../parser/ast.rkt")

(provide
 (contract-out
  [interpret-command (-> any/c boolean? environment? any/c)]
  [interpret-expression (-> any/c environment? any/c)]
  [convert-to-number (-> any/c number?)]))

;; @function exec-shell
;; @description Simple shell command execution
;; @param cmd The command to execute
;; @return The output of the command
(define (exec-shell cmd)
  (with-output-to-string (λ () (system cmd))))

;; @function interpret-command
;; @description Interprets an LLM-MD command
;; @param cmd The command to interpret
;; @param force? Whether to force execution of shell commands
;; @param env The current environment
;; @return The result of command execution
(define (interpret-command cmd force? env)
  (printf "interpret-command received: ~a\n" cmd)
  (match cmd

    [(? variable? v)
     (define var-id
       (match v
         [(? variable? v) (variable-id v)]
         [_ v]))
     (define value (lookup-variable var-id env))
     (cond
       [value
        ;; Check if this could be a file path and try to read the file
        (define file-content (read-file-content value))
        (printf "Variable ~a resolved to: ~a\n" var-id
                (if (equal? file-content value)
                    value  ;; If unchanged, just show the value
                    "file content (loaded successfully)"))  ;; Otherwise indicate file was loaded
        file-content]
       [else (error 'interpret-command "Undefined variable: ~a" var-id)])]


    [(? shell-command? sc)
     (if force?
         (let* ([shell (shell-command-shell sc)]
                [command (shell-command-command sc)])
           ;; Handle the case with custom shell
           (if shell
               ;; If shell is specified, check if it exists first
               (if (and (file-exists? shell) (file-exists? (string->path shell)))
                   ;; Shell exists, use it
                   (with-handlers
                       ([exn:fail? (λ (e) 
                                     (format "Error: ~a" (exn-message e)))])
                     (string-trim (exec-shell (format "~a -c \"~a\"" shell command))))
                   ;; Shell doesn't exist
                   (format "Error: Shell not found: ~a" shell))
               ;; No shell specified, use default
               (with-handlers
                   ([exn:fail? (λ (e) 
                                 (format "Error: ~a" (exn-message e)))])
                 (string-trim (exec-shell command)))))
         ;; Not forced, so don't execute
         "Shell command not executed (force modifier not used)")]
    
    [(? variable-operation? vo)
     (define name (variable-operation-name vo))
     (define value (variable-operation-value vo))
     (define evaluated-value (interpret-expression value env))
     (set-variable! name evaluated-value env)
     evaluated-value]
    
    [(? assignment? a)
     (define var-name 
       (match (assignment-variable a)
         [(? variable? v) (variable-id v)]
         [other (error 'interpret-command "Invalid variable: ~a" other)]))
     (define value (assignment-value a))
     (define evaluated-value (interpret-expression value env))
     (set-variable! var-name evaluated-value env)
     evaluated-value]
    
    [(? return-statement? rs)
     (interpret-expression (return-statement-expression rs) env)]
    
    [(? break-statement?) 'break]
    [(? continue-statement?) 'continue]
    [(? pending-response?) 'pending]
    
    [(? text-content? tc)
     (define text (text-content-text tc))
     (define trimmed (string-trim text))
     (or (string->number trimmed)
         trimmed)]
    
    [_ (error 'interpret-command "Invalid command: ~a" cmd)]))

;; @function interpret-expression
;; @description Interprets an expression in the LLM-MD language
;; @param expr The expression to interpret
;; @param env The current environment
;; @return The evaluated expression result
(define (interpret-expression expr env)
  (match expr
    [(? variable? v)
     (define name 
       (match v
         [(? variable? v) (variable-id v)]
         [_ v]))
     (printf "Variable reference: ~a\n" name)
     (or (lookup-variable name env)
         (error 'interpret-expression "Undefined variable: ~a" name))]
    
    [(? text-content? tc)
     (define text (text-content-text tc))
     (define trimmed (string-trim text))
     (or (string->number trimmed)
         text)]
    
    [(? pending-response?) 'pending]
    
    [(? llm-md-command? cmd)
     (interpret-command (llm-md-command-content cmd)
                        (llm-md-command-force-modifier? cmd)
                        env)]
    
    [(? number?) expr]
    [(? string?) expr]
    [(? boolean?) expr]
    
    [_ (error 'interpret-expression "Invalid expression: ~a" expr)]))

;; @function variable-id
;; @description Extracts the id from a variable structure
;; @param var The variable structure
;; @return The variable id as a string
(define (variable-id var)
  (match var
    [(struct variable (id)) id]  ;; Pattern match on the struct directly
    [_ (error 'variable-id "Not a valid variable: ~a" var)]))

;; @function convert-to-number
;; @description Safely converts a value to a number
;; @param val The value to convert
;; @return The converted number
(define (convert-to-number val)
  (define (try-convert v)
    (cond
      [(number? v) v]
      [(string? v)
       (define n (string->number (string-trim v)))
       (unless n
         (raise-argument-error 'convert-to-number 
                               "string representing a number"
                               v))
       n]
      [(text-content? v)
       (try-convert (text-content-text v))]
      [else
       (raise-argument-error 'convert-to-number 
                             "value convertible to number"
                             v)]))
  
  (with-handlers
      ([exn:fail? (λ (e)
                    (error 'convert-to-number
                           "Cannot convert to number: ~a" val))])
    (try-convert val)))

;; @function read-file-content
;; @param value [string?] File path or string content
;; @return [string?] File content or the original string
;; @desc Reads file content if value is a valid file path
(define (read-file-content value)
  (cond
    [(not (string? value)) value]  ;; Return non-string values unchanged
    
    [else
     (define cwd (current-directory))
     (printf "read-file-content: Current directory is ~a\n" 
             (path->string cwd))
     (printf "read-file-content: Attempting to read file: ~a\n" value)
     
     ;; Calculate paths to try (as strings to avoid path->string issues)
     (define paths-to-try
       (list 
        ;; Try exact path as given
        value
        
        ;; Try relative path based on current directory
        (if (string-prefix? value "./")
            (path->string (build-path cwd (substring value 2)))
            (path->string (build-path cwd value)))
            
        ;; Try path in examples directory
        (path->string (build-path cwd "examples" 
                                (if (string-prefix? value "./")
                                    (substring value 2)
                                    value)))))
     
     ;; Try each path
     (define result
       (for/first ([path (in-list paths-to-try)]
                   #:when (file-exists? path))
         (printf "read-file-content: Found file at: ~a\n" path)
         (with-handlers ([exn:fail? 
                          (λ (e) 
                            (printf "read-file-content: Error reading file: ~a\n" 
                                   (exn-message e))
                            #f)])
           (file->string path))))
     
     ;; Return content or original value
     (if result
         (begin
           (printf "read-file-content: Successfully read ~a characters\n" 
                  (string-length result))
           result)
         (begin
           (printf "read-file-content: No file found, returning original value\n")
           value))]))

;; Unit Tests for Shell Command Execution
(module+ test
  (require rackunit)
  
  (test-case "Shell command execution - force mode"
    (define shell-cmd (shell-command #f "echo Hello, World!"))
    (define result (interpret-command shell-cmd #t (make-environment)))
    (check-equal? result "Hello, World!"))
  
  (test-case "Shell command execution - without force"
    (define shell-cmd (shell-command #f "echo Hello, World!"))
    (define result (interpret-command shell-cmd #f (make-environment)))
    (check-equal? result "Shell command not executed (force modifier not used)"))
  
  (test-case "Shell command with specific shell"
    (define shell-cmd (shell-command "/bin/bash" "echo Hello from Bash!"))
    (define result (interpret-command shell-cmd #t (make-environment)))
    (check-equal? result "Hello from Bash!"))
  
  (test-case "Shell command that might fail"
    (define shell-cmd (shell-command #f "ls /nonexistent 2>&1 || echo 'Command failed'"))
    (define result (interpret-command shell-cmd #t (make-environment)))
    (check-true (or (regexp-match? #rx"No such file" result)
                    (regexp-match? #rx"Command failed" result))))
  
  (test-case "Multiline shell command output"
    (define shell-cmd (shell-command #f "echo 'Line 1'; echo 'Line 2'"))
    (define result (interpret-command shell-cmd #t (make-environment)))
    (check-equal? result "Line 1\nLine 2"))
  
  (test-case "Shell command error handling"
    (define shell-cmd (shell-command "invalid-shell" "echo test"))
    (define result (interpret-command shell-cmd #t (make-environment)))
    (check-equal? result "Error: Shell not found: invalid-shell"))
  
  (test-case "Command output to variable"
    (define env (make-environment))
    ;; Create a command to store in variable
    (define command-to-store
      (llm-md-command #t (shell-command #f "echo 42")))
    
    ;; Run the command and store result
    (define result
      (interpret-command 
       (assignment 
        (variable "result") 
        '=
        command-to-store)
       #t
       env))
    
    ;; Check variable value
    (check-equal? (lookup-variable "result" env) "42")))
