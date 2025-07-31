--- a/src/interpreter/agent-chain.rkt
+++ b/src/interpreter/agent-chain.rkt
@@ -113,63 +113,67 @@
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
 
   ;; -- 3 --------------------------------------------------------------------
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
-     "system_message"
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
-  (hash 'provider
-        provider
-        'model
-        model-id
-        'system_message
-        system-msg
-        'parameters
-        params
-        'conversation
-        conv))
+  ;; Check if the agent file is "executable" (contains an agent message)
+  (define executable-message
+    (for/first ([msg (in-list (llm-md-file-messages ast))]
+                #:when (agent-message? msg))
+      msg))
+  
+  (if executable-message
+      ;; If so, return a special hash that tells the interpreter to execute it
+      (hash 'nested-chain (agent-message-agent-chain executable-message)
+            'initial-content-ast (agent-message-content executable-message)
+            'ast ast)
+      ;; -- 4 --------------------------------------------------------------------
+      ;; Otherwise, treat it as a "prompt" agent and evaluate for its config
+      (begin
+        (define sub-env (make-environment parent-env)) ; Inherit from parent
+        (when input-str
+          (define-variable! "input" input-str sub-env))
+        
+        (define-values (conv _populated) (evaluate-llm-md ast sub-env #:input-content input-str))
+        
+        (define provider-str (lookup-variable/default "llm-provider" _populated (lookup-variable/default "llm-provider" parent-env "anthropic")))
+        (define provider (if (symbol? provider-str) provider-str (string->symbol provider-str)))
+        
+        (define model-urn (lookup-variable/default "llm-model" _populated #f))
+        (define model-id
+          (cond
+            [(and model-urn (regexp-match #rx"^urn:llm:[^:]+:(.*)$" model-urn)) => (λ (m) (second m))]
+            [else model-urn]))
+        
+        (define base-system-msg (lookup-variable/default "system_message" _populated (lookup-variable/default "system" _populated "You are a helpful assistant.")))
+        (define sub-toml-data (let ([contexts (filter context-message? (llm-md-file-messages ast))]) (if (and contexts (pair? contexts)) (context-message-toml-data (first contexts)) (make-hash))))
+        (define system-msg (apply-patch-mode-if-enabled base-system-msg sub-toml-data parent-env))
+        (define params (lookup-variable/default "parameters" _populated (make-hash)))
+        
+        (unless model-id
+          (log-error "Agent source «~a» does not define a model." source-string)
+          #f)
+        
+        ;; -- 5 --------------------------------------------------------------------
+        ;; build configuration hash -------------------------------------------------
+        (hash 'provider provider
+              'model model-id
+              'system_message system-msg
+              'parameters params
+              'conversation conv)))))
 
 ;; @function{resolve-agent-name}
 ;; @description{Resolves an agent name (string) to a configuration}
@@ -531,12 +535,32 @@
                          (if (conversation? input)
                              input
                              (make-conversation (list (hash 'role "user" 'content (content->string input))) "")))
-                 
-                       (if (hash-ref agent-config 'nested-chain #f)
-                           (let ([nested-chain (hash-ref agent-config 'nested-chain)])
-                             (log-debug "Executing nested agent chain")
-                             (execute-agent-chain nested-chain input env))
-                     
+                 
+                       (cond
+                         [(hash-ref agent-config 'nested-chain #f)
+                          (if (hash-has-key? agent-config 'ast)
+                              ;; This is an executable agent file
+                              (let* ([nested-chain (hash-ref agent-config 'nested-chain)]
+                                     [initial-content-ast (hash-ref agent-config 'initial-content-ast)]
+                                     [agent-file-ast (hash-ref agent-config 'ast)]
+                                     ;; Create a new environment for the agent file, inheriting from the current one
+                                     [agent-env (make-environment env)])
+                                ;; Evaluate the agent's context and populate its environment.
+                                ;; Pass the current agent's input to the sub-agent for {{input}} substitution.
+                                (define-values (initial-conv populated-env)
+                                  (evaluate-llm-md agent-file-ast agent-env #:input-content (content->string input)))
+                                ;; Interpret the initial content for the nested chain using the newly populated env
+                                (define nested-input (interpret-content-list->string initial-content-ast populated-env))
+                                ;; Create a new conversation for this sub-chain, using its history and its new input
+                                (define conv-for-nested-chain
+                                  (make-conversation
+                                   (append (conversation-messages initial-conv)
+                                           (list (hash 'role "user" 'content nested-input)))
+                                   (conversation-system-message initial-conv)))
+                                ;; Now execute the chain with the combined conversation
+                                (execute-agent-chain nested-chain conv-for-nested-chain populated-env))
+                              ;; This is a simple nested chain from the same file
+                              (execute-agent-chain (hash-ref agent-config 'nested-chain) input env))]
                            (let* ([agent-provider (hash-ref agent-config 'provider)]
                                   [agent-model (hash-ref agent-config 'model)]
                                   ;; Parse model if it's a URN string
@@ -632,7 +656,7 @@
                                ;; Return an updated conversation with the new response
                                (make-conversation (append (conversation-messages agent-conversation)
                                                           (list (hash 'role "assistant" 'content result)))
-                                                  (conversation-system-message agent-conversation))))))])))))
+                                                  (conversation-system-message agent-conversation)))))])))))))
 
 ;; @function{combine-responses}
 ;; @description{Combines multiple responses into a single string}
