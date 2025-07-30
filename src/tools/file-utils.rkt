#lang racket

;; @title File Utilities Tool
;; @description File system utilities including path resolution and image processing
;; @author Anuna Research

(require racket/contract
         racket/string
         racket/path
         racket/file
         net/base64
         "../logging.rkt")

(provide (contract-out
          [resolve-file-path (-> string? (or/c string? #f))]
          [image-path->base64 (-> string? string?)]
          [current-root-directory (parameter/c (or/c path? path-string?))]
          [is-file-path-string? (-> any/c boolean?)]))

;; Parameter for current root directory (defaults to current directory)
(define current-root-directory (make-parameter (current-directory)))

;; @function is-file-path-string?
;; @description Determines if a string is a file path that exists
;; @param s The value to check
;; @return #t if the string is a file path that exists, #f otherwise
(define (is-file-path-string? s)
  (and (string? s) 
       (not (or (string-prefix? s "http://") (string-prefix? s "https://")))
       (resolve-file-path s)
       #t))

;; @function resolve-file-path
;; @description Resolves a file path considering both root directory and current directory
;; @param path Path to resolve
;; @return Resolved path or #f if not found
(define (resolve-file-path path)
  ;; Handle empty or invalid paths early
  (if (or (not (string? path)) (string=? path ""))
      #f
      (let ([cwd (current-directory)]
            [root-dir (current-root-directory)])
        ;; Calculate paths to try
        (define paths-to-try
          (if (absolute-path? path)
              ;; If it's already an absolute path, just try it as-is
              (list path)
              ;; Otherwise try relative path combinations
              (list path
                    ;; Try paths relative to root directory
                    (if (string-prefix? path "./")
                        (path->string (build-path root-dir (substring path 2)))
                        (path->string (build-path root-dir path)))
                    ;; Try relative path based on current directory
                    (if (string-prefix? path "./")
                        (path->string (build-path cwd (substring path 2)))
                        (path->string (build-path cwd path)))
                    ;; Try path in examples directory
                    (path->string (build-path cwd
                                              "examples"
                                              (if (string-prefix? path "./")
                                                  (substring path 2)
                                                  path))))))

        ;; Try each path and return the first that exists
        (for/first ([p (in-list paths-to-try)]
                    #:when (file-exists? p))
          p))))

;; @function image-path->base64
;; @description Converts an image path to base64 encoding if it's a local file
;; @param url The image URL or file path
;; @return Either the original URL or a base64 data URL with MIME type
(define (image-path->base64 url)
  (cond
    ;; If it's already a data URL, return as is
    [(string-prefix? url "data:image/") url]

    ;; If it's an HTTP(S) URL, return as is
    [(or (string-prefix? url "http://") (string-prefix? url "https://")) url]

    ;; Check if it's a local file path
    [else
     ;; Use our resolve-file-path function to try different paths
     (define path-str (resolve-file-path url))

     (if path-str
         (with-handlers ([exn:fail? (λ (e)
                                      (log-error "Error reading image file: ~a" (exn-message e))
                                      url)])
           ;; Convert path string to path object
           (define path (string->path path-str))

           ;; Read the file and convert directly to base64 (no streaming)
           (define file-bytes (file->bytes path))
           (define base64-str (bytes->string/utf-8 (base64-encode file-bytes #"")))

           ;; Properly handle file extension which could be a byte string or string
           (define extension (path-get-extension path))
           (define extension-str
             (if (bytes? extension)
                 (bytes->string/utf-8 extension)
                 extension))

           ;; Determine MIME type from file extension string
           (define mime-type
             (case (string->symbol (substring extension-str 1))
               [(png) "image/png"]
               [(jpg jpeg) "image/jpeg"]
               [(gif) "image/gif"]
               [(webp) "image/webp"]
               [else "application/octet-stream"]))

           ;; Return data URL
           (format "data:~a;base64,~a" mime-type base64-str))

         ;; If file doesn't exist, return the original URL
         (begin
           (log-warning "Image file not found: ~a" url)
           url))]))

;; Module tests
(module+ test
  (require rackunit)

  (test-case "File path detection"
    (check-false (is-file-path-string? "http://example.com"))
    (check-false (is-file-path-string? "https://example.com"))
    (check-false (is-file-path-string? 123))
    (check-false (is-file-path-string? "/non/existent/path")))

  (test-case "File path resolution"
    ;; Test with non-existent relative file
    (check-false (resolve-file-path "non-existent-file.txt"))
    
    ;; Test with non-existent absolute path
    (check-false (resolve-file-path "/non/existent/path.txt"))
    
    ;; Test with empty string
    (check-false (resolve-file-path "")))

  (test-case "Image path to base64 conversion"
    ;; Test with non-existent file (should handle gracefully)
    (check-equal? (image-path->base64 "/non/existent/image.png") "/non/existent/image.png")
    
    ;; Test with empty string
    (check-equal? (image-path->base64 "") "")
    
    ;; Test with HTTP URL (should return as-is)
    (check-equal? (image-path->base64 "http://example.com/image.png") "http://example.com/image.png")
    
    ;; Test with data URL (should return as-is)
    (check-equal? (image-path->base64 "data:image/png;base64,abc") "data:image/png;base64,abc")))