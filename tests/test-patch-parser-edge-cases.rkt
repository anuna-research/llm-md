#lang racket

(require "../src/parser/parser.rkt"
         "../src/logging.rkt")

;; Test edge cases for the patch parser
(printf "Testing patch parser edge cases...\n\n")

;; Test 1: No patches in content
(printf "Test 1: No patches\n")
(define test1 "### user >>> assistant\nJust regular content without patches.\n")
(define patches1 (extract-patches-from-content "Just regular content without patches."))
(printf "Found ~a patches (should be 0)\n\n" (length patches1))

;; Test 2: Patch with no code block
(printf "Test 2: Patch with no code block\n")
(define test2 "##### Update: src/test.txt\nThis is just plain text content")
(define patches2 (extract-patches-from-content test2))
(printf "Found ~a patches\n" (length patches2))
(when (> (length patches2) 0)
  (printf "Contents: ~s\n" (hash-ref (first patches2) 'contents)))
(printf "\n")

;; Test 3: Empty code block
(printf "Test 3: Empty code block\n") 
(define test3 "##### Create: empty.txt\n```\n```")
(define patches3 (extract-patches-from-content test3))
(printf "Found ~a patches\n" (length patches3))
(when (> (length patches3) 0)
  (printf "Contents: ~s\n" (hash-ref (first patches3) 'contents)))
(printf "\n")

;; Test 4: Patch with language identifier
(printf "Test 4: Patch with language identifier\n")
(define test4 "##### Update: test.py\npython\nprint('hello')")
(define patches4 (extract-patches-from-content test4))
(printf "Found ~a patches\n" (length patches4))
(when (> (length patches4) 0)
  (printf "Contents: ~s\n" (hash-ref (first patches4) 'contents)))
(printf "\n")

;; Test 5: Patch with existing ID
(printf "Test 5: Patch with existing ID\n")
(define test5 "<!-- patch-id: my-custom-id -->\n##### Delete: old-file.txt\nFile to be deleted")
(define patches5 (extract-patches-from-content test5))
(printf "Found ~a patches\n" (length patches5))
(when (> (length patches5) 0)
  (printf "ID: ~s (should be my-custom-id)\n" (hash-ref (first patches5) 'id))
  (printf "Existing ID?: ~s (should be #t)\n" (hash-ref (first patches5) 'existing-id?)))

(printf "\nAll tests completed.\n")