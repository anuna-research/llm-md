#lang racket

(require racket/string
         racket/list
         racket/port
         racket/system
         net/url
         net/http-client
         json
         net/mime-type
         net/base64
         racket/path
         html-parsing
         sxml)

(define (message-claude conversation-file)
  (define api-key (getenv "ANTHROPIC_API_KEY"))
  (define conversation-dir (path-only conversation-file))
  (define current-dir (current-directory))

  (unless api-key
    (error "ANTHROPIC_API_KEY environment variable is not set"))

  (define (fetch-url-content url-string)
    (let* ([url (string->url url-string)]
           [port (get-pure-port url)]
           [html (port->string port)])
      (close-input-port port)
      (let* ([sxml (html->xexp html)]
             [text
              (string-join
               ((sxpath
                 "//body//text()[not(ancestor::script) and not(ancestor::style) and normalize-space(.) != '']")
                sxml)
               " ")])
        text)))

  (define (invoke-command command)
    (with-output-to-string (lambda () (system command))))

  (define (resolve-image-path file-path)
    (if (relative-path? file-path)
        (simplify-path (build-path conversation-dir file-path))
        file-path))

  (define (resolve-file-path file-path)
    (if (relative-path? file-path)
        (simplify-path (build-path current-dir file-path))
        file-path))

  (define (read-file-content value)
    (if (file-exists? value)
        (with-input-from-file value (lambda () (port->string)))
        value))

  (define (replace-variables text context-map)
    (regexp-replace* #rx"{{(.*?)}}"
                     text
                     (lambda (whole-match match)
                       (cond
                         [(string-prefix? match "<<< ")
                          (let ([command (string-trim (substring match 3))])
                            (invoke-command command))]
                         [else
                          (let ([value (hash-ref context-map match (lambda () match))])
                            (read-file-content value))]))))

  (define (parse-context-section lines)
    (let loop ([lines lines]
               [context-map (hash)]
               [system-message #f])
      (if (or (null? lines) (regexp-match? #rx"^(user|ai)>>>" (car lines)))
          (values context-map system-message)
          (let ([parts (string-split (car lines) ":")])
            (if (= (length parts) 2)
                (let ([key (string-trim (car parts))]
                      [value (string-trim (cadr parts))])
                  (if (string=? key "system")
                      (loop (cdr lines) context-map value)
                      (loop (cdr lines) (hash-set context-map key value) system-message)))
                (loop (cdr lines) context-map system-message))))))

  (define (read-image-file file-path)
    (define full-path (resolve-image-path file-path))
    (define mime-type (bytes->string/utf-8 (path-mime-type full-path)))
    (define base64-data
      (bytes->string/utf-8 (base64-encode (file->bytes full-path) #""))) ; Use empty separator
    (hash 'type "image" 'source (hash 'type "base64" 'media_type mime-type 'data base64-data)))

  (define (string-contains-at? str substr start)
    (and (<= (+ start (string-length substr)) (string-length str))
         (string=? substr (substring str start (+ start (string-length substr))))))

  (define (find-substring-position str substr)
    (let loop ([i 0])
      (cond
        [(> (+ i (string-length substr)) (string-length str)) #f]
        [(string-contains-at? str substr i) i]
        [else (loop (add1 i))])))

  (define (process-content content context-map)
    (define image-regex #rx"!\\[(.*?)\\]\\((.*?)\\s?(?:\"(.*?)\")?\\)")
    (define link-regex #rx"\\[(.*?)\\]\\((.*?)\\s?(?:\"(.*?)\")?\\)")
    (printf "Processing content: ~a\n" content)
    (let loop ([remaining (replace-variables content context-map)]
               [result '()])
      (cond
        [(string=? remaining "") (reverse result)]
        [(regexp-match image-regex remaining)
         =>
         (lambda (matches)
           (printf "Found image match: ~a\n" matches)
           (define whole-match (car matches))
           (define alt-text (cadr matches))
           (define image-path (caddr matches))
           (define title (and (= (length matches) 4) (cadddr matches)))
           (define match-index (find-substring-position remaining whole-match))
           (define before (substring remaining 0 match-index))
           (define after (substring remaining (+ match-index (string-length whole-match))))
           (define resolved-path (resolve-image-path image-path))
           (printf "Resolved path: ~a\n" resolved-path)
           (define image-content (read-image-file resolved-path))
           (printf "Image content structure: ~a\n" (hash-keys image-content))
           (loop after
                 (list* image-content
                        (if (string=? before "")
                            result
                            (cons (hash 'type "text" 'text before) result)))))]
        [(regexp-match link-regex remaining)
         =>
         (lambda (matches)
           (printf "Found link match: ~a\n" matches)
           (define whole-match (car matches))
           (define link-text (cadr matches))
           (define url (caddr matches))
           (define title (and (= (length matches) 4) (cadddr matches)))
           (define match-index (find-substring-position remaining whole-match))
           (define before (substring remaining 0 match-index))
           (define after (substring remaining (+ match-index (string-length whole-match))))
           (define url-content
             (with-handlers ([exn:fail? (lambda (exn)
                                          (format "Error fetching content: ~a" (exn-message exn)))])
               (fetch-url-content url)))
           (loop after
                 (list* (hash 'type "text" 'text (format "~a (~a)" link-text url-content))
                        (if (string=? before "")
                            result
                            (cons (hash 'type "text" 'text before) result)))))]
        [else (reverse (cons (hash 'type "text" 'text remaining) result))])))

  (define (read-conversation file)
    (define (skip-until-message lines)
      (if (or (null? lines) (regexp-match? #rx"^(user|ai)>>>" (car lines)))
          lines
          (skip-until-message (cdr lines))))

    (with-input-from-file
     file
     (lambda ()
       (let* ([all-lines (port->lines (current-input-port))]
              [context-start (index-of all-lines "context>>>")]
              [context-section (if context-start
                                   (drop all-lines (add1 context-start))
                                   '())]
              [context-map (hash)]
              [system-message #f])
         (when (not (null? context-section))
           (set!-values (context-map system-message) (parse-context-section context-section)))
         (let loop ([lines (if context-start
                               (skip-until-message context-section)
                               all-lines)]
                    [messages '()]
                    [current-role #f]
                    [current-content ""])
           (cond
             [(null? lines)
              (values (reverse (if (and current-role (not (string=? current-content "")))
                                   (cons (list current-role
                                               (process-content (string-trim current-content)
                                                                context-map))
                                         messages)
                                   messages))
                      system-message)]
             [(regexp-match #rx"^(user|ai)>>>" (car lines))
              =>
              (lambda (m)
                (define new-role (if (string=? (cadr m) "ai") "assistant" "user"))
                (loop (cdr lines)
                      (if (and current-role (not (string=? current-content "")))
                          (cons (list current-role
                                      (process-content (string-trim current-content) context-map))
                                messages)
                          messages)
                      new-role
                      ""))]
             [else
              (loop (cdr lines)
                    messages
                    current-role
                    (if current-role
                        (string-append current-content "\n" (car lines))
                        current-content))]))))))

  (define (format-messages conversation)
    (map (lambda (msg)
           (hash 'role
                 (car msg)
                 'content
                 (map (lambda (content-item)
                        (cond
                          [(and (hash? content-item)
                                (equal? (hash-ref content-item 'type #f) "image"))
                           content-item]
                          [(and (hash? content-item) (equal? (hash-ref content-item 'type #f) "text"))
                           content-item]
                          [else (hash 'type "text" 'text (format "~a" content-item))]))
                      (cadr msg))))
         conversation))

  (define (send-request messages system-message)
    (define request-payload
      (jsexpr->string (hash 'model
                            "claude-3-5-sonnet-20241022"
                            'max_tokens
                            8192
                            'system
                            system-message
                            'messages
                            messages)))

    (printf "Request payload:\n~a\n" request-payload)

    (define-values (status headers in)
      (http-sendrecv "api.anthropic.com"
                     "/v1/messages"
                     #:ssl? #t
                     #:method "POST"
                     #:headers (list "Content-Type: application/json"
                                     (format "x-api-key: ~a" api-key)
                                     "anthropic-version: 2023-06-01")
                     #:data request-payload))

    (define response-body (port->string in))
    (printf "Response body:\n~a\n" response-body)

    (if (equal? (bytes->string/utf-8 status) "HTTP/1.1 200 OK")
        (let* ([response (string->jsexpr response-body)]
               [content (hash-ref (car (hash-ref response 'content)) 'text)])
          content)
        (error "API request failed with status:"
               (bytes->string/utf-8 status)
               "\nResponse body:"
               response-body)))

  (define-values (conversation system-message) (read-conversation conversation-file))

  (if (null? conversation)
      (printf "Error: The conversation file is empty or doesn't contain any valid messages.\n")
      (let* ([messages (format-messages conversation)]
             [response (send-request messages (or system-message ""))])
        (with-output-to-file conversation-file
                             #:exists 'append
                             (lambda () (printf "\n\nai>>>\n~a\n\nuser>>>\n" response)))
        (printf "Response appended to ~a\n" conversation-file))))

(module+ main
  (command-line
   #:program "message-claude"
   #:once-each [("-i" "--input") file-path "Path to the conversation file" (message-claude file-path)]
   #:args ()
   (void)))
