#lang racket

(require rackunit
         rackunit/text-ui
         "../src/tools/patch.rkt"
         "../src/parser/parser.rkt"
         "../src/parser/ast.rkt")

;; Regression test for patch recognition bug
;; This tests the fix for issue where patches after HTML comments were not being recognized
;; Bug: Patches were not recognized when HTML message-cost comments preceded patch markers
;; without a newline, due to extract-text-from-message not preserving newlines properly

;; Helper to extract text content from a message AST node (matches the fixed version)
(define (extract-text-from-message msg)
  (cond
    [(agent-message? msg)
     (define parts
       (for/list ([item (agent-message-content msg)])
         (cond
           [(text-content?     item) (text-content-text  item)]
           [(string-text?      item) (string-text-text   item)]
           [(newline-content?  item) "\n"]              ; PRESERVE new-lines!
           [else ""])))
     (apply string-append parts)]
    [else ""]))

(define patch-recognition-tests
  (test-suite "Patch Recognition Regression Tests"
    
    (test-case "PATCH_REGEX handles missing newline after Begin Patch marker"
      ;; This simulates the bug where HTML comments caused missing newlines
      (let ([content-with-missing-newline "#### -- Begin Patch --##### Update: file.txt\n```diff\n+new line\n```\n#### -- End Patch --"]
            [content-with-newline "#### -- Begin Patch --\n##### Update: file.txt\n```diff\n+new line\n```\n#### -- End Patch --"])
        
        ;; The old regex required a newline after "Begin Patch --"
        (define old-regex #px"#### *-- Begin Patch -- *\n([\\s\\S]*?)#### *-- End Patch --")
        ;; The new regex allows optional whitespace (including no newline)
        (define new-regex #px"#### *-- Begin Patch -- *\\s*([\\s\\S]*?)#### *-- End Patch --")
        
        ;; Old regex should fail on content without newline
        (check-equal? (length (regexp-match* old-regex content-with-missing-newline #:match-select values)) 0
                      "Old regex should not match content without newline")
        
        ;; New regex should work on both cases
        (check-equal? (length (regexp-match* new-regex content-with-missing-newline #:match-select values)) 1
                      "New regex should match content without newline")
        (check-equal? (length (regexp-match* new-regex content-with-newline #:match-select values)) 1
                      "New regex should still match content with newline")))
    
    (test-case "extract-text-from-message preserves newlines"
      ;; Test the fix for newline preservation in message text extraction
      (let* ([msg-content (list (text-content "#### -- Begin Patch --")
                               (newline-content)
                               (text-content "##### Update: file.txt")
                               (newline-content)
                               (text-content "```diff")
                               (newline-content)
                               (text-content "+new content")
                               (newline-content)
                               (text-content "```")
                               (newline-content)
                               (text-content "#### -- End Patch --"))]
             [msg (agent-message (agent-chain '()) msg-content)]
             [extracted-text (extract-text-from-message msg)])
        
        ;; The extracted text should preserve newlines
        (check-true (string-contains? extracted-text "#### -- Begin Patch --\n##### Update:")
                    "Should preserve newline after Begin Patch marker")
        (check-true (regexp-match? #px"#### *-- Begin Patch -- *\\s*([\\s\\S]*?)#### *-- End Patch --" extracted-text)
                    "Extracted text should match patch regex")))
    
    (test-case "HTML comment followed by patch markers works"
      ;; This tests the specific case from the bug report
      (let ([content "<!-- message-cost: {\"cost\":{\"amount\":0.18}} -->\n#### -- Begin Patch --\n##### Update: ./src/file.rkt\n```diff\n+added line\n```\n#### -- End Patch --"]
            [content-no-newline "<!-- message-cost: {\"cost\":{\"amount\":0.18}} -->#### -- Begin Patch --\n##### Update: ./src/file.rkt\n```diff\n+added line\n```\n#### -- End Patch --"])
        
        (define new-regex #px"#### *-- Begin Patch -- *\\s*([\\s\\S]*?)#### *-- End Patch --")
        
        ;; Both should work with the new regex
        (check-equal? (length (regexp-match* new-regex content #:match-select values)) 1
                      "Should match patch after HTML comment with newline")
        (check-equal? (length (regexp-match* new-regex content-no-newline #:match-select values)) 1
                      "Should match patch after HTML comment without newline")))))

(run-tests patch-recognition-tests)
