### context >>>
lang = "llm-md"
patch = "true"

### user >>>
Apply this patch to test.txt:

#### -- Begin Patch --
##### Update: test.txt
```diff
 line1
-# old comment
+# new comment  
 line3
```
#### -- End Patch --

### assistant >>>
I'll test the fuzzy matching patch fix.
