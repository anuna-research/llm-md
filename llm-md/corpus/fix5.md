--- a/src/interpreter/agent-chain.rkt
+++ b/src/interpreter/agent-chain.rkt
@@ -796,9 +796,17 @@
                                            sorted-kw-list
                                            sorted-val-list
                                            (list agent-provider agent-conversation))])
-                ;; Return an updated conversation with the new response
+                ;; Determine the agent role string from the AST to use in the response
+                (define agent-role-string
+                  (cond
+                    [(agent? agent-ast) (agent-id-name (agent-identifier agent-ast))]
+                    [(node-reference? agent-ast)
+                     (format "@~a" (agent-id-name (node-reference-identifier agent-ast)))]
+                    [(string? agent-ast) agent-ast]
+                    [else "assistant"]))
+                ;; Return an updated conversation with the new response, using the agent's reference as the role
                 (make-conversation (append (conversation-messages agent-conversation)
-                                           (list (hash 'role "assistant" 'content result)))
+                                           (list (hash 'role agent-role-string 'content result)))
                                    (conversation-system-message agent-conversation))))))))
 
 ;;function{combine-responses}
--- a/src/interpreter/environment.rkt
+++ b/src/interpreter/environment.rkt
@@ -82,6 +82,65 @@
 (define (get-env-metadata env key [default #f])
   (hash-ref (environment-bindings env) key default))
 
+;; @function access-nested-value
+;; @description Access a nested value in a data structure using dot notation
+;; @param base-value The base value/structure
+;; @param path The dot-separated path to access
+;; @return The nested value or #f if not found
+(define (access-nested-value base-value path)
+  (cond
+    ;; If path is empty, return the base value
+    [(string=? path "") base-value]
+
+    ;; If base value is a hash table, look up the next part
+    [(hash? base-value)
+     (define dot-match (regexp-match-positions "\\." path))
+     (define dot-position (and dot-match (caar dot-match)))
+     (define next-key
+       (if dot-position
+           (substring path 0 dot-position)
+           path))
+     (define rest-path
+       (if dot-position
+           (substring path (add1 dot-position))
+           ""))
+     (cond
+       ;; Try string key
+       [(hash-ref base-value next-key #f)
+        =>
+        (lambda (val) (access-nested-value val rest-path))]
+
+       ;; Try symbol key
+       [(hash-ref base-value (string->symbol next-key) #f)
+        =>
+        (lambda (val) (access-nested-value val rest-path))]
+
+       ;; Not found
+       [else #f])]
+
+    ;; If base value is a list or vector, try to access by index
+    [(or (list? base-value) (vector? base-value))
+     (define dot-match (regexp-match-positions "\\." path))
+     (define dot-position (and dot-match (caar dot-match)))
+     (define index-str
+       (if dot-position
+           (substring path 0 dot-position)
+           path))
+     (define rest-path
+       (if dot-position
+           (substring path (add1 dot-position))
+           ""))
+     ;; Try to convert index string to number
+     (define index (string->number index-str))
+     (if (and index (exact-nonnegative-integer? index))
+         (let ([element (if (list? base-value)
+                            (and (< index (length base-value)) (list-ref base-value index))
+                            (and (< index (vector-length base-value))
+                                 (vector-ref base-value index)))])
+           (if element
+               (access-nested-value element rest-path)
+               #f))
+         #f)]
+
+    ;; Base value is not a hash or list/vector, can't access nested value
+    [else #f]))
+
 ;; @function lookup-variable
 ;; @description Looks up a variable in the environment chain
 ;; @param name The variable name to look up
@@ -104,13 +163,24 @@
                                 (equal? (car pair) ENV-ID-KEY)
                                 (equal? (car pair) ENV-TIMESTAMP-KEY))))
                      (hash->list (environment-bindings env))))
-  (cond
-    [(hash-ref (environment-bindings env) name #f)
-     =>
-     values]
-    [(environment-parent env) (lookup-variable name (environment-parent env))]
-    [else #f]))
+
+  ;; Check if we have a dot notation access
+  (define dot-match (regexp-match-positions "\\." name))
+  (define dot-position (and dot-match (caar dot-match)))
+
+  (define result
+    (if dot-position
+        ;; Handle dot notation
+        (let* ([base-name (substring name 0 dot-position)]
+               [rest-path (substring name (add1 dot-position))]
+               [base-value (lookup-variable base-name env)])
+          (if base-value
+              (access-nested-value base-value rest-path)
+              #f))
+        ;; Regular variable lookup
+        (cond
+          [(hash-ref (environment-bindings env) name #f)
+           =>
+           values]
+          [(environment-parent env) (lookup-variable name (environment-parent env))]
+          [else #f])))
+
+  (log-debug "lookup-variable result for ~a: ~a\n" name result)
+  result)
 
 ;; @function lookup-variable/default
 ;; @description Looks up a variable with a default value if not found
