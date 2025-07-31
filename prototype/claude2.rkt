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

;; @title Claude API Client
;; @author Racket Expert
;; @desc Communicates with Claude 3.7 Sonnet API and manages conversation files

;; @function message-claude
;; @param conversation-file [path-string?] Path to the conversation file
;; @return [void?] Appends Claude's response to the conversation file
;; @desc Sends conversation to Claude API and appends response
(define (message-claude conversation-file)
  (define api-key (getenv "ANTHROPIC_API_KEY"))
  (define conversation-dir (path-only conversation-file))
  (define current-dir (current-directory))

  (unless api-key
    (error "ANTHROPIC_API_KEY environment variable is not set"))

  ;; @function fetch-url-content
  ;; @param url-string [string?] URL to fetch content from
  ;; @return [string?] Text content extracted from the URL
  ;; @desc Fetches HTML content from URL and extracts readable text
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

  ;; @function invoke-command
  ;; @param command [string?] Shell command to execute
  ;; @return [string?] Output from the command execution
  ;; @desc Executes a shell command and returns its output
  (define (invoke-command command)
    (with-output-to-string (lambda () (system command))))

  ;; @function resolve-image-path
  ;; @param file-path [path-string?] Path to an image file
  ;; @return [path?] Absolute path to the image file
  ;; @desc Resolves relative image paths against the conversation directory
  (define (resolve-image-path file-path)
    (if (relative-path? file-path)
        (simplify-path (build-path conversation-dir file-path))
        file-path))

  ;; @function resolve-file-path
  ;; @param file-path [path-string?] Path to a file
  ;; @return [path?] Absolute path to the file
  ;; @desc Resolves relative file paths against the current directory
  (define (resolve-file-path file-path)
    (if (relative-path? file-path)
        (simplify-path (build-path current-dir file-path))
        file-path))

  ;; @function read-file-content
  ;; @param value [string?] File path or string content
  ;; @return [string?] File content or the original string
  ;; @desc Reads file content if value is a valid file path
  (define (read-file-content value)
    (if (file-exists? value)
        (with-input-from-file value (lambda () (port->string)))
        value))

  ;; @function replace-variables
  ;; @param text [string?] Text with variables to replace
  ;; @param context-map [hash?] Map of variable names to values
  ;; @return [string?] Text with variables replaced
  ;; @desc Replaces variables in text using context-map values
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

  ;; @function parse-context-section
  ;; @param lines [listof string?] Lines from the context section
  ;; @return [values hash? (or/c string? #f) (or/c exact-positive-integer? #f)] Context map, system message, and thinking budget
  ;; @desc Parses context section into a hash map and extracts system message and thinking budget
  (define (parse-context-section lines)
    (let loop ([lines lines]
               [context-map (hash)]
               [system-message #f]
               [thinking-budget #f])
      (if (or (null? lines) (regexp-match? #rx"^(user|ai)>>>" (car lines)))
          (values context-map system-message thinking-budget)
          (let ([parts (string-split (car lines) ":")])
            (if (= (length parts) 2)
                (let ([key (string-trim (car parts))]
                      [value (string-trim (cadr parts))])
                  (cond
                    [(string=? key "system") (loop (cdr lines) context-map value thinking-budget)]
                    [(string=? key "thinking")
                     ;; Parse thinking budget - must be a valid positive integer or false
                     (define budget
                       (with-handlers ([exn:fail? (lambda (_) #f)])
                         (let ([num (string->number value)])
                           (and num (exact-integer? num) (positive? num) num))))
                     (loop (cdr lines) context-map system-message budget)]
                    [else
                     (loop (cdr lines)
                           (hash-set context-map key value)
                           system-message
                           thinking-budget)]))
                (loop (cdr lines) context-map system-message thinking-budget))))))

  ;; @function read-image-file
  ;; @param file-path [path-string?] Path to image file
  ;; @return [hash?] Image content in Claude API format
  ;; @desc Reads image file and converts to base64 for Claude API
  (define (read-image-file file-path)
    (define full-path (resolve-image-path file-path))
    (define mime-type (bytes->string/utf-8 (path-mime-type full-path)))
    (define base64-data
      (bytes->string/utf-8 (base64-encode (file->bytes full-path) #""))) ; Use empty separator
    (hash 'type "image" 'source (hash 'type "base64" 'media_type mime-type 'data base64-data)))

  ;; @function string-contains-at?
  ;; @param str [string?] String to search in
  ;; @param substr [string?] Substring to search for
  ;; @param start [exact-nonnegative-integer?] Starting position
  ;; @return [boolean?] Whether substr is at position start in str
  ;; @desc Checks if a substring exists at a specific position in a string
  (define (string-contains-at? str substr start)
    (and (<= (+ start (string-length substr)) (string-length str))
         (string=? substr (substring str start (+ start (string-length substr))))))

  ;; @function find-substring-position
  ;; @param str [string?] String to search in
  ;; @param substr [string?] Substring to search for
  ;; @return [(or/c exact-nonnegative-integer? #f)] Position of substr or #f
  ;; @desc Finds the position of a substring in a string
  (define (find-substring-position str substr)
    (let loop ([i 0])
      (cond
        [(> (+ i (string-length substr)) (string-length str)) #f]
        [(string-contains-at? str substr i) i]
        [else (loop (add1 i))])))

  ;; @function process-content
  ;; @param content [string?] Raw content to process
  ;; @param context-map [hash?] Context variables
  ;; @return [listof hash?] Processed content items for Claude API
  ;; @desc Processes content including images and links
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

  ;; @function read-conversation
  ;; @param file [path-string?] Path to conversation file
  ;; @return [values (listof (list string? any/c)) (or/c string? #f) (or/c exact-positive-integer? #f)]
  ;; @desc Reads and parses conversation file, returns messages, system message, and thinking budget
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
              [system-message #f]
              [thinking-budget #f])
         (when (not (null? context-section))
           (set!-values (context-map system-message thinking-budget)
                        (parse-context-section context-section)))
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
                      system-message
                      thinking-budget)]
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

  ;; @function format-messages
  ;; @param conversation [listof (list string? any/c)] Parsed conversation
  ;; @return [listof hash?] Messages formatted for Claude API
  ;; @desc Formats conversation messages for Claude API request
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

  ;; @function extract-response-content
  ;; @param response [hash?] Parsed JSON response from Claude API
  ;; @return [string?] Formatted response text with thinking section if present
  ;; @desc Extracts and formats content from Claude API response
  (define (extract-response-content response)
    (define content-items (hash-ref response 'content))

    ;; Find thinking and text content items
    (define thinking-item
      (for/first ([item content-items]
                  #:when (equal? (hash-ref item 'type) "thinking"))
        item))

    (define text-items
      (for/list ([item content-items]
                 #:when (equal? (hash-ref item 'type) "text"))
        item))

    ;; Build the response string
    ;; Add thinking section if present
    (string-append (if thinking-item
                       (string-append "## Claude's Thinking Process\n\n```\n"
                                      (hash-ref thinking-item 'thinking)
                                      "\n```\n\n## Response\n\n")
                       "")
                   ;; Add all text items
                   (string-join (for/list ([text-item text-items])
                                  (hash-ref text-item 'text))
                                "\n\n")))

  ;; @function send-request
  ;; @param messages [listof hash?] Formatted messages
  ;; @param system-message [string?] System prompt
  ;; @param thinking-budget [(or/c exact-positive-integer? #f)] Optional thinking tokens
  ;; @return [string?] Claude's response
  ;; @desc Sends request to Claude API and returns response
  (define (send-request messages system-message thinking-budget)
    (define request-payload-hash
      (hash 'model "claude-3-7-sonnet-20250219" 'max_tokens 20000 'messages messages))

    ;; Add system message if provided
    (define with-system
      (if (and system-message (not (string=? system-message "")))
          (hash-set request-payload-hash 'system system-message)
          request-payload-hash))

    ;; Add thinking parameter if a budget is specified
    (define request-payload-with-thinking
      (if thinking-budget
          (hash-set with-system 'thinking (hash 'type "enabled" 'budget_tokens thinking-budget))
          with-system))

    (define request-payload (jsexpr->string request-payload-with-thinking))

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
        (let* ([response (string->jsexpr response-body)]) (extract-response-content response))
        (error "API request failed with status:"
               (bytes->string/utf-8 status)
               "\nResponse body:"
               response-body)))

  (define-values (conversation system-message thinking-budget) (read-conversation conversation-file))

  (if (null? conversation)
      (printf "Error: The conversation file is empty or doesn't contain any valid messages.\n")
      (let* ([messages (format-messages conversation)]
             [response (send-request messages (or system-message "") thinking-budget)])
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
