### context >>>
title = "Shell Commands Test"
description = "Tests various shell command formats"

### User >>> Assistant
Let's test some shell commands:

{{$ ls -la}}

{{!! $ echo "forced execution"}}

{{python $ print("Hello from Python")}}

{{node $ console.log("Hello from Node")}}

{{bash $ 
for i in {1..3}
do
   echo $i
done
}}
