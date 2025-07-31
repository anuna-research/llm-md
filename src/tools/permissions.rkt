#lang racket

;; Tools Permission System
;; Implements security model for tool access control

(require racket/contract
         "../interpreter/environment.rkt"
         "../interpreter/types.rkt"
         "../logging.rkt")

(provide (contract-out [tool-effect? (-> any/c boolean?)]
                       [tool-category? (-> any/c boolean?)]
                       [check-tool-permissions
                        (-> string? string? string? list? environment? boolean?)]
                       [register-session-policy! (-> string? list? list? environment? void?)]
                       [get-tool-effects (-> string? list?)]
                       [set-tool-effects! (-> string? list? void?)]
                       [permission-denied-error (-> string? string? string? list? exn:fail?)]
                       [requires-confirmation? (-> string? string? boolean?)]
                       [mark-tool-safe-mode-compatible! (-> string? boolean? void?)]
                       [is-safe-mode-compatible? (-> string? boolean?)]))

;; Tool effects - what a tool can potentially do (per specification)
(define TOOL-EFFECTS
  '(read-fs write-fs delete-fs exec-shell net-in net-out env-read env-write process-spawn))

;; Tool categories for organizational purposes (per specification)
(define TOOL-CATEGORIES '(file-system network process security development diagnostics deployment))

;; Global registry of tool effects and metadata
(define tool-effects-registry (make-hash))
(define tool-metadata-registry (make-hash))

;; Check if a value is a valid tool effect
(define (tool-effect? effect)
  (and (symbol? effect) (if (member effect TOOL-EFFECTS) #t #f)))

;; Check if a value is a valid tool category
(define (tool-category? category)
  (and (symbol? category) (if (member category TOOL-CATEGORIES) #t #f)))

;; Register effects for a tool
(define (set-tool-effects! tool-name effects)
  (define valid-effects (filter tool-effect? effects))
  (when (not (= (length valid-effects) (length effects)))
    (log-warning "Some invalid effects filtered for tool ~a: ~a"
                 tool-name
                 (filter (lambda (e) (not (tool-effect? e))) effects)))
  (hash-set! tool-effects-registry tool-name valid-effects))

;; Get effects for a tool
(define (get-tool-effects tool-name)
  (hash-ref tool-effects-registry tool-name '()))

;; Mark a tool as safe-mode compatible
(define (mark-tool-safe-mode-compatible! tool-name compatible?)
  (hash-set! tool-metadata-registry (string->symbol (format "~a:safe-mode" tool-name)) compatible?))

;; Check if tool is safe-mode compatible
(define (is-safe-mode-compatible? tool-name)
  (hash-ref tool-metadata-registry (string->symbol (format "~a:safe-mode" tool-name)) #f))

;; Check if tool requires confirmation
(define (requires-confirmation? tool-name operation)
  (hash-ref tool-metadata-registry
            (string->symbol (format "~a:~a:confirmation" tool-name operation))
            #f))

;; Create permission denied error
(define (permission-denied-error agent-id tool-name operation required-effects)
  (exn:fail (format "Permission denied: Agent ~a cannot use tool ~a:~a (requires effects: ~a)"
                    agent-id
                    tool-name
                    operation
                    required-effects)
            (current-continuation-marks)))

;; Register session-level permission policy
(define (register-session-policy! policy-name allowed-effects denied-effects env)
  (define current-policies (lookup-variable/default "session-policies" env (hash)))
  (define new-policy (hash 'allowed allowed-effects 'denied denied-effects))
  (define updated-policies (hash-set current-policies policy-name new-policy))
  (set-variable! "session-policies" updated-policies env))

;; Main permission checking function
(define (check-tool-permissions agent-id tool-name operation required-effects env)
  ;; 1. Check if in safe mode and tool is compatible
  (define safe-mode? (lookup-variable/default "safe-mode" env #f))
  (when (and safe-mode? (not (is-safe-mode-compatible? tool-name)))
    (raise (permission-denied-error agent-id tool-name operation '(safe-mode-incompatible))))

  ;; 2. Check session-level policies
  (define session-policies (lookup-variable/default "session-policies" env (hash)))
  (define active-policy (hash-ref session-policies "default" #f))

  (when active-policy
    (define allowed (hash-ref active-policy 'allowed '()))
    (define denied (hash-ref active-policy 'denied '()))

    ;; Check if any required effect is explicitly denied
    (define denied-effects (filter (lambda (effect) (member effect denied)) required-effects))
    (when (not (null? denied-effects))
      (raise (permission-denied-error agent-id tool-name operation denied-effects)))

    ;; If allowed list is specified, check if all required effects are allowed
    (when (and (not (null? allowed))
               (not (andmap (lambda (effect) (member effect allowed)) required-effects)))
      (raise (permission-denied-error agent-id tool-name operation required-effects))))

  ;; 3. Check agent-specific contracts
  (define agent-contracts (lookup-variable/default "agent-contracts" env (hash)))
  (define agent-contract (hash-ref agent-contracts agent-id #f))

  (when agent-contract
    (define allowed-tools (hash-ref agent-contract 'tools '()))
    (define tool-key (format "~a:~a" tool-name operation))

    (unless (or (member "*" allowed-tools) ; Wildcard access
                (member tool-name allowed-tools) ; Tool access
                (member tool-key allowed-tools)) ; Operation-specific access
      (raise (permission-denied-error agent-id tool-name operation required-effects)))

    ;; Check effect-level permissions in agent contract
    (define allowed-effects (hash-ref agent-contract 'effects '()))
    (when (and (not (null? allowed-effects))
               (not (andmap (lambda (effect) (member effect allowed-effects)) required-effects)))
      (raise (permission-denied-error agent-id tool-name operation required-effects))))

  ;; 4. All checks passed
  (log-debug "Permission granted: Agent ~a can use ~a:~a with effects ~a"
             agent-id
             tool-name
             operation
             required-effects)
  #t)

(module+ test
  (require rackunit)

  (test-case "tool-effect? validates effects"
    (check-true (tool-effect? 'read-fs))
    (check-true (tool-effect? 'net-out))
    (check-false (tool-effect? 'invalid-effect))
    (check-false (tool-effect? "read-fs")))

  (test-case "tool-category? validates categories"
    (check-true (tool-category? 'file-system))
    (check-true (tool-category? 'network))
    (check-false (tool-category? 'invalid-category)))

  (test-case "tool effects registration"
    (set-tool-effects! "test-tool" '(read-fs write-fs))
    (check-equal? (get-tool-effects "test-tool") '(read-fs write-fs))

    ;; Invalid effects should be filtered
    (set-tool-effects! "test-tool2" '(read-fs invalid-effect write-fs))
    (check-equal? (get-tool-effects "test-tool2") '(read-fs write-fs)))

  (test-case "safe mode compatibility"
    (mark-tool-safe-mode-compatible! "safe-tool" #t)
    (check-true (is-safe-mode-compatible? "safe-tool"))

    (mark-tool-safe-mode-compatible! "unsafe-tool" #f)
    (check-false (is-safe-mode-compatible? "unsafe-tool")))

  (test-case "permission checking with safe mode"
    (define test-env (make-environment))
    (set-variable! "safe-mode" #t test-env)

    ;; Safe tool should pass
    (mark-tool-safe-mode-compatible! "safe-tool" #t)
    (check-true (check-tool-permissions "agent1" "safe-tool" "read" '(read-fs) test-env))

    ;; Unsafe tool should fail
    (mark-tool-safe-mode-compatible! "unsafe-tool" #f)
    (check-exn exn:fail?
               (lambda ()
                 (check-tool-permissions "agent1" "unsafe-tool" "write" '(write-fs) test-env))))

  (test-case "session policy enforcement"
    (define test-env (make-environment))
    (register-session-policy! "default" '(read-fs) '(delete-fs) test-env)

    ;; Allowed effect should pass
    (check-true (check-tool-permissions "agent1" "tool1" "read" '(read-fs) test-env))

    ;; Denied effect should fail
    (check-exn exn:fail?
               (lambda () (check-tool-permissions "agent1" "tool1" "delete" '(delete-fs) test-env))))

  (test-case "agent contract enforcement"
    (define test-env (make-environment))
    (define contracts (hash "agent1" (hash 'tools '("allowed-tool") 'effects '(read-fs write-fs))))
    (set-variable! "agent-contracts" contracts test-env)

    ;; Allowed tool should pass
    (check-true (check-tool-permissions "agent1" "allowed-tool" "read" '(read-fs) test-env))

    ;; Disallowed tool should fail
    (check-exn exn:fail?
               (lambda ()
                 (check-tool-permissions "agent1" "forbidden-tool" "read" '(read-fs) test-env)))

    ;; Disallowed effect should fail
    (check-exn exn:fail?
               (lambda ()
                 (check-tool-permissions "agent1" "allowed-tool" "net" '(net-out) test-env)))))
