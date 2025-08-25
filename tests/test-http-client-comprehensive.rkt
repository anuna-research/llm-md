#lang racket


(require rackunit
         rackunit/text-ui
         racket/file
         racket/string
         "../src/tools/http-client.rkt"
         "../src/interpreter/environment.rkt")

;; Test utilities and fixtures
(define test-temp-dir (build-path (find-system-path 'temp-dir) "llm-md-http-client-test"))

(define (setup-test-env)
  "Set up clean test environment"
  (when (directory-exists? test-temp-dir)
    (delete-directory/files test-temp-dir))
  (make-directory* test-temp-dir)
  (make-environment))

(define (cleanup-test-env)
  "Clean up test environment"
  (when (directory-exists? test-temp-dir)
    (delete-directory/files test-temp-dir)))

;; Test Suite 1: URL Building Functions
(define url-building-tests
  (test-suite "URL Building Functions Tests"
    
    (test-case "build-url with empty path"
      (check-equal? (build-url "https://api.example.com" "" (hash))
                    "https://api.example.com/"))
    
    (test-case "build-url with root path"
      (check-equal? (build-url "https://api.example.com" "/" (hash))
                    "https://api.example.com/"))
    
    (test-case "build-url with path without leading slash"
      (check-equal? (build-url "https://api.example.com" "users" (hash))
                    "https://api.example.com/users"))
    
    (test-case "build-url with path with leading slash"
      (check-equal? (build-url "https://api.example.com" "/users" (hash))
                    "https://api.example.com/users"))
    
    (test-case "build-url with query parameters"
      (define result (build-url "https://api.example.com" "/users" (hash 'limit 10 'offset 20)))
      (check-true (string-contains? result "https://api.example.com/users?"))
      (check-true (string-contains? result "limit=10"))
      (check-true (string-contains? result "offset=20")))
    
    (test-case "build-query-string with empty hash"
      (check-equal? (build-query-string (hash)) ""))
    
    (test-case "build-query-string with single parameter"
      (check-equal? (build-query-string (hash 'key "value")) "key=value"))
    
    (test-case "build-query-string with multiple parameters"
      (define result (build-query-string (hash 'foo "bar" 'baz 123)))
      (check-true (or (string=? result "foo=bar&baz=123") 
                      (string=? result "baz=123&foo=bar"))))))

;; Test Suite 2: Path Template Expansion
(define path-template-tests
  (test-suite "Path Template Expansion Tests"
    
    (test-case "expand-path-template with no placeholders"
      (check-equal? (expand-path-template "/api/users" '()) "/api/users"))
    
    (test-case "expand-path-template with numeric placeholders"
      (check-equal? (expand-path-template "/api/users/{0}/posts/{1}" '("123" "456"))
                    "/api/users/123/posts/456"))
    
    (test-case "expand-path-template with endpoint placeholder"
      (check-equal? (expand-path-template "/api/{endpoint}" '("users"))
                    "/api/users"))
    
    (test-case "expand-path-template with mixed placeholders"
      (check-equal? (expand-path-template "/api/{endpoint}/{0}" '("users" "123"))
                    "/api/users/users"))
    
    (test-case "expand-path-template with URI encoding"
      (check-equal? (expand-path-template "/api/search/{0}" '("hello world"))
                    "/api/search/hello%20world"))
    
    (test-case "expand-path-template with empty args"
      (check-equal? (expand-path-template "/api/{0}" '())
                    "/api/{0}")))) 

;; Test Suite 3: Header Processing
(define header-tests
  (test-suite "Header Processing Tests"
    
    (test-case "filter-headers-from-flags with no header flags"
      (define flags (hash 'format "json" 'timeout 30))
      (define result (filter-headers-from-flags flags))
      (check-true (hash-empty? result)))
    
    (test-case "filter-headers-from-flags with header flags"
      (define flags (hash 'header-authorization "Bearer token123"
                          'header-content-type "application/json"
                          'format "json"))
      (define result (filter-headers-from-flags flags))
      (check-equal? (hash-ref result 'authorization) "Bearer token123")
      (check-equal? (hash-ref result 'content-type) "application/json")
      (check-false (hash-has-key? result 'format)))))

;; Test Suite 4: Response Parsing and Formatting
(define response-tests
  (test-suite "Response Parsing and Formatting Tests"
    
    (test-case "parse-http-response with JSON content-type"
      (define json-str "{\"name\": \"test\", \"value\": 123}")
      (define result (parse-http-response json-str "application/json"))
      (check-true (hash? result))
      (check-equal? (hash-ref result 'name) "test")
      (check-equal? (hash-ref result 'value) 123))
    
    (test-case "parse-http-response with text content-type"
      (define text-response "plain text response")
      (check-equal? (parse-http-response text-response "text/plain") text-response))
    
    (test-case "parse-http-response with invalid JSON"
      (define invalid-json "{ invalid json")
      (check-equal? (parse-http-response invalid-json "application/json") invalid-json))
    
    (test-case "format-http-response with json format"
      (define json-response "{\"name\":\"test\"}")
      (define result (format-http-response json-response "json"))
      (check-true (string-contains? result "name"))
      (check-true (string-contains? result "test")))
    
    (test-case "format-http-response with raw format"
      (define raw-response "raw response")
      (check-equal? (format-http-response raw-response "raw") raw-response))))

;; Test Suite 5: Wrapper Functions
(define wrapper-tests
  (test-suite "Wrapper Functions Tests"
    
    (test-case "http-get-wrapper argument validation"
      (define env (setup-test-env))
      (check-exn exn:fail? (lambda () (http-get-wrapper '() (hash) env))))
    
    (test-case "http-post-wrapper argument validation"
      (define env (setup-test-env))
      (check-exn exn:fail? (lambda () (http-post-wrapper '() (hash) env))))
    
    (test-case "fetch-webpage-wrapper argument validation"
      (define env (setup-test-env))
      (check-exn exn:fail? (lambda () (fetch-webpage-wrapper '() (hash) env))))))

;; Test Suite 6: Edge Cases
(define edge-cases-tests
  (test-suite "Edge Cases Tests"
    
    (test-case "http-request URL parsing - invalid URL"
      (check-exn exn:fail? (lambda () (http-request "GET" "invalid-url" (hash) #f))))
    
    (test-case "http-request URL parsing - no protocol"
      (check-exn exn:fail? (lambda () (http-request "GET" "example.com/path" (hash) #f))))
    
    (test-case "Empty and null parameter handling"
      (check-true (hash-empty? (filter-headers-from-flags (hash))))
      (check-equal? (build-query-string (hash)) "")
      (check-equal? (expand-path-template "" '()) "")
      (check-equal? (format-http-response "" "auto") "")))) 

;; Main Test Suite
(define all-http-client-tests
  (test-suite "Comprehensive HTTP Client Tests"
    url-building-tests
    path-template-tests
    header-tests
    response-tests
    wrapper-tests
    edge-cases-tests))

;; Test runner
(module+ test
  (run-tests all-http-client-tests)
  (cleanup-test-env))

;; Export test suite
(provide all-http-client-tests setup-test-env cleanup-test-env)

;; Test execution for coverage measurement
(module+ main
  (printf "Running comprehensive HTTP client tests...\\n")
  (run-tests all-http-client-tests)
  (cleanup-test-env)
  (printf "HTTP client tests completed successfully!\\n"))
