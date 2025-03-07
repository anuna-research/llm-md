#lang racket

;; @title Enhanced Provider Configuration
;; @description Bridges built-in and custom providers, applying model parameters

(require racket/contract
         "providers.rkt"
         "custom-providers.rkt"
         "types.rkt")

(provide
 (contract-out
  [get-enhanced-provider-config (->* ((or/c symbol? llm-urn?)) 
                                     ((or/c string? #f)) 
                                     provider-config?)]))

;; @function get-enhanced-provider-config
;; @description Gets a provider config with custom parameters applied if available
;; @param provider-or-urn Provider symbol or URN
;; @param model Optional model name
;; @return Enhanced provider config with custom parameters
(define (get-enhanced-provider-config provider-or-urn [model #f])
  ;; Get the provider symbol
  (define provider-sym
    (if (llm-urn? provider-or-urn)
        (llm-urn-provider provider-or-urn)
        provider-or-urn))
  
  ;; Get the effective model
  (define effective-model
    (if (llm-urn? provider-or-urn)
        (llm-urn-model provider-or-urn)
        model))
  
  ;; Try to get provider config from both built-in and custom sources
  (define base-config
    (cond
      [(hash-has-key? provider-configs provider-sym)
       (hash-ref provider-configs provider-sym)]
      [(and (hash? custom-provider-configs) 
            (hash-has-key? custom-provider-configs provider-sym))
       (hash-ref custom-provider-configs provider-sym)]
      [else (error 'get-enhanced-provider-config 
                   "Unknown provider: ~a" provider-sym)]))
  
  ;; If we have custom parameters for the model, enhance the formatter
  (if (and effective-model (get-model-parameters effective-model))
      (let ([original-formatter (provider-config-format-request-fn base-config)])
        (log-info "Enhancing formatter with custom parameters for model: ~a" 
                 effective-model)
        (struct-copy provider-config base-config
                     [format-request-fn
                      (lambda (messages system-message model-param)
                        (define base-request 
                          (original-formatter messages system-message model-param))
                        (define params (get-model-parameters effective-model))
                        
                        ;; If base-request is already a mutable hash, use it directly
                        (define enhanced-request 
                          (if (hash-eq? base-request)
                              base-request
                              ;; Otherwise create a new mutable hash with the base request
                              (let ([h (make-hash)])
                                (for ([(k v) (in-hash base-request)])
                                  (hash-set! h k v))
                                h)))
                        
                        ;; Add custom parameters
                        (when params
                          (log-info "Applying custom parameters: ~a" params)
                          (for ([(k v) (in-hash params)])
                            (hash-set! enhanced-request k v)))
                        
                        enhanced-request)]))
      
      ;; No custom parameters, return the original config
      base-config))
