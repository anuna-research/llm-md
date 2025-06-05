#lang racket

(require racket/contract
         racket/logging
         racket/port
         racket/private/misc)

(provide log-debug
         log-info
         log-warning
         log-error
         log-fatal
         setup-logging!
         current-log-level)

;; Create the main logger for llm-md.
;; Make it a root logger by specifying #f as the parent.
;; This ensures its messages are only processed by receivers attached directly to it.
(define llm-md-logger (make-logger 'llm-md #f))

;; Global mutable variable to store the effective log level for llm-md-logger
;; This replaces the parameter for internal state management of the log level.
(define llm-md-effective-log-level 'info) ; Default to 'info

;; Function to get the current log level.
;; This makes the 'current-log-level' export a function,
;; which is a compatible change for reading the level.
(define (current-log-level)
  llm-md-effective-log-level)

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
  (log-message llm-md-logger 'debug (apply format fmt args) #f #f))

(define (log-info fmt . args)
  (log-message llm-md-logger 'info (apply format fmt args) #f #f))

(define (log-warning fmt . args)
  (log-message llm-md-logger 'warning (apply format fmt args) #f #f))

(define (log-error fmt . args)
  (log-message llm-md-logger 'error (apply format fmt args) #f #f))

(define (log-fatal fmt . args)
  (log-message llm-md-logger 'fatal (apply format fmt args) #f #f))

;; --- Revised setup-logging! ---
;; Global variable to track if the logging system's receiver thread has been initialized
(define logging-system-initialized? #f)
(define log-processing-thread #f) ; To hold the thread reference

;; Define log level order for comparison
(define log-level-order '(debug info warning error fatal none))

;; Helper to find index in a list (needed for level>=?)
(define (safe-index-of lst item)
  (let ([idx (index-of lst item (λ (x y) (eq? x y)))]) ; Use eq? for symbols
    (if (number? idx) idx #f)))

;; Helper for log level comparison
(define (level>=? level-check level-threshold)
  (let ([idx-check (safe-index-of log-level-order level-check)]
        [idx-threshold (safe-index-of log-level-order level-threshold)])
    (and idx-check idx-threshold (>= idx-check idx-threshold))))

(define (setup-logging! #:verbose [verbose-logging? #f])
  (define target-log-level (if verbose-logging? 'debug 'info))

  ;; Set the shared mutable variable for the log level.
  ;; The logging thread will read this directly.
  (set! llm-md-effective-log-level target-log-level)

  (unless logging-system-initialized?
    (set! logging-system-initialized? #t)

    ;; Create a receiver that gets all messages from 'debug' up for llm-md-logger.
    ;; The actual printing will be filtered by llm-md-effective-log-level in the thread.
    (define receiver (make-log-receiver llm-md-logger 'debug))

    (set! log-processing-thread
          (thread (λ ()
                    (let loop ()
                      (define msg-vec (sync receiver)) ; Wait for a log message
                      (define msg-level (vector-ref msg-vec 0))
                      (define msg-text (vector-ref msg-vec 1))
                      ;; msg-logger-name is (vector-ref msg-vec 2), usually 'llm-md
                      ;; msg-srcloc is (vector-ref msg-vec 3)

                      ;; Only print if message's level is appropriate for the current setting.
                      ;; CRITICAL CHANGE: Read the shared llm-md-effective-log-level directly.
                      (when (level>=? msg-level llm-md-effective-log-level)
                        (define colored-prefix
                          (case msg-level
                            [(debug) (colored-text "[DEBUG]" 'cyan)]
                            [(info) (colored-text "[INFO]" 'green)]
                            [(warning) (colored-text "[WARNING]" 'yellow)]
                            [(error) (colored-text "[ERROR]" 'red)]
                            [(fatal) (colored-text "[FATAL]" 'magenta)]
                            [else (format "[~a]" (string-upcase (symbol->string msg-level)))]))
                        ;; Use eprintf to ensure it goes to stderr
                        (eprintf "~a llm-md: ~a\n" colored-prefix msg-text))
                      (loop))))))

  ;; Configure PLTSTDERR for other Racket loggers.
  ;; This does NOT affect llm-md-logger because it's now a root logger.
  (putenv "PLTSTDERR" (if verbose-logging? "debug error info" "error info"))
  (putenv "PLTSTDOUT" "none") ; Suppress stdout logging from other Racket systems
  (void))

(module+ test
  (require rackunit)
  (test-case "Color formatting"
    (check-true (string? (colored-text "test" 'red))))

  (test-case "Log level comparison"
    (check-true (level>=? 'info 'info))
    (check-true (level>=? 'warning 'info))
    (check-true (level>=? 'error 'info))
    (check-false (level>=? 'debug 'info))
    (check-true (level>=? 'fatal 'debug))
    (check-true (level>=? 'none 'fatal))
    (check-false (level>=? 'info 'warning)))

  (test-case "Log level setting and getting"
    (setup-logging! #:verbose #f)
    (check-equal? (current-log-level) 'info)
    (setup-logging! #:verbose #t)
    (check-equal? (current-log-level) 'debug)
    (setup-logging! #:verbose #f)
    (check-equal? (current-log-level) 'info)))
