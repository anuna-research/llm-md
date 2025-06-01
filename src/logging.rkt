#lang racket

;; Module: src/logging.rkt
;; Description: Centralized logging utilities for LLM-MD

(require racket/contract
         racket/logging)

(provide log-debug
         log-info
         log-warning
         log-error
         log-fatal
         setup-logging!
         current-log-level)

;; Create the main logger
(define llm-md-logger (make-logger 'llm-md))

(define current-log-level (make-parameter 'info)) ; Default to 'info

;; ANSI color codes for message formatting
(define color-codes
  (hash 'red
        "\033[31m"
        'green
        "\033[32m"
        'yellow
        "\033[33m"
        'blue
        "\033[34m"
        'magenta
        "\033[35m"
        'cyan
        "\033[36m"
        'bold
        "\033[1m"
        'reset
        "\033[0m"))

;; Check if terminal supports color
(define (color-supported?)
  (and (not (equal? (getenv "NO_COLOR") "1")) (not (equal? (getenv "TERM") "dumb"))))

;; Apply color to text if supported
(define (colored-text text color)
  (if (color-supported?)
      (string-append (hash-ref color-codes color "") text (hash-ref color-codes 'reset ""))
      text))

;; Log functions that use our logger
(define (log-debug fmt . args)
  (log-message llm-md-logger 'debug (apply format fmt args) #f))

(define (log-info fmt . args)
  (log-message llm-md-logger 'info (apply format fmt args) #f))

(define (log-warning fmt . args)
  (log-message llm-md-logger 'warning (apply format fmt args) #f))

(define (log-error fmt . args)
  (log-message llm-md-logger 'error (apply format fmt args) #f))

(define (log-fatal fmt . args)
  (log-message llm-md-logger 'fatal (apply format fmt args) #f))

;; Setup logging with custom receiver and fallback env vars
(define (setup-logging! #:verbose [verbose-logging? #f])
  ;; Set the log level based on verbose flag
  (define log-level (if verbose-logging? 'debug 'info))

  ;; Create a custom log receiver for our logger
  (define receiver (make-log-receiver llm-md-logger log-level))

  ;; Start a thread to process log messages with colored formatting
  (thread (λ ()
            (let loop ()
              (define msg (sync receiver))
              (define level (vector-ref msg 0))
              (define message (vector-ref msg 1))

              ;; Format with color based on level
              (define colored-prefix
                (case level
                  [(debug) (colored-text "[DEBUG]" 'cyan)]
                  [(info) (colored-text "[INFO]" 'green)]
                  [(warning) (colored-text "[WARNING]" 'yellow)]
                  [(error) (colored-text "[ERROR]" 'red)]
                  [(fatal) (colored-text "[FATAL]" 'magenta)]
                  [else (format "[~a]" (string-upcase (symbol->string level)))]))

              ;; Output to stderr
              (parameterize ([current-output-port (current-error-port)])
                (displayln (format "~a ~a" colored-prefix message)))

              (loop))))

  ;; Also set environment variables as fallback for other loggers
  (putenv "PLTSTDERR" (if verbose-logging? "debug error info" "error info"))
  (putenv "PLTSTDOUT" "none")
  (void))

;; Unit tests
(module+ test
  (require rackunit)

  (test-case "Color formatting"
    (check-true (string? (colored-text "test" 'red)))))
