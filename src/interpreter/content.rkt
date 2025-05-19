#lang racket

(require racket/contract
         racket/match
         racket/future
         net/url
         "../logging.rkt"
         "types.rkt"
         "environment.rkt"
         "context.rkt"
         "evaluation.rkt"
         "utils.rkt"
         "agents.rkt"
         "../parser/parser.rkt"
         "../parser/ast.rkt"
         "../llms/api.rkt"
         "../llms/custom-providers.rkt"
         "../llms/providers.rkt"
         "../llms/types.rkt"
         "../llms/utils.rkt")

(provide (contract-out [process-llm-md
                        (->* (path-string?)
                             ((or/c #f path-string?) boolean?
                                                     symbol?
                                                     (or/c #f string?)
                                                     #:splice-content (or/c #f string?)
                                                     #:last-messages
                                                     (or/c #f exact-nonnegative-integer?))
                             void?)]
                       [process-llm-md-ast
                        (->* (llm-md-file?)
                             (symbol? (or/c #f string?)
                                      #:splice-content (or/c #f string?)
                                      #:last-messages (or/c #f exact-nonnegative-integer?))
                             conversation?)]
                       [find-provider-id (-> provider-config? symbol?)]
                       [format-assistant-response (-> conversation? string?)]
                       [process-agent-chain (-> agent-chain? string? execution-context? list?)]
                       [process-llm-md-file (-> path-string? string? string?)]
                       [process-llm-md-url (-> url? string? string?)]))

;; Helper function to safely get a value from a hash with either string or symbol keys
(define (get-hash-value hash key default)
  (cond
    [(not hash) default]
    [(hash-has-key? hash key) (hash-ref hash key)]
    [(and (string? key) (hash-has-key? hash (string->symbol key)))
     (hash-ref hash (string->symbol key))]
    [(and (symbol? key) (hash-has-key? hash (symbol->string key)))
     (hash-ref hash (symbol->string key))]
    [else default]))

;; @function combine-results
;; @description Combines results from multiple agents
;; @param results List of results to combine
;; @return Combined results
(define (combine-results results)
  (cond
    [(null? results) '()]
    [(= (length results) 1) (car results)]
    ;; Simple concatenation for now
    ;; In a real implementation, this might depend on the agent types
    [else results]))

;; @function format-assistant-response
;; @description Formats assistant messages from a conversation for appending to files.
;; @param conv [conversation?] The conversation containing messages
;; @return [string?] Formatted assistant messages in LLM-MD format
(define/contract (format-assistant-response conv)
  (-> conversation? string?)
  (string-join (for/list ([msg (conversation-messages conv)]
                          #:when (equal? (hash-ref msg 'role) "assistant"))
                 ;; Handle content which might be a list with images
                 (define content (hash-ref msg 'content))
                 (define formatted-content (format-mixed-content content))
                 (format "\n\n### Assistant >>>\n\n~a\n\n### user >>>\n\n" formatted-content))
               ""))

;; @function format--output-file-response
;; @description Formats assistant messages from a conversation for appending to files.
;; @param conv [conversation?] The conversation containing messages
;; @return [string?] Formatted assistant messages in LLM-MD format
(define/contract (format-output-file-response conv)
  (-> conversation? string?)
  (string-join (for/list ([msg (conversation-messages conv)]
                          #:when (equal? (hash-ref msg 'role) "assistant"))
                 ;; Handle content which might be a list with images
                 (define content (hash-ref msg 'content))
                 (define formatted-content (format-mixed-content content))
                 (format "~a" formatted-content))
               ""))

;; @function process-llm-md-ast
;; @description Processes an LLM-MD AST, resolving agents and executing messages
;; @param ast The parsed LLM-MD AST
;; @param provider The LLM provider symbol
;; @param model The LLM model name (or #f for default)
;; @param splice-content The content to splice into the input (or #f for none)
;; @param last-messages The number of last messages to process (or #f for all)
;; @return The resulting conversation
;; @throws exn:fail? If an error occurs during processing
(define/contract (process-llm-md-ast ast
                                     [provider 'anthropic]
                                     [model #f]
                                     #:splice-content [splice-content #f]
                                     #:last-messages [last-messages #f])
  (->* (llm-md-file?)
       (symbol? (or/c #f string?)
                #:splice-content (or/c #f string?)
                #:last-messages (or/c #f exact-nonnegative-integer?))
       conversation?)
  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Error in process-llm-md-ast: ~a" (exn-message e))
                               (raise e))])

    (log-info "Processing AST")

    (define env (make-environment))

    ;; Set the splice content if provided
    (when splice-content
      (set-variable! "input" splice-content env))

    (log-debug "evaluating process-llm-md-ast")
    (define conv (evaluate-llm-md ast env #:input-content splice-content))
    (log-info "evaluated conv ~a" conv)

    ;; Get the last messages based on the specified count
    (define messages
      (if last-messages
          (take-right (conversation-messages conv) last-messages)
          (conversation-messages conv)))

    (define last-message
      (if (null? messages)
          ""
          (car (take-right messages 1))))
    (log-debug "last-message ~a" last-message)

    (cond
      [(= (string-length last-message) 0)
       (log-info "No messages to process")
       conv]

      [else
       (match last-message
         [(hash-table ['role "user"] ['content msg-content])
          (define agent-msg (find-agent-message ast))
          (when agent-msg
            (with-handlers ([exn:fail? (λ (e)
                                         (log-error "Error processing agent chain: ~a"
                                                    (exn-message e))
                                         (raise e))])
              (define agent-chain (agent-message-agent-chain agent-msg))
              (define response
                (process-agent-chain agent-chain msg-content (make-execution-context "global" #f)))

              ;; Create a new conversation with the response appended
              (make-conversation (append (conversation-messages conv)
                                         (list (hash 'role "assistant" 'content response)))
                                 (conversation-system-message conv))))]

         [_
          (log-warning "Last message not from user, skipping processing")
          conv])])))

;; @function find-agent-message
;; @description Finds the first agent message in the AST
;; @param ast The parsed LLM-MD AST
;; @return The first agent message, or #f if none found
(define (find-agent-message ast)
  (match ast
    [(llm-md-file messages)
     (for/first ([msg messages]
                 #:when (agent-message? msg))
       msg)]
    [_ #f]))

;; @function process-llm-md
;; @description Process an LLM-MD file by parsing, evaluating, and optionally saving the results.
;; @param file-path [path-string?] Path to the input LLM-MD file
;; @param output-path [(or/c #f path-string?)] Optional path for JSON output file
;; @param append-to-input? [boolean?] Whether to append assistant response to input file
;; @param provider [symbol?] LLM provider to use (default: 'anthropic)
;; @param model [(or/c #f string?)] Model to use (defaults to provider's default)
;; @param splice-content [(or/c #f string?)] Content to splice into {{@input}} tags
;; @param last-messages [(or/c #f exact-nonnegative-integer?)] Number of last messages to process
;; @return [void?]
(define/contract (process-llm-md file-path
                                 [output-path #f]
                                 [append-to-input? #t]
                                 [provider 'anthropic]
                                 [model #f]
                                 #:splice-content [splice-content #f]
                                 #:last-messages [last-messages #f])
  (->* (path-string?)
       ((or/c #f path-string?) boolean?
                               symbol?
                               (or/c #f string?)
                               #:splice-content (or/c #f string?)
                               #:last-messages (or/c #f exact-nonnegative-integer?))
       void?)

  (unless (file-exists? file-path)
    (raise-user-error 'process-llm-md "File does not exist: ~a" file-path))

  (log-info "Processing file: ~a" file-path)
  (log-info "Using provider: ~a~a"
            provider
            (if model
                (format ", model: ~a" model)
                ""))

  (when last-messages
    (log-info "Processing only the last ~a messages" last-messages))

  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Error processing file: ~a\n" (exn-message e))
                               (raise e))])
    (with-input-from-file
     file-path
     (λ ()
       (let-values ([(ast start-pos end-pos) (parse-llm-md (current-input-port))])
         ;; Create environment and evaluate the AST
         (when splice-content
           (log-debug "Setting input variable for {{@input}} replacement: ~a\n" splice-content))

         ;; Use process-llm-md-ast to get the updated conversation
         (define updated-conv
           (process-llm-md-ast ast
                               provider
                               model
                               #:splice-content splice-content
                               #:last-messages last-messages))

         (log-info "Updated conversation ~a" updated-conv)

         ;; Save to specified output file
         (when output-path
           (if (equal? output-path "-")
               ;; If output path is "-", pipe to STDOUT
               (displayln (format-output-file-response updated-conv))
               ;; Otherwise, save to file as usual
               (begin
                 (log-info "Saving response to: ~a" output-path)
                 (with-output-to-file output-path
                                      #:exists 'replace
                                      (λ ()
                                        (displayln (format-output-file-response updated-conv)))))))

         ;; Append to input file by default unless disabled
         (when (and append-to-input? (not output-path))
           (log-info "Appending assistant response to: ~a" file-path)
           (with-output-to-file file-path
                                #:exists 'append
                                (λ () (display (format-assistant-response updated-conv)))))))))
  (void))

;; @function find-provider-id
;; @description Finds the provider identifier for a given provider configuration
;; @param config The provider configuration
;; @return The provider identifier symbol
;; @throws exn:fail? If the provider configuration is not found
(define (find-provider-id config)
  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Error in find-provider-id: ~a" (exn-message e))
                               (raise e))])
    (let ([entry (or (findf (lambda (entry) (equal? (cdr entry) config))
                            (hash->list provider-configs))
                     (findf (lambda (entry) (equal? (cdr entry) config))
                            (hash->list custom-provider-configs)))])
      (if entry
          (car entry)
          (error 'find-provider-id "Provider configuration not found for ~a" config)))))

;; @function{process-agent-chain}
;; @param{chain} An agent-chain struct
;; @param{message-content} The message content to process
;; @param{context} The current execution context
;; @returns{list?} The results of processing the agent chain
(define (process-agent-chain chain message-content context)
  (when (or (not (string? message-content)) (= 0 (string-length message-content)))
    (error 'process-agent-chain "Message content cannot be empty"))

  (match chain
    [(agent-chain elements)
     (log-debug "Processing agent chain with ~a elements" (length elements))

     (for/list ([element elements])
       (match element
         [(agent-element agent op label)
          (define agent-id (resolve-agent agent context))
          (log-debug "Resolved agent: ~a" agent-id)

          (when op
            (log-debug "Processing operation: ~a" op)
            (touch-agent-state! (get-agent-state agent-id))
            (add-to-agent-history! agent-id (list 'operation (interpret-operation op context))))

          (cond
            [(equal? (interpret-operation op context) 'sequential)
             ;; Sequential processing
             (log-debug "Starting sequential processing for agent: ~a" agent-id)
             (define config (agent-id->config agent-id context))
             (log-debug "Agent configuration: ~a" config)

             (define result
               (cond
                 [(provider-config? config)
                  (log-debug "Sending prompt to provider: ~a" (find-provider-id config))
                  (send-prompt (find-provider-id config) message-content)]
                 [(path-string? config)
                  (log-debug "Processing LLM-MD file: ~a" config)
                  (process-llm-md-file config message-content)]
                 [(url? config)
                  (log-debug "Processing LLM-MD URL: ~a" config)
                  (process-llm-md-url config message-content)]
                 [else
                  (log-error "Invalid agent configuration: ~a" config)
                  (error 'process-agent-chain "Invalid agent configuration")]))

             (log-debug "Sequential result for agent ~a: ~a" agent-id result)
             (add-to-agent-history! agent-id (list 'sequential-result result))
             result]

            [(equal? (interpret-operation op context) 'fan-out)
             ;; Fan out processing - send to target agents concurrently
             (log-debug "Starting fan-out processing for agent: ~a" agent-id)
             (define targets
               (filter (λ (e) (not (equal? (resolve-agent (agent-element-agent e) context) agent-id)))
                       (cdr elements)))
             (log-debug "Fan-out targets: ~a" targets)

             (define futures
               (for/list ([target targets])
                 (log-debug "Sending fan-out request to target: ~a" target)
                 (future (λ ()
                           (define target-id (resolve-agent (agent-element-agent target) context))
                           (define target-config (agent-id->config target-id context))
                           (cond
                             [(provider-config? target-config)
                              (send-prompt (find-provider-id target-config) message-content)]
                             [(path-string? target-config)
                              (process-llm-md-file target-config message-content)]
                             [(url? target-config)
                              (process-llm-md-url target-config message-content)])))))

             (define results (map touch futures))
             (log-debug "Fan-out results for agent ~a: ~a" agent-id results)
             (add-to-agent-history! agent-id (list 'fan-out-results results))
             results]

            [(equal? (interpret-operation op context) 'fan-in)
             ;; Fan in processing - combine results from source agents
             (log-debug "Starting fan-in processing for agent: ~a" agent-id)
             (define sources
               (filter (λ (e) (not (equal? (resolve-agent (agent-element-agent e) context) agent-id)))
                       (take elements (sub1 (length elements)))))
             (log-debug "Fan-in sources: ~a" sources)

             (define results
               (for/list ([source sources])
                 (first (agent-state-history
                         (get-agent-state (resolve-agent (agent-element-agent source) context))))))
             (log-debug "Fan-in source results: ~a" results)

             (define combined-result (combine-results results))
             (log-debug "Combined fan-in result: ~a" combined-result)
             (add-to-agent-history! agent-id (list 'fan-in-result combined-result))

             (define config (agent-id->config agent-id context))
             (log-debug "Fan-in agent configuration: ~a" config)
             (cond
               [(provider-config? config)
                (log-debug "Sending fan-in prompt to provider: ~a" (find-provider-id config))
                (send-prompt (find-provider-id config) combined-result)]
               [(path-string? config)
                (log-debug "Processing fan-in LLM-MD file: ~a" config)
                (process-llm-md-file config combined-result)]
               [(url? config)
                (log-debug "Processing fan-in LLM-MD URL: ~a" config)
                (process-llm-md-url config combined-result)])]

            [else
             (log-error "Unrecognized operation: ~a" op)
             (error 'process-agent-chain "Unrecognized operation: ~a" op)])]))]))

;; @function process-llm-md-file
;; @description Processes an LLM-MD file from the file system
;; @param file-path Path to the LLM-MD file
;; @param message-content The message content to splice in
;; @return The response from processing the file
;; @throws exn:fail? If an error occurs during processing
(define (process-llm-md-file file-path message-content)
  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Error in process-llm-md-file: ~a" (exn-message e))
                               (raise e))])
    (define ast (file->ast file-path))
    (define env (make-environment))
    (set-variable! "input" message-content env)
    (define conv (evaluate-llm-md ast env))
    (define result (conversation->response conv))
    result))

;; @function process-llm-md-url
;; @description Processes an LLM-MD file from a URL
;; @param url URL to the LLM-MD file
;; @param message-content The message content to splice in
;; @return The response from processing the URL
;; @throws exn:fail? If an error occurs during processing or URL retrieval
(define (process-llm-md-url url message-content)
  (with-handlers ([exn:fail? (λ (e)
                               (log-error "Error in process-llm-md-url: ~a" (exn-message e))
                               (raise e))])
    (define content
      (with-handlers ([exn:fail? (λ (e)
                                   (log-error "Error retrieving URL content: ~a" (exn-message e))
                                   (raise e))])
        (port->string (get-pure-port (string->url url)))))
    (define ast (string->ast content))
    (define env (make-environment))
    (set-variable! "input" message-content env)
    (define conv (evaluate-llm-md ast env))
    (define result (conversation->response conv))
    result))
