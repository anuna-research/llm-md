#lang racket

;; @title Batch Processing for LLM Providers
;; @description Generic batch processing interface for LLM providers
;; @author Hugo O'Connor
;; @version 1.0

(require "types.rkt"
         "../logging.rkt"
         racket/contract
         racket/async-channel
         json
         net/http-client
         net/url
         net/uri-codec)

(provide (contract-out
          ;; Core batch structures
          (struct batch-request ([custom-id string?] [params hash?]))
          (struct batch-result
                  ([custom-id string?] [type symbol?] [data any/c] [error (or/c #f hash?)]))
          (struct batch-config
                  ([create-endpoint string?] [status-endpoint-fn (-> string? string?)]
                                             [results-endpoint-fn (-> string? string?)]
                                             [max-requests exact-positive-integer?]
                                             [max-size-mb exact-positive-integer?]
                                             [timeout-hours exact-positive-integer?]
                                             [poll-interval-seconds exact-positive-integer?]
                                             [format-batch-fn (-> (listof batch-request?) hash?)]
                                             [parse-status-fn (-> hash? hash?)]
                                             [parse-results-fn (-> string? (listof batch-result?))]))
          ;; Batch operations
          [create-batch (-> provider-config? batch-config? (listof batch-request?) string?)]
          [check-batch-status (-> provider-config? batch-config? string? hash?)]
          [get-batch-results (-> provider-config? batch-config? string? (listof batch-result?))]
          [wait-for-batch-completion (-> provider-config? batch-config? string? hash?)]
          [process-batch
           (-> provider-config? batch-config? (listof batch-request?) (listof batch-result?))]
          ;; Provider-specific batch configs
          [anthropic-batch-config batch-config?]))

;; @section Core Structures

;; @struct batch-request
;; @brief Individual request in a batch
;; @field custom-id Unique identifier for the request
;; @field params Request parameters (model, messages, etc.)
(struct batch-request (custom-id params) #:transparent)

;; @struct batch-result
;; @brief Result of processing a batch request
;; @field custom-id Matches the request custom-id
;; @field type Result type: 'succeeded, 'errored, 'canceled, 'expired
;; @field data Response data for successful requests
;; @field error Error details for failed requests
(struct batch-result (custom-id type data error) #:transparent)

;; @struct batch-config
;; @brief Configuration for provider's batch processing
;; @field create-endpoint API endpoint for creating batches
;; @field status-endpoint-fn Function to generate status check endpoint
;; @field results-endpoint-fn Function to generate results retrieval endpoint
;; @field max-requests Maximum requests per batch
;; @field max-size-mb Maximum batch size in MB
;; @field timeout-hours Maximum processing time
;; @field poll-interval-seconds How often to check status
;; @field format-batch-fn Function to format batch request payload
;; @field parse-status-fn Function to parse status response
;; @field parse-results-fn Function to parse results from JSONL
(struct batch-config
        (create-endpoint status-endpoint-fn
                         results-endpoint-fn
                         max-requests
                         max-size-mb
                         timeout-hours
                         poll-interval-seconds
                         format-batch-fn
                         parse-status-fn
                         parse-results-fn)
  #:transparent)

;; @section HTTP Utilities

;; @function make-http-request
;; @brief Make HTTP request with provider authentication
;; @param provider-config Provider configuration
;; @param method HTTP method ('GET or 'POST)
;; @param url Request URL
;; @param body Optional request body
;; @return Response hash or error
(define/contract (make-http-request provider-config method url [body #f])
  (->* (provider-config? symbol? string?) ((or/c string? #f)) hash?)

  (define api-key (getenv (provider-config-api-key-env provider-config)))
  (define headers ((provider-config-headers-fn provider-config) api-key))
  (define endpoint-url (string->url url))
  (define host (url-host endpoint-url))
  (define path-string
    (string-join (map path/param-path (url-path endpoint-url)) "/" #:before-first "/"))

  (define-values (status response-headers response-port)
    (case method
      [('GET) (http-sendrecv host path-string #:ssl? #t #:method "GET" #:headers headers)]
      [('POST)
       (http-sendrecv host
                      path-string
                      #:ssl? #t
                      #:method "POST"
                      #:headers (if body
                                    (append headers '("Content-Type: application/json"))
                                    headers)
                      #:data (if body body ""))]))

  (define response-body (port->string response-port))
  (close-input-port response-port)

  (if (string-prefix? status "2")
      (with-handlers ([exn:fail? (lambda (e) (hash 'error #t 'message "Invalid JSON response"))])
        (string->jsexpr response-body))
      (hash 'error #t 'status status 'body response-body)))

;; @section Core Batch Operations

;; @function create-batch
;; @brief Create a new batch processing job
;; @param provider-config Provider configuration
;; @param batch-config Batch processing configuration
;; @param requests List of batch requests
;; @return Batch ID string
(define/contract (create-batch provider-config batch-config requests)
  (-> provider-config? batch-config? (listof batch-request?) string?)

  (when (> (length requests) (batch-config-max-requests batch-config))
    (error 'create-batch
           "Too many requests: ~a (max: ~a)"
           (length requests)
           (batch-config-max-requests batch-config)))

  (define payload ((batch-config-format-batch-fn batch-config) requests))
  (define response
    (make-http-request provider-config
                       'POST
                       (batch-config-create-endpoint batch-config)
                       (jsexpr->string payload)))

  (if (hash-has-key? response 'error)
      (error 'create-batch "Failed to create batch: ~a" response)
      (hash-ref response 'id)))

;; @function check-batch-status
;; @brief Check the status of a batch job
;; @param provider-config Provider configuration
;; @param batch-config Batch processing configuration
;; @param batch-id Batch identifier
;; @return Status hash with processing info
(define/contract (check-batch-status provider-config batch-config batch-id)
  (-> provider-config? batch-config? string? hash?)

  (define status-url ((batch-config-status-endpoint-fn batch-config) batch-id))
  (define response (make-http-request provider-config 'GET status-url))

  (if (hash-has-key? response 'error)
      response
      ((batch-config-parse-status-fn batch-config) response)))

;; @function get-batch-results
;; @brief Retrieve results from a completed batch
;; @param provider-config Provider configuration
;; @param batch-config Batch processing configuration
;; @param batch-id Batch identifier
;; @return List of batch results
(define/contract (get-batch-results provider-config batch-config batch-id)
  (-> provider-config? batch-config? string? (listof batch-result?))

  ;; First get the batch status to find results URL
  (define status (check-batch-status provider-config batch-config batch-id))

  (if (hash-has-key? status 'error)
      (error 'get-batch-results "Failed to get batch status: ~a" status)
      (let ([results-url (hash-ref status 'results-url #f)])
        (if results-url
            (let ([response (make-http-request provider-config 'GET results-url)])
              (if (hash-has-key? response 'error)
                  (error 'get-batch-results "Failed to get results: ~a" response)
                  ((batch-config-parse-results-fn batch-config) (hash-ref response 'body ""))))
            '()))))

;; @function wait-for-batch-completion
;; @brief Wait for batch to complete, polling periodically
;; @param provider-config Provider configuration
;; @param batch-config Batch processing configuration
;; @param batch-id Batch identifier
;; @return Final status hash
(define/contract (wait-for-batch-completion provider-config batch-config batch-id)
  (-> provider-config? batch-config? string? hash?)

  (define poll-interval (batch-config-poll-interval-seconds batch-config))
  (define timeout-hours (batch-config-timeout-hours batch-config))
  (define start-time (current-seconds))
  (define timeout-seconds (* timeout-hours 3600))

  (let loop ()
    (define status (check-batch-status provider-config batch-config batch-id))

    (cond
      [(hash-has-key? status 'error) status]
      [(equal? (hash-ref status 'processing-status) "ended") status]
      [(> (- (current-seconds) start-time) timeout-seconds)
       (hash 'error #t 'type 'timeout 'message "Batch processing timeout")]
      [else
       (sleep poll-interval)
       (loop)])))

;; @function process-batch
;; @brief Complete batch processing workflow
;; @param provider-config Provider configuration
;; @param batch-config Batch processing configuration
;; @param requests List of batch requests
;; @return List of batch results
(define/contract (process-batch provider-config batch-config requests)
  (-> provider-config? batch-config? (listof batch-request?) (listof batch-result?))

  (log-info "Creating batch with ~a requests" (length requests))
  (define batch-id (create-batch provider-config batch-config requests))

  (log-info "Waiting for batch ~a to complete" batch-id)
  (define final-status (wait-for-batch-completion provider-config batch-config batch-id))

  (if (hash-has-key? final-status 'error)
      (error 'process-batch "Batch processing failed: ~a" final-status)
      (begin
        (log-info "Batch completed, retrieving results")
        (get-batch-results provider-config batch-config batch-id))))

;; @section Anthropic Batch Configuration

;; @function format-anthropic-batch
;; @brief Format requests for Anthropic batch API
;; @param requests List of batch requests
;; @return Formatted payload hash
(define/contract (format-anthropic-batch requests)
  (-> (listof batch-request?) hash?)
  (hash 'requests
        (map (lambda (req)
               (hash 'custom_id (batch-request-custom-id req) 'params (batch-request-params req)))
             requests)))

;; @function parse-anthropic-status
;; @brief Parse Anthropic batch status response
;; @param response Raw API response hash
;; @return Parsed status hash
(define/contract (parse-anthropic-status response)
  (-> hash? hash?)
  (hash 'id
        (hash-ref response 'id)
        'processing-status
        (hash-ref response 'processing_status)
        'request-counts
        (hash-ref response 'request_counts)
        'results-url
        (hash-ref response 'results_url #f)
        'created-at
        (hash-ref response 'created_at)
        'expires-at
        (hash-ref response 'expires_at)))

;; @function parse-anthropic-results
;; @brief Parse Anthropic batch results from JSONL
;; @param jsonl-string JSONL formatted results
;; @return List of batch results
(define/contract (parse-anthropic-results jsonl-string)
  (-> string? (listof batch-result?))
  (define lines (string-split jsonl-string "\n"))
  (filter-map
   (lambda (line)
     (if (string=? (string-trim line) "")
         #f
         (let ([result (string->jsexpr line)])
           (define custom-id (hash-ref result 'custom_id))
           (define result-data (hash-ref result 'result))
           (define result-type (string->symbol (hash-ref result-data 'type)))

           (case result-type
             [('succeeded) (batch-result custom-id 'succeeded (hash-ref result-data 'message) #f)]
             [('errored) (batch-result custom-id 'errored #f (hash-ref result-data 'error))]
             [else (batch-result custom-id result-type #f #f)]))))
   lines))

;; @constant anthropic-batch-config
;; @brief Batch configuration for Anthropic
(define anthropic-batch-config
  (batch-config
   "https://api.anthropic.com/v1/messages/batches"
   (lambda (batch-id) (format "https://api.anthropic.com/v1/messages/batches/~a" batch-id))
   (lambda (batch-id) (format "https://api.anthropic.com/v1/messages/batches/~a" batch-id))
   100000 ; max requests
   256 ; max size MB
   24 ; timeout hours
   30 ; poll interval seconds
   format-anthropic-batch
   parse-anthropic-status
   parse-anthropic-results))

;; @section Tests
(module+ test
  (require rackunit)

  (test-case "Batch Request/Result Structures"
    (define req (batch-request "test-1" (hash 'model "claude-3-haiku" 'messages '())))
    (check-equal? (batch-request-custom-id req) "test-1")

    (define result (batch-result "test-1" 'succeeded (hash 'content "Hello") #f))
    (check-equal? (batch-result-type result) 'succeeded))

  (test-case "Anthropic Batch Formatting"
    (define requests
      (list (batch-request "req-1" (hash 'model "claude-3-haiku"))
            (batch-request "req-2" (hash 'model "claude-3-sonnet"))))
    (define formatted (format-anthropic-batch requests))
    (check-true (hash-has-key? formatted 'requests))
    (check-equal? (length (hash-ref formatted 'requests)) 2))

  (test-case "JSONL Parsing"
    (define jsonl
      "{\"custom_id\":\"test-1\",\"result\":{\"type\":\"succeeded\",\"message\":{\"content\":\"Hello\"}}}\n{\"custom_id\":\"test-2\",\"result\":{\"type\":\"errored\",\"error\":{\"type\":\"invalid_request\"}}}")
    (define results (parse-anthropic-results jsonl))
    (check-equal? (length results) 2)
    (check-equal? (batch-result-type (first results)) 'succeeded)
    (check-equal? (batch-result-type (second results)) 'errored)))
