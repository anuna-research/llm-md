#lang racket

;; @title Web Fetch Tool
;; @description URL fetching and web content extraction utilities
;; @author Anuna Research

(require racket/contract
         racket/string
         racket/exn
         net/url
         html-parsing
         sxml
         "../logging.rkt")

(provide (contract-out
          [fetch-url-content (-> string? string?)]
          [fetch-url-simple (-> string? (or/c string? #f))]
          [is-url-string? (-> any/c boolean?)]))

;; @function is-url-string?
;; @description Determines if a string is a URL
;; @param s The value to check
;; @return #t if the string is a URL, #f otherwise
(define (is-url-string? s)
  (and (string? s) (or (string-prefix? s "http://") (string-prefix? s "https://"))))

;; @function fetch-url-simple
;; @description Simple URL fetching without HTML parsing (for agent definitions)
;; @param url-string The URL to fetch
;; @return Raw content as string or #f if fetching fails
(define (fetch-url-simple url-string)
  (log-debug "Fetching URL (simple): ~a" url-string)
  (with-handlers ([exn:fail? (lambda (e)
                               (log-error "Failed to fetch URL '~a': ~a" url-string (exn-message e))
                               #f)])
    (let* ([uri (string->url url-string)]
           [port-no (url-port uri)]
           [actual-port (if port-no
                            (url-port uri)
                            (if (equal? (url-scheme uri) "https") 443 80))])
      (call-with-input-file* (lambda () (get-pure-port uri #:port actual-port)) port->string))))

;; @function fetch-url-content
;; @description Fetches HTML content from URL and extracts readable text
;; @param url-string The URL to fetch content from  
;; @return Text content extracted from the URL
(define (fetch-url-content url-string)
  (log-debug "Fetching URL with HTML parsing: ~a" url-string)
  (with-handlers ([exn:fail:network? (lambda (e)
                                       (log-warning "Network error fetching URL: ~a" (exn-message e))
                                       (format "Error fetching URL: ~a" (exn-message e)))]
                  [exn:fail? (lambda (e)
                               (log-warning "Error fetching URL: ~a" (exn-message e))
                               (format "Error fetching URL: ~a" (exn-message e)))])
    (let* ([url (string->url url-string)]
           [port #f])
      (log-debug "Attempting to connect to URL")
      (with-handlers ([exn:fail? (lambda (e)
                                   (when port
                                     (close-input-port port))
                                   (raise e))])
        (set! port (get-pure-port url))
        (log-debug "Successfully connected to URL")
        (let ([html (port->string port)])
          (close-input-port port)
          (log-debug "Successfully fetched HTML content (~a bytes)" (string-length html))
          (let* ([sxml (with-handlers ([exn:fail? (lambda (e)
                                                    (log-warning "Failed to parse HTML: ~a" (exn-message e))
                                                    '())])
                         (html->xexp html))]
                 [text
                  (string-join
                   (with-handlers ([exn:fail?
                                    (lambda (e)
                                      (log-warning "Failed to extract text from HTML: ~a" (exn-message e))
                                      '("Error extracting readable text"))])
                     ((sxpath
                       "//body//text()[not(ancestor::script) and not(ancestor::style) and normalize-space(.) != '']")
                      sxml))
                   " ")])
            (log-debug "Extracted ~a bytes of readable text" (string-length text))
            text))))))

;; Module tests
(module+ test
  (require rackunit)
  
  (test-case "URL detection"
    (check-true (is-url-string? "http://example.com"))
    (check-true (is-url-string? "https://example.com"))
    (check-false (is-url-string? "ftp://example.com"))
    (check-false (is-url-string? "example.com"))
    (check-false (is-url-string? "/path/to/file"))
    (check-false (is-url-string? 123)))

  (test-case "Simple URL fetch error handling"
    ;; Test with invalid URL (should return #f)
    (check-false (fetch-url-simple "not-a-url")))

  (test-case "HTML URL fetch error handling"
    ;; Test with invalid URL (should return error message)
    (define result (fetch-url-content "not-a-url"))
    (check-true (string? result))
    (check-true (string-contains? result "Error"))))