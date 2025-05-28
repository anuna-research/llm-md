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

For UPDATE operations, use the Unified Diff Format following this specification:

The header lines must follow this exact format:
--- a/filename
+++ b/filename

Each chunk header must follow this format:
@@ -old_start,old_count +new_start,new_count @@

Where:
- old_start is the starting line number in the original file
- old_count is the number of lines from the original file in this chunk
- new_start is the starting line number in the new file
- new_count is the number of lines in the new file in this chunk
- if count is 1, you can omit the ",count" part

Content lines must be prefixed with:
- ' ' (space) for context lines that remain unchanged
- '-' for lines removed from the original file
- '+' for lines added in the new file

IMPORTANT FORMATTING RULES:
1. After a chunk header (@@ ... @@), ALL lines must begin with a space, plus, or minus
2. DO NOT add language names, annotations, or any other text after the diff content
3. Each diff hunk must end with a line that starts with space, plus, or minus

You can perform three types of operations:

1. UPDATE - Modify an existing file (use Unified Diff Format)
#### -- Begin Patch --
##### Update: ./src/main.py
```
--- a/src/main.py
+++ b/src/main.py
@@ -10,4 +10,4 @@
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
   - Include proper unified diff headers with a/ and b/ prefixes
   - Use correct chunk headers with line numbers
   - Include exactly 3 lines of context before and after changes when possible
   - Prefix unchanged context lines with a space, removed lines with -, added lines with +
   - Ensure chunk headers correctly reflect the number of lines in each section
4. For CREATE operations, provide the complete file content
5. For DELETE operations, only specify the file path
6. Multiple patches can be included, each with its own Begin/End Patch delimiters

More Examples:

#### -- Begin Patch --
##### Update: ./lib/helper.py
```
--- a/lib/helper.py
+++ b/lib/helper.py
@@ -15,7 +15,8 @@
 class DataProcessor:
     def __init__(self):
         self.data = []
-        self.processed = False
+        self.processed = False
+        self.error_count = 0

     def process(self):
         """Process the accumulated data"""
@@ -25,6 +26,7 @@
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
