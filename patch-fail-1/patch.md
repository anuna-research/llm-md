#### -- Begin Patch --
##### Update: ./src/interpreter/agent-chain.rkt
```diff
 ;; ---------------------------------------------------------------------------
 ;; resolve-llm-md-source
 ;; ---------------------------------------------------------------------------
 ;; Read a file/URL that contains an LLM-MD document, evaluate it (so that it
 ;; can in turn register models, providers, …) and return an agent-config hash.
 ;;
 ;; NOTE:  Requires 'parse-llm-md'  'evaluate-llm-md'  'fetch-url-content'
 ;;        'resolve-file-path'  'make-environment'  and the env helpers that
 ;;        already exist in the project.
 ;; ---------------------------------------------------------------------------
 (define (resolve-llm-md-source source-string ; file path or URL
                                parent-env ; environment we came from
                                is-url? ; #t => URL  #f => file
                                depth
                                [input-str #f]) ; text provided to @input
   (log-debug "Resolving LLM-MD source (~a) «~a» depth=~a"
              (if is-url? "URL" "file")
              source-string
              depth)

   ;; -- 1 --------------------------------------------------------------------
   ;; fetch the raw text ------------------------------------------------------
   (define content
     (cond
       [is-url? (fetch-url-content source-string)]
       [else
        (define p (resolve-file-path source-string))
        (and p (file-exists? p) (with-input-from-file p port->string))]))

   (unless content
     (log-error "Could not read agent source: ~a" source-string)
     #f)

   ;; -- 2 --------------------------------------------------------------------
   ;; parse it ----------------------------------------------------------------
   (define-values (ast _start _end)
     (with-handlers ([exn:fail? (λ (e)
                                  (log-error "Failed to parse agent source «~a»: ~a"
                                             source-string
                                             (exn-message e))
                                  #f)])
       (with-input-from-string content (λ () (parse-llm-md (current-input-port))))))

-  ;; -- 3 --------------------------------------------------------------------
-  ;; evaluate it in a fresh child-environment --------------------------------
-  (define sub-env (make-environment #f))
-  (when input-str
-    (define-variable! "input" input-str sub-env))
-
-  (define-values (conv _populated)
-    (evaluate-llm-md ast sub-env #:input-content input-str)) ; keep conversation
-
-  ;; -- 4 --------------------------------------------------------------------
-  ;; extract data we need ----------------------------------------------------
-  (define provider-str
-    (lookup-variable/default "llm-provider"
-                             sub-env
-                             (lookup-variable/default "llm-provider" parent-env "anthropic")))
-  (define provider
-    (if (symbol? provider-str)
-        provider-str
-        (string->symbol provider-str)))
-
-  (define model-urn (lookup-variable "llm-model" sub-env))
-  (define model-id
-    (cond
-      [(and model-urn (regexp-match #rx"^urn:llm:[^:]+:(.*)$" model-urn))
-       =>
-       (λ (m) (second m))]
-      [else model-urn]))
-
-  (define base-system-msg
-    (lookup-variable/default
-     "system"
-     sub-env
-     (lookup-variable/default "system" sub-env "You are a helpful assistant.")))
-
-  ;; Extract TOML data from the sub-environment's context
-  (define sub-toml-data
-    (let ([contexts (filter context-message? (llm-md-file-messages ast))])
-      (if (and contexts (pair? contexts))
-          (context-message-toml-data (first contexts))
-          (make-hash))))
-
-  ;; Apply patch mode if enabled in agent's context or parent environment
-  (define system-msg (apply-patch-mode-if-enabled base-system-msg sub-toml-data parent-env))
-
-  (define params (lookup-variable/default "parameters" sub-env (make-hash)))
-
-  (unless model-id
-    (log-error "Agent source «~a» does not define a model." source-string)
-    #f)
-
-  ;; -- 5 --------------------------------------------------------------------
-  ;; build configuration hash -------------------------------------------------
-  (hash 'provider provider 'model model-id 'system system-msg 'parameters params 'conversation conv))
+  ;; -- 3 --------------------------------------------------------------------
+  ;; Check if this LLM-MD file contains executable agent chains ---------------
+  (define agent-messages (filter agent-message? (llm-md-file-messages ast)))
+  
+  (if (not (null? agent-messages))
+      ;; This file contains executable agent chains - return nested chain config
+      (begin
+        (log-debug "LLM-MD file contains ~a executable agent message(s), treating as nested chain" 
+                   (length agent-messages))
+        (hash 'nested-chain-file ast
+              'source source-string
+              'input input-str))
+      
+      ;; This file only contains configuration - evaluate and extract config
+      (begin
+        (log-debug "LLM-MD file contains only configuration, evaluating for agent config")
+        ;; -- 3a ---------------------------------------------------------------
+        ;; evaluate it in a fresh child-environment -------------------------
+        (define sub-env (make-environment parent-env)) ; Inherit from parent
+        (when input-str
+          (define-variable! "input" input-str sub-env))
+
+        (define-values (conv _populated)
+          (evaluate-llm-md ast sub-env #:input-content input-str)) ; keep conversation
+
+        ;; -- 4 --------------------------------------------------------------------
+        ;; extract data we need ----------------------------------------------------
+        (define provider-str
+          (lookup-variable/default "llm-provider"
+                                   _populated
+                                   (lookup-variable/default "llm-provider" parent-env "anthropic")))
+        (define provider
+          (if (symbol? provider-str)
+              provider-str
+              (string->symbol provider-str)))
+
+        (define model-urn (lookup-variable "llm-model" _populated))
+        (define model-id
+          (cond
+            [(and model-urn (regexp-match #rx"^urn:llm:[^:]+:(.*)$" model-urn))
+             =>
+             (λ (m) (second m))]
+            [else model-urn]))
+
+        (define base-system-msg
+          (lookup-variable/default
+           "system"
+           _populated
+           (lookup-variable/default "system" _populated "You are a helpful assistant.")))
+
+        ;; Extract TOML data from the sub-environment's context
+        (define sub-toml-data
+          (let ([contexts (filter context-message? (llm-md-file-messages ast))])
+            (if (and contexts (pair? contexts))
+                (context-message-toml-data (first contexts))
+                (make-hash))))
+
+        ;; Apply patch mode if enabled in agent's context or parent environment
+        (define system-msg (apply-patch-mode-if-enabled base-system-msg sub-toml-data parent-env))
+
+        (define params (lookup-variable/default "parameters" _populated (make-hash)))
+
+        (unless model-id
+          (log-error "Agent source «~a» does not define a model." source-string)
+          #f)
+
+        ;; -- 5 --------------------------------------------------------------------
+        ;; build configuration hash -------------------------------------------------
+        (hash 'provider provider 'model model-id 'system system-msg 'parameters params 'conversation conv))))
```
#### -- End Patch --
