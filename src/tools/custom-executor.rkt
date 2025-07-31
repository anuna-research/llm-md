#lang racket

(require racket/contract
         racket/string
         racket/system
         racket/port
         "../logging.rkt"
         "../parser/ast.rkt"
         "../interpreter/environment.rkt"
         "../interpreter/types.rkt")

(provide (contract-out
  [execute-custom-operation (-> custom-tool? custom-operation? 
                               (listof string?) (hash/c symbol? any/c) 
                               environment? string?)]
  [expand-command-template (-> string? (listof string?) (hash/c symbol? any/c) 
                              custom-operation? string?)]))

(define (execute-custom-operation tool operation args flags env)
  "Execute a custom tool operation based on its type"
  (define tool-type (custom-tool-type tool))
  (define safe-mode? (get-operation-safety tool operation))
  
  (validate-operation-args operation args flags)
  
  (cond
    [(string=? tool-type "shell") (execute-shell-operation operation args flags safe-mode?)]
    [(string=? tool-type "script") (execute-script-operation operation args flags safe-mode?)]
    [(string=? tool-type "http") (execute-http-operation operation args flags)]
    [(string=? tool-type "template") (execute-template-operation operation args flags)]
    [else (error 'execute-custom-operation "Unknown tool type: ~a" tool-type)]))

(define (execute-shell-operation operation args flags safe-mode?)
  "Execute shell command with template expansion"
  (define command-template (custom-operation-command operation))
  (define expanded-command (expand-command-template command-template args flags operation))
  
  (log-debug "Executing shell command: ~a" expanded-command)
  
  (with-handlers ([exn:fail? (λ (e) (format "Shell error: ~a" (exn-message e)))])
    (define-values (stdout stdin pid stderr control)
      (apply subprocess #f #f #f (string-split expanded-command)))
    
    (close-output-port stdin)
    (define output (port->string stdout))
    (define error-output (port->string stderr))
    (subprocess-wait pid)
    
    (if (string=? error-output "")
        output
        (format "~a\nErrors: ~a" output error-output))))

(define (execute-script-operation operation args flags safe-mode?)
  "Execute script file with arguments"
  (define script-path (custom-operation-command operation))
  (define script-args (string-join args " "))
  (define full-command (format "~a ~a" script-path script-args))
  
  (log-debug "Executing script: ~a" full-command)
  (execute-shell-operation 
    (custom-operation full-command '() '() (hash)) 
    '() flags safe-mode?))

(define (execute-http-operation operation args flags)
  "Execute HTTP request operation"
  (define method (hash-ref (custom-operation-config operation) 'method "GET"))
  (define path (hash-ref (custom-operation-config operation) 'path ""))
  (define base-url (hash-ref flags 'base-url ""))
  
  (define full-url (string-append base-url (expand-template path args)))
  
  (log-debug "HTTP ~a: ~a" method full-url)
  (format "HTTP ~a request to: ~a\n(HTTP operations not yet implemented)" method full-url))

(define (execute-template-operation operation args flags)
  "Execute template expansion operation"
  (define template (get-operation-template operation))
  (define expanded (expand-template template args))
  (define output-file (hash-ref (custom-operation-config operation) 'output_file #f))
  
  (if output-file
      (begin
        (call-with-output-file output-file 
          (lambda (port) (write-string expanded port))
          #:exists 'replace)
        (format "Template written to ~a" output-file))
      expanded))

(define (expand-command-template template args flags operation)
  "Expand command template with arguments and flags"
  (define result template)
  (define expected-args (custom-operation-args operation))
  
  ;; Replace named arguments {name}
  (for ([expected-arg expected-args]
        [actual-arg (append args (make-list (max 0 (- (length expected-args) (length args))) ""))])
    (define clean-arg (if (string-suffix? expected-arg "?")
                          (substring expected-arg 0 (- (string-length expected-arg) 1))
                          expected-arg))
    (set! result (string-replace result
                                (format "{~a}" clean-arg)
                                actual-arg)))
  
  ;; Replace flags {--flag} and {--key=value}
  (for ([(flag-name flag-value) (in-hash flags)])
    (define flag-str (symbol->string flag-name))
    (cond
      [(boolean? flag-value)
       (if flag-value
           (set! result (string-replace result 
                                       (format "{--~a}" flag-str)
                                       (format "--~a" flag-str)))
           (set! result (string-replace result 
                                       (format "{--~a}" flag-str)
                                       "")))]
      [else
       (set! result (string-replace result
                                   (format "{--~a}" flag-str)
                                   (format "--~a=~a" flag-str flag-value)))]))
  
  ;; Clean up unused placeholders
  (regexp-replace* #rx"\\{[^}]*\\}" result ""))

(define (expand-template template args)
  "Simple template expansion for {arg1}, {arg2}, etc."
  (define result template)
  (for ([arg args] [i (in-naturals 1)])
    (set! result (string-replace result (format "{arg~a}" i) arg)))
  result)

(define (get-operation-template operation)
  "Get template from operation config"
  (define config (custom-operation-config operation))
  (cond
    [(hash-has-key? config 'template)
     (hash-ref config 'template)]
    [(hash-has-key? config 'template_file)
     (call-with-input-file (hash-ref config 'template_file) port->string)]
    [else
     (error 'get-template "No template or template_file specified in operation")]))

(define (validate-operation-args operation provided-args provided-flags)
  "Validate that provided arguments match operation requirements"
  (define expected-args (custom-operation-args operation))
  (define expected-flags (custom-operation-flags operation))
  
  ;; Validate required arguments
  (define required-args (filter (lambda (arg) (not (string-suffix? arg "?"))) expected-args))
  (unless (>= (length provided-args) (length required-args))
    (error 'arg-validation "Missing required arguments. Expected: ~a, got: ~a" 
           required-args provided-args))
  
  ;; Validate flags
  (for ([flag (hash-keys provided-flags)])
    (unless (member (symbol->string flag) expected-flags)
      (log-warning "Unknown flag: ~a. Expected: ~a" flag expected-flags))))

(define (get-operation-safety tool operation)
  "Get safety mode for operation (operation overrides tool default)"
  (define operation-safety (hash-ref (custom-operation-config operation) 'safe_mode #f))
  (if operation-safety
      operation-safety
      (custom-tool-safe-mode tool)))
