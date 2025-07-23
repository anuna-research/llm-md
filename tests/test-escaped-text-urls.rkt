#lang racket

(require rackunit
         rackunit/text-ui
         "../src/parser/parser.rkt"
         "../src/parser/ast.rkt")

;; Test utilities
(define (parse-test-input input)
  (let* ([input-port (open-input-string input)])
    (let-values ([(ast success-count fail-count) (parse-llm-md input-port)])
      ast)))

;; Test cases for URL escaping in code blocks
(define escaped-text-url-tests
  (test-suite "Escaped Text URL Tests"

    (test-case "URL in agent message code block should be treated as literal text"
      (let* ([input "### Assistant >>> User\n```\nhttps://example.com/path?param=value\n```"]
             [parsed (parse-test-input input)]
             [messages (llm-md-file-messages parsed)])

        (check-equal? (length messages) 1)

        (let* ([agent-msg (car messages)]
               [content (agent-message-content agent-msg)])

          ;; Debug output
          (printf "Content items: ~s\n" content)
          (printf "Item types: ~s\n"
                  (map (lambda (x)
                         (if (struct? x)
                             (struct->vector x)
                             x))
                       content))

          ;; Find the escaped text item
          (define escaped-item (findf escaped-text? content))

          ;; URL should be preserved as literal text
          (check-equal? (escaped-text-text escaped-item)
                        "\nhttps://example.com/path?param=value\n"))))

    (test-case "Markdown link syntax in agent code block should be literal"
      (let* ([input "### Assistant >>> User\n```\n[link text](https://example.com)\n@variable\n```"]
             [parsed (parse-test-input input)]
             [messages (llm-md-file-messages parsed)])

        (let* ([agent-msg (car messages)]
               [content (agent-message-content agent-msg)])

          (define escaped-item (findf escaped-text? content))

          ;; Markdown link syntax should be preserved literally
          (check-equal? (escaped-text-text escaped-item)
                        "\n[link text](https://example.com)\n@variable\n"))))))

;; Run the tests
(run-tests escaped-text-url-tests)
