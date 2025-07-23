#lang racket

;; @title LLM Batch API Support
;; @description Batch processing functionality for LLM providers
;; @author Anuna Research
;; @version 0.1.0-alpha

(require racket/contract
         racket/file
         racket/port
         racket/string
         json
         net/url
         net/http-client
         "providers.rkt"
         "types.rkt"
         "../logging.rkt")

(provide (contract-out [create-batch-file
                        (->* (list? string? string?) (#:custom-id-prefix string?) string?)]
                       [upload-batch-file (-> string? symbol? string?)]
                       [create-batch-job (-> string? symbol? (or/c #f string?) string?)]
                       [get-batch-status (-> string? symbol? hash?)]
                       [download-batch-results (-> string? symbol? (or/c #f string?))]
                       [process-batch-results (-> string? list?)]))

;; @function create-batch-file
;; @description Creates a JSONL file for batch processing
;; @param requests List of request data structures
;; @param endpoint The API endpoint to target (e.g. "/v1/chat/completions")
;; @param filename Output filename for the JSONL file
;; @param custom-id-prefix Optional prefix for custom IDs
;; @returns Path to created JSONL file
;; @example (create-batch-file requests "/v1/chat/completions" "batch.jsonl")
(define (create-batch-file requests endpoint filename #:custom-id-prefix [prefix "req"])
  (log-debug "Creating batch file: ~a with ~a requests" filename (length requests))

  (with-output-to-file filename
                       (λ ()
                         (for ([req requests]
                               [i (in-range (length requests))])
                           (define custom-id (format "~a-~a" prefix i))
                           (define batch-request
                             (hash 'custom_id custom-id 'method "POST" 'url endpoint 'body req))
                           (displayln (jsexpr->string batch-request))))
                       #:exists 'replace)

  (log-debug "Created batch file: ~a" filename)
  filename)

;; @function upload-batch-file
;; @description Uploads a file to the provider's file storage
;; @param filename Path to file to upload
;; @param provider Provider symbol (openai, anthropic)
;; @returns File ID from the provider
;; @example (upload-batch-file "batch.jsonl" 'openai)
(define (upload-batch-file filename provider)
  (log-debug "Uploading batch file: ~a to ~a" filename provider)

  (case provider
    [(openai) (upload-file-openai filename)]
    [else (error 'upload-batch-file "Batch processing not supported for provider: ~a" provider)]))

;; @function create-batch-job
;; @description Creates a batch processing job
;; @param file-id File ID from upload
;; @param provider Provider symbol
;; @param endpoint Optional endpoint override
;; @returns Batch job ID
;; @example (create-batch-job "file-123" 'openai)
(define (create-batch-job file-id provider [endpoint #f])
  (log-debug "Creating batch job for file: ~a with provider: ~a" file-id provider)

  (case provider
    [(openai) (create-batch-openai file-id endpoint)]
    [else (error 'create-batch-job "Batch processing not supported for provider: ~a" provider)]))

;; @function get-batch-status
;; @description Gets the status of a batch job
;; @param batch-id Batch job ID
;; @param provider Provider symbol
;; @returns Hash with status information
;; @example (get-batch-status "batch_123" 'openai)
(define (get-batch-status batch-id provider)
  (case provider
    [(openai) (get-batch-status-openai batch-id)]
    [else (error 'get-batch-status "Batch processing not supported for provider: ~a" provider)]))

;; @function download-batch-results
;; @description Downloads results from a completed batch job
;; @param batch-id Batch job ID
;; @param provider Provider symbol
;; @returns Path to downloaded results file or #f if not ready
;; @example (download-batch-results "batch_123" 'openai)
(define (download-batch-results batch-id provider)
  (case provider
    [(openai) (download-batch-results-openai batch-id)]
    [else
     (error 'download-batch-results "Batch processing not supported for provider: ~a" provider)]))

;; @function process-batch-results
;; @description Processes batch results file into structured data
;; @param results-file Path to results file
;; @returns List of processed results
;; @example (process-batch-results "results.jsonl")
(define (process-batch-results results-file)
  (log-debug "Processing batch results file: ~a" results-file)

  (with-input-from-file results-file
                        (λ ()
                          (for/list ([line (in-lines)])
                            (unless (string=? (string-trim line) "")
                              (string->jsexpr line))))))

;; OpenAI-specific implementations

;; @function upload-file-openai
;; @description Uploads file to OpenAI file storage
;; @param filename Path to file
;; @returns File ID
(define (upload-file-openai filename)
  (define api-key
    (or (getenv "OPENAI_API_KEY")
        (error 'upload-file-openai "OPENAI_API_KEY environment variable not set")))

  (define file-content (file->bytes filename))
  (define boundary "----WebKitFormBoundary7MA4YWxkTrZu0gW")

  ;; Create multipart form data
  (define form-data
    (string-append "--"
                   boundary
                   "\r\n"
                   "Content-Disposition: form-data; name=\"purpose\"\r\n\r\n"
                   "batch\r\n"
                   "--"
                   boundary
                   "\r\n"
                   "Content-Disposition: form-data; name=\"file\"; filename=\""
                   (file-name-from-path filename)
                   "\"\r\n"
                   "Content-Type: application/json\r\n\r\n"
                   (bytes->string/utf-8 file-content)
                   "\r\n"
                   "--"
                   boundary
                   "--\r\n"))

  (define-values (status headers in)
    (http-sendrecv
     "api.openai.com"
     "/v1/files"
     #:ssl? #t
     #:method "POST"
     #:headers
     (list "Content-Type: multipart/form-data; boundary=----WebKitFormBoundary7MA4YWxkTrZu0gW"
           (format "Authorization: Bearer ~a" api-key))
     #:data form-data))

  (define response-str (port->string in))
  (log-debug "Upload response status: ~a" status)
  (log-debug "Upload response: ~a" response-str)

  (if (string=? status "200 OK")
      (hash-ref (string->jsexpr response-str) 'id)
      (error 'upload-file-openai "Failed to upload file: ~a" response-str)))

;; @function create-batch-openai
;; @description Creates OpenAI batch job
;; @param file-id File ID from upload
;; @param endpoint Optional endpoint override
;; @returns Batch ID
(define (create-batch-openai file-id [endpoint #f])
  (define api-key
    (or (getenv "OPENAI_API_KEY")
        (error 'create-batch-openai "OPENAI_API_KEY environment variable not set")))

  (define request-data
    (hash 'input_file_id
          file-id
          'endpoint
          (or endpoint "/v1/chat/completions")
          'completion_window
          "24h"))

  (define-values (status headers in)
    (http-sendrecv "api.openai.com"
                   "/v1/batches"
                   #:ssl? #t
                   #:method "POST"
                   #:headers (list "Content-Type: application/json"
                                   (format "Authorization: Bearer ~a" api-key))
                   #:data (jsexpr->string request-data)))

  (define response-str (port->string in))
  (log-debug "Batch creation response status: ~a" status)
  (log-debug "Batch creation response: ~a" response-str)

  (if (string=? status "200 OK")
      (hash-ref (string->jsexpr response-str) 'id)
      (error 'create-batch-openai "Failed to create batch: ~a" response-str)))

;; @function get-batch-status-openai
;; @description Gets OpenAI batch status
;; @param batch-id Batch ID
;; @returns Status hash
(define (get-batch-status-openai batch-id)
  (define api-key
    (or (getenv "OPENAI_API_KEY")
        (error 'get-batch-status-openai "OPENAI_API_KEY environment variable not set")))

  (define-values (status headers in)
    (http-sendrecv "api.openai.com"
                   (format "/v1/batches/~a" batch-id)
                   #:ssl? #t
                   #:method "GET"
                   #:headers (list (format "Authorization: Bearer ~a" api-key))))

  (define response-str (port->string in))
  (log-debug "Batch status response: ~a" response-str)

  (if (string=? status "200 OK")
      (string->jsexpr response-str)
      (error 'get-batch-status-openai "Failed to get batch status: ~a" response-str)))

;; @function download-batch-results-openai
;; @description Downloads OpenAI batch results
;; @param batch-id Batch ID
;; @returns Path to results file or #f if not ready
(define (download-batch-results-openai batch-id)
  (define status-info (get-batch-status-openai batch-id))
  (define status (hash-ref status-info 'status))

  (log-debug "Batch status: ~a" status)

  (cond
    [(equal? status "completed")
     (define output-file-id (hash-ref status-info 'output_file_id))
     (download-file-openai output-file-id (format "batch-results-~a.jsonl" batch-id))]
    [(equal? status "failed")
     (error 'download-batch-results-openai "Batch failed: ~a" (hash-ref status-info 'errors #f))]
    [else
     (log-debug "Batch not ready, current status: ~a" status)
     #f]))

;; @function download-file-openai
;; @description Downloads file from OpenAI
;; @param file-id File ID
;; @param local-filename Local filename to save to
;; @returns Path to downloaded file
(define (download-file-openai file-id local-filename)
  (define api-key
    (or (getenv "OPENAI_API_KEY")
        (error 'download-file-openai "OPENAI_API_KEY environment variable not set")))

  (define-values (status headers in)
    (http-sendrecv "api.openai.com"
                   (format "/v1/files/~a/content" file-id)
                   #:ssl? #t
                   #:method "GET"
                   #:headers (list (format "Authorization: Bearer ~a" api-key))))

  (if (string=? status "200 OK")
      (begin
        (with-output-to-file local-filename
                             (λ () (copy-port in (current-output-port)))
                             #:exists 'replace)
        local-filename)
      (error 'download-file-openai "Failed to download file: ~a" status)))
