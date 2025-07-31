#lang racket

;; HTTP Client Tool Implementation
;; Provides HTTP request functionality for LLM-MD tools

(require racket/contract
         racket/string
         racket/port
         racket/system
         json
         net/http-client
         net/uri-codec
         net/url
         "../logging.rkt"
         "../interpreter/environment.rkt")

(provide (contract-out
          [http-get (-> string? (hash/c symbol? any/c) string?)]
          [http-post (-> string? any/c (hash/c symbol? any/c) string?)]
          [http-put (-> string? any/c (hash/c symbol? any/c) string?)]
          [http-delete (-> string? (hash/c symbol? any/c) string?)]
          [http-request (-> string? string? (hash/c symbol? any/c) any/c string?)]
          [parse-http-response (-> string? string? any/c)]
          [execute-http-operation (-> hash? (listof string?) (hash/c symbol? any/c) string?)]
          [http-get-wrapper (-> (listof string?) (hash/c symbol? any/c) any/c string?)]
          [http-post-wrapper (-> (listof string?) (hash/c symbol? any/c) any/c string?)]
          [http-put-wrapper (-> (listof string?) (hash/c symbol? any/c) any/c string?)]
          [http-delete-wrapper (-> (listof string?) (hash/c symbol? any/c) any/c string?)]
          [fetch-webpage-wrapper (-> (listof string?) (hash/c symbol? any/c) any/c string?)]
          [build-url (-> string? string? (hash/c any/c any/c) string?)]
          [build-query-string (-> (hash/c any/c any/c) string?)]
          [expand-path-template (-> string? (listof string?) string?)]
          [filter-headers-from-flags (-> (hash/c symbol? any/c) (hash/c symbol? any/c))]
          [format-http-response (-> string? string? string?)]))

