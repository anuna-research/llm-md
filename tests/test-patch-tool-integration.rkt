#lang racket

(require "../src/tools/patch.rkt"
         "../src/parser/parser.rkt"
         "../src/logging.rkt")

;; Test that the patch tool can parse patches using our new parser
(printf "Testing patch tool integration with new parser...\n\n")

;; Create a test conversation file
(define test-conversation-content "### user >>> assistant
Please update these files.

### assistant >>> user  
I'll help you update the files.

##### Update: src/test-example.rkt
```racket
(define (greet name)
  (printf \"Hello, ~a!\\n\" name))
```

##### Create: tests/test-example-test.rkt  
```racket
#lang racket
(require \"../src/test-example.rkt\")
(greet \"World\")
```
")

(define test-file "test-conversation-integration.md")

;; Write test file
(call-with-output-file test-file
  (lambda (port)
    (display test-conversation-content port))
  #:exists 'replace)

;; Test parsing patches directly
(printf "Testing direct patch parsing:\n")
(define patches 
  (call-with-input-file test-file
    (lambda (port)
      (parse-patches-from-file port test-file))))

(printf "Found ~a patches:\n" (length patches))
(for ([patch patches]
      [i (in-naturals 1)])
  (printf "  ~a. ~a: ~a (~a chars)\n" 
          i 
          (hash-ref patch 'type)
          (hash-ref patch 'filepath)
          (string-length (hash-ref patch 'contents))))

;; Clean up
(delete-file test-file)

(printf "\nIntegration test completed successfully!\n")