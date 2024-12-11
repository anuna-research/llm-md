### context >>>
title = "TOML Example"

[owner]
name = "Tom Preston-Werner"
dob = 1979-05-27T07:32:00-08:00

[database]
enabled = true

ports = [ 8000, 8001, 8002 ]

data = [ ["delta", "phi"], [3.14] ]

temp_targets = { cpu = 79.5, case = 72.0 }

[servers]

[servers.alpha]
ip = "10.0.0.1"
role = "frontend"

[servers.beta]
ip = "10.0.0.2"
role = "backend"

### user >>> aa

Hello dave! 

How are you?

### context >>>

hugo = "great!"

### user >>= ai2 ai3

cooool

### user >>>

lets do some shell commands;

{{$ ls -la /home}}
{{@var $ echo Hello World! > output.txt}}
{{$ hello()}}
{{$ code2prompt ./src --exclude="*.md, *.css,*.zo,**/img/**, **/node_modules/**, **/dist/**, **/compiled/**, **/static/**, *.spsql, *.lock, **/prototype/*"  --exclude-from-tree --tokens}}
{{$ cat ./README.md}}
{{$ git commit -m "Initial commit (with parens)"}}
{{$ echo "Hello [World]" > output.txt}}
{{$ find . -name "*.txt" -exec rm {} \;}}