;; HTTP request wrapper with error handling
(define (http-request method url headers data)
  "Execute HTTP request with specified method"
  ;; Simple URL parsing for basic HTTP requests
  (define url-parts (regexp-match #rx"^https?://([^/]+)(/.*)?" url))
  (unless url-parts
    (error 'http-request "Invalid URL format: ~a" url))

  (define host-port (second url-parts))
  (define path (or (third url-parts) "/"))
  (define ssl? (string-prefix? url "https"))

  ;; Extract host and port
  (define host-parts (string-split host-port ":"))
  (define host (first host-parts))
  (define port-num
    (if (> (length host-parts) 1)
        (string->number (second host-parts))
        (if ssl? 443 80)))

  (with-handlers ([exn:fail? (λ (e)
                               (log-error "HTTP request failed: ~a" (exn-message e))
                               (format "HTTP Error: ~a" (exn-message e)))])

    (log-debug "HTTP ~a request to ~a" method url)

    ;; Convert headers hash to association list
    (define header-list
      (for/list ([(k v) (in-hash headers)])
        (list (symbol->string k) (format "~a" v))))

    ;; Add default headers
    (define full-headers
      (append header-list
              (list (list "User-Agent" "LLM-MD/1.0.0")
                    (list "Accept" "application/json, text/plain, */*"))))

    (define-values (status-line response-headers response-port)
      (cond
        [(string=? method "GET")
         (http-sendrecv host path #:ssl? ssl? #:port port-num #:headers full-headers)]
        [(string=? method "POST")
         (define post-data
           (if (string? data)
               data
               (jsexpr->string data)))
         (define content-headers (cons (list "Content-Type" "application/json") full-headers))
         (http-sendrecv host
                        path
                        #:ssl? ssl?
                        #:port port-num
                        #:method "POST"
                        #:data post-data
                        #:headers content-headers)]
        [(string=? method "PUT")
         (define put-data
           (if (string? data)
               data
               (jsexpr->string data)))
         (define content-headers (cons (list "Content-Type" "application/json") full-headers))
         (http-sendrecv host
                        path
                        #:ssl? ssl?
                        #:port port-num
                        #:method "PUT"
                        #:data put-data
                        #:headers content-headers)]
        [(string=? method "DELETE")
         (http-sendrecv host
                        path
                        #:ssl? ssl?
                        #:port port-num
                        #:method "DELETE"
                        #:headers full-headers)]
        [else (error 'http-request "Unsupported HTTP method: ~a" method)]))

    (define response-body (port->string response-port))
    (close-input-port response-port)

    ;; Parse status code
    (define status-code-match (regexp-match #rx"HTTP/[0-9.]+ ([0-9]+)" status-line))
    (define status-code
      (if status-code-match
          (string->number (second status-code-match))
          500))

    (if (and (>= status-code 200) (< status-code 300))
        response-body
        (error 'http-request "HTTP ~a: ~a" status-code response-body))))

;; Convenience functions for common HTTP methods
(define (http-get url headers)
  "Execute HTTP GET request"
  (http-request "GET" url headers #f))

(define (http-post url data headers)
  "Execute HTTP POST request"
  (http-request "POST" url headers data))

(define (http-put url data headers)
  "Execute HTTP PUT request"
  (http-request "PUT" url headers data))

(define (http-delete url headers)
  "Execute HTTP DELETE request"
  (http-request "DELETE" url headers #f))

;; Response parsing
(define (parse-http-response response content-type)
  "Parse HTTP response based on content type"
  (cond
    [(or (string-contains? content-type "application/json")
         (string-contains? content-type "text/json"))
     (with-handlers ([exn:fail? (λ (e) response)]) ; Fall back to raw text if JSON parsing fails
       (string->jsexpr response))]
    [(string-contains? content-type "text/") response]
    [else response]))

;; URL building and query parameter handling
(define (build-url base-url path query-params)
  "Build URL with path and query parameters"
  (define full-path
    (if (string-prefix? path "/")
        path
        (string-append "/" path)))
  (define base (string-append base-url full-path))

  (if (hash-empty? query-params)
      base
      (string-append base "?" (build-query-string query-params))))

(define (build-query-string params)
  "Build query string from parameters hash"
  (string-join (for/list ([(k v) (in-hash params)])
                 (format "~a=~a" (uri-encode (symbol->string k)) (uri-encode (format "~a" v))))
               "&"))

;; Execute HTTP operation based on tool configuration
(define (execute-http-operation operation args flags)
  "Execute HTTP operation from tool configuration"
  (define method (hash-ref operation 'method "GET"))
  (define path-template (hash-ref operation 'path ""))
  (define base-url (hash-ref operation 'base_url ""))
  (define default-headers (hash-ref operation 'headers (hash)))

  ;; Expand path template with arguments
  (define expanded-path (expand-path-template path-template args))
  (define full-url (build-url base-url expanded-path (hash)))

  ;; Merge default headers with flag headers
  (define flag-headers (filter-headers-from-flags flags))
  (define request-headers (make-hash))
  (for ([(k v) (in-hash default-headers)])
    (hash-set! request-headers k v))
  (for ([(k v) (in-hash flag-headers)])
    (hash-set! request-headers k v))

  ;; Extract request body from flags or args
  (define request-data (extract-request-data method args flags))

  ;; Execute request
  (define response (http-request method full-url request-headers request-data))

  ;; Format response based on format flag
  (define format-type (hash-ref flags 'format "auto"))
  (format-http-response response format-type))

(define (expand-path-template template args)
  "Expand path template with positional arguments"
  (define result template)
  (for ([arg args]
        [i (in-naturals)])
    (set! result (string-replace result (format "{~a}" i) (uri-encode arg))))

  ;; Also support named placeholders {endpoint}
  (when (>= (length args) 1)
    (set! result (string-replace result "{endpoint}" (uri-encode (first args)))))

  result)

(define (filter-headers-from-flags flags)
  "Extract headers from flags (--header-name=value)"
  (define headers (make-hash))
  (for ([(flag-name flag-value) (in-hash flags)])
    (define flag-str (symbol->string flag-name))
    (when (string-prefix? flag-str "header-")
      (define header-name (substring flag-str 7)) ; Remove "header-" prefix
      (hash-set! headers (string->symbol header-name) flag-value)))
  headers)

(define (extract-request-data method args flags)
  "Extract request data for POST/PUT requests"
  (cond
    [(member method '("POST" "PUT"))
     (cond
       [(hash-has-key? flags 'data) (hash-ref flags 'data)]
       [(and (> (length args) 1) (member method '("POST" "PUT"))) (second args)]
       [else #f])]
    [else #f]))

(define (format-http-response response format-type)
  "Format HTTP response based on requested format"
  (case (string->symbol format-type)
    [(json)
     (with-handlers ([exn:fail? (λ (e) response)])
       (jsexpr->string (string->jsexpr response) #:indent 2))]
    [(raw text) response]
    [(auto)
     ;; Try to detect if it's JSON and format accordingly
     (with-handlers ([exn:fail? (λ (e) response)])
       (define parsed (string->jsexpr response))
       (jsexpr->string parsed #:indent 2))]
    [else response]))

;; Built-in HTTP tool operations
(define (http-get-wrapper args flags env)
  "Wrapper for HTTP GET operation"
  (unless (>= (length args) 1)
    (error 'http-get "Missing URL argument"))

  (define url (first args))
  (define headers (filter-headers-from-flags flags))
  (define response (http-get url headers))
  (format-http-response response (hash-ref flags 'format "auto")))

(define (http-post-wrapper args flags env)
  "Wrapper for HTTP POST operation"
  (unless (>= (length args) 1)
    (error 'http-post "Missing URL argument"))

  (define url (first args))
  (define data
    (if (>= (length args) 2)
        (second args)
        ""))
  (define headers (filter-headers-from-flags flags))
  (define response (http-post url data headers))
  (format-http-response response (hash-ref flags 'format "auto")))

(define (http-put-wrapper args flags env)
  "Wrapper for HTTP PUT operation"
  (unless (>= (length args) 1)
    (error 'http-put "Missing URL argument"))

  (define url (first args))
  (define data
    (if (>= (length args) 2)
        (second args)
        ""))
  (define headers (filter-headers-from-flags flags))
  (define response (http-put url data headers))
  (format-http-response response (hash-ref flags 'format "auto")))

(define (http-delete-wrapper args flags env)
  "Wrapper for HTTP DELETE operation"
  (unless (>= (length args) 1)
    (error 'http-delete "Missing URL argument"))

  (define url (first args))
  (define headers (filter-headers-from-flags flags))
  (define response (http-delete url headers))
  (format-http-response response (hash-ref flags 'format "auto")))

;; Web page fetching
(define (fetch-webpage-wrapper args flags env)
  "Fetch and extract content from a web page"
  (unless (>= (length args) 1)
    (error 'fetch-webpage "Missing URL argument"))

  (define url (first args))
  (define headers (hash 'User-Agent "LLM-MD Web Fetcher/1.0.0"))
  (define response (http-get url headers))

  ;; Basic HTML content extraction (simplified)
  (define extract-text? (hash-ref flags 'text-only #f))
  (if extract-text?
      (extract-text-from-html response)
      response))

(define (extract-text-from-html html)
  "Extract text content from HTML (basic implementation)"
  ;; This is a very basic implementation
  ;; In production, you'd want to use a proper HTML parser
  (define no-tags (regexp-replace* #rx"<[^>]*>" html ""))
  (define no-entities (regexp-replace* #rx"&[a-zA-Z0-9#]+;" no-tags " "))
  (regexp-replace* #rx"\\s+" (string-trim no-entities) " "))

(module+ test
  (require rackunit)

  (test-case "URL building"
    (check-equal? (build-url "https://api.example.com" "/users" (hash))
                  "https://api.example.com/users")
    (check-equal? (build-url "https://api.example.com" "users" (hash 'limit 10))
                  "https://api.example.com/users?limit=10"))

  (test-case "Query string building"
    (check-equal? (build-query-string (hash 'foo "bar" 'baz 123)) "foo=bar&baz=123"))

  (test-case "Path template expansion"
    (check-equal? (expand-path-template "/users/{0}" '("123")) "/users/123")
    (check-equal? (expand-path-template "/api/{endpoint}" '("users")) "/api/users"))

  (test-case "Header extraction from flags"
    (define flags
      (hash 'header-authorization
            "Bearer token123"
            'header-content-type
            "application/json"
            'format
            "json"))
    (define headers (filter-headers-from-flags flags))
    (check-equal? (hash-ref headers 'authorization) "Bearer token123")
    (check-equal? (hash-ref headers 'content-type) "application/json")
    (check-false (hash-has-key? headers 'format)))

  (test-case "Response formatting"
    (define json-response "{\"name\": \"test\", \"value\": 123}")
    (check-true (string? (format-http-response json-response "json")))
    (check-true (string? (format-http-response json-response "raw")))
    (check-true (string? (format-http-response "plain text" "text"))))

  (test-case "HTML text extraction"
    (define html "<html><body><h1>Title</h1><p>Content here</p></body></html>")
    (define text (extract-text-from-html html))
    (check-true (string-contains? text "Title"))
    (check-true (string-contains? text "Content here"))
    (check-false (string-contains? text "<"))))
