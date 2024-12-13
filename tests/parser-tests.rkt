#lang racket

(require rackunit
         rackunit/text-ui
         "../src/parser/parser.rkt"
         "../src/parser/ast.rkt"
         racket/path)

(provide run-parser-tests)

;; @brief Runs all parser tests for LLM-MD files in the examples directory
;; @return [void]
(define (run-parser-tests)
  (run-tests
   (test-suite
    "LLM-MD Parser Tests"
    
    (test-suite
     "Escaped Text Tests"
     (let ([result (parse-example-file "escaped-text.md")])
       (test-case "Basic Structure"
                  (check-pred llm-md-file? result)
                  (check-true (> (length (llm-md-file-messages result)) 0)))
       
       (test-case "Context Message"
                  (define context
                    (findf context-message? (llm-md-file-messages result)))
                  (check-pred context-message? context)
                  (check-pred hash? (context-message-toml-data context))
                  (check-equal?
                   (hash-ref (context-message-toml-data context) 'title)
                   "Escaped Text and Comments Test"))
       
       (test-case "Escaped Content"
                  (define agent-msgs
                    (filter agent-message? (llm-md-file-messages result)))
                  (check-true
                   (escaped-text? (ormap (λ (msg)
                                                (findf escaped-text?
                                                       (agent-message-content msg)))
                                              agent-msgs))))))
    
    (test-suite
     "Basic Messages Tests"
     (let ([result (parse-example-file "basic-messages.md")])
       (test-case "Agent Chains"
                  (define agent-msgs
                    (filter agent-message? (llm-md-file-messages result)))
                  
                  (for ([msg agent-msgs])
                    (check-pred agent-chain? (agent-message-agent-chain msg))
                    (check-true
                     (andmap agent-element?
                             (agent-chain-elements
                              (agent-message-agent-chain msg))))))))
    
    (test-suite
     "Control Flow Tests"
     (let ([result (parse-example-file "control-flow.md")])
       (test-case "Control Statements"
                  (define commands
                    (filter llm-md-command?
                            (flatten
                             (map agent-message-content
                                  (filter agent-message?
                                          (llm-md-file-messages result))))))
                  
                  (check-true
                   (ormap (λ (cmd)
                            (return-statement?
                             (llm-md-command-content cmd)))
                          commands)))))
    
    (test-suite
     "Shell Commands Tests"
     (let ([result (parse-example-file "shell-commands.md")])
       (test-case "Shell Commands"
                  (define commands
                    (filter llm-md-command?
                            (flatten
                             (map agent-message-content
                                  (filter agent-message?
                                          (llm-md-file-messages result))))))
                  
                  (check-true
                   (ormap (λ (cmd)
                            (shell-command?
                             (llm-md-command-content cmd)))
                          commands)))))
    
    (test-suite
     "Links and Images Tests"
     (let ([result (parse-example-file "links-and-images.md")])
       (test-case "Links"
                  (define content
                    (flatten
                     (map agent-message-content
                          (filter agent-message?
                                  (llm-md-file-messages result)))))
                  (check-true (ormap link? content)))
       
       (test-case "Images"
                  (define content
                    (flatten
                     (map agent-message-content
                          (filter agent-message?
                                  (llm-md-file-messages result)))))
                  (check-true (ormap image? content)))))
    
    (test-suite
     "Variables Tests"
     (let ([result (parse-example-file "variables.md")])
       (test-case "Variable Assignments"
                  (define assignments
                    (filter assignment?
                            (map llm-md-command-content
                                 (filter llm-md-command?
                                         (flatten
                                          (map agent-message-content
                                               (filter agent-message?
                                                       (llm-md-file-messages result))))))))
                  (check-true (> (length assignments) 0))
                  
                  ; Check specific assignments
                  (check-equal?
                   (variable-name (assignment-variable (first assignments)))
                   "name")
                  (check-equal?
                   (string-text-text (assignment-value (first assignments)))
                   "Alice"))
       
       (test-case "Variable References"
                  (define var-refs
                    (filter variable?
                            (map llm-md-command-content
                                 (filter llm-md-command?
                                         (flatten
                                          (map agent-message-content
                                               (filter agent-message?
                                                       (llm-md-file-messages result))))))))
                  (check-true (> (length var-refs) 0))
                  
                  ; Check specific variable references
                  (check-equal?
                   (variable-name (first var-refs))
                   "name"))
       
       (test-case "Pending Response"
                  (define pending-responses
                    (filter pending-response?
                            (map assignment-value
                                 (filter assignment?
                                         (map llm-md-command-content
                                              (filter llm-md-command?
                                                      (flatten
                                                       (map agent-message-content
                                                            (filter agent-message?
                                                                    (llm-md-file-messages result))))))))))
                  (check-true (> (length pending-responses) 0)))))
    
    (test-suite
     "Complex Chains Tests"
     (let ([result (parse-example-file "complex-chains.md")])
       (test-case "Complex Agent Chains"
                  (define chains
                    (map agent-message-agent-chain
                         (filter agent-message?
                                 (llm-md-file-messages result))))
                  
                  (check-true
                   (ormap (λ (chain)
                            (> (length (agent-chain-elements chain)) 2))
                          chains)))
       
       (test-case "Agent Labels"
                  (define elements
                    (flatten
                     (map agent-chain-elements
                          (map agent-message-agent-chain
                               (filter agent-message?
                                       (llm-md-file-messages result))))))
                  
                  (check-true
                   (agent-label? (ormap (λ (elem)
                                         (agent-element-label elem))
                                       elements)))))))))

;; @brief Helper function to parse a file from the examples directory
;; @param [string?] filename The name of the file to parse
;; @return [llm-md-file?] The parsed AST
(define (parse-example-file filename)
  (define example-path
    (build-path (current-directory) "examples" filename))

  (printf "parsing ~a \n" example-path)

  (with-handlers ([exn:fail?
                   (λ (e)
                     (printf "Error parsing ~a: ~a\n"
                             filename
                             (exn-message e))
                     #f)])
    (call-with-input-file example-path
      (λ (port)
        (port-count-lines! port)
        (define-values (result start end)
          (parse-llm-md port))
        result))))

(module+ test
  (run-parser-tests))
