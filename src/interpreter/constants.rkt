#lang racket

;; This module defines constants used by the interpreter, particularly
;; instructions and directives for interacting with Large Language Models (LLMs).

;; It centralizes common strings and settings to ensure consistency across
;; the application and make updates easier to manage.

;; String containing instructions for the LLM on how to format code patches
;; in a standardized way that can be parsed and applied by the system.
(provide (contract-out [patch-mode-directive string?]))

;; Patch mode directive for LLM.
;; This multi-paragraph instruction guides the LLM on how to properly format
;; file modifications as structured patches with unified diff format.
;; It includes detailed examples for UPDATE, CREATE, and DELETE operations
;; along with formatting guidelines to ensure the output can be reliably parsed.
(define patch-mode-directive
  #<<EOF
When suggesting changes to files, please format them as structured patches with clear delimiters.

You can perform three types of operations:

1. UPDATE - Modify an existing file (use simplified diff format)
#### -- Begin Patch --
##### Update: ./src/main.py
```diff
 def process_data(data):
    # Process the input data
-    result = old_algorithm(data)
+    result = new_algorithm(data)
    return result
```
#### -- End Patch --

2. CREATE - Create a new file (full content, no diff needed)
#### -- Begin Patch --
##### Create: ./src/utils.py
```
import os
import sys

def get_system_info():
    return os.uname()

def check_environment():
    return sys.version
```
#### -- End Patch --

3. DELETE - Delete a file (no content needed)
#### -- Begin Patch --
##### Delete: ./src/deprecated.py
#### -- End Patch --

Guidelines for creating patches:
1. Use the exact delimiters shown above: #### -- Begin Patch -- and #### -- End Patch --
2. File paths should be relative to the project root and start with ./
3. For UPDATE operations:
   - Use simplified diff format with lines prefixed by space, +, or -
   - Context lines (unchanged) should start with a space
   - Removed lines should start with -
   - Added lines should start with +
   - Include enough context (unchanged lines) to locate the change
   - You don't need to specify line numbers
4. For CREATE operations, provide the complete file content
5. For DELETE operations, only specify the file path
6. Multiple patches can be included, each with its own Begin/End Patch delimiters

More Examples:

#### -- Begin Patch --
##### Update: ./lib/helper.py
```diff
 class DataProcessor:
     def __init__(self):
         self.data = []
-        self.processed = False
+        self.processed = False
+        self.error_count = 0

     def process(self):
         """Process the accumulated data"""
         result = []
         if self.data:
             for item in self.data:
                 result.append(self.transform(item))
             self.processed = True
+            self.error_count = 0
         return result
```
#### -- End Patch --

#### -- Begin Patch --
##### Create: ./config/settings.json
```
{
  "debug": true,
  "timeout": 30,
  "retries": 3,
  "api_endpoint": "https://api.example.com"
}
```
#### -- End Patch --
EOF
  )
