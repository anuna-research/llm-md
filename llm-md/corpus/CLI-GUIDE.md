# Command Line Interface Design Guide
(from https://clig.dev/ CC-BY-SA-4.0 license)

Welcome to the comprehensive Command Line Interface (CLI) Design Guide. This guide aims to help developers create intuitive, efficient, and user-friendly command-line applications by providing practical design principles and concrete guidelines.

Despite the prevalence of graphical interfaces, command-line tools remain essential for developers, DevOps engineers, system administrators, and power users. Well-designed CLIs offer precision, scriptability, and efficiency that GUIs often cannot match. However, poorly designed CLIs can frustrate users, introduce errors, and create unnecessary learning curves.

This guide bridges the gap between traditional UNIX principles and modern CLI design sensibilities. Whether you're creating a new CLI tool or improving an existing one, you'll find actionable advice to help make your interface more effective, consistent, and enjoyable to use.

Each section includes:
- Clear explanations of core principles
- Concrete examples of good and bad practices
- Practical implementation tips
- Common pitfalls to avoid

Let's build command-line interfaces that users love to work with!

# A. Overall CLI Philosophy and Best Practices

## Human-First Design

**Principle:**
Design your CLI tools primarily for human users, not machines. This represents a shift from traditional UNIX command design, where programs were often created to be used primarily by other programs.

**Good Example:**
```
$ docker pull node:latest
latest: Pulling from library/node
Digest: sha256:f4b6a6aabe714305b41cce5539e3d903e420a7303e557e7d59a008ea6b701c6f
Status: Image is up to date for node:latest
```
This command provides clear, readable feedback about what's happening.

**Bad Example:**
```
$ program_xyz -a4 -b2 -l
[0x3A2F] completed with return 0
```
This output is cryptic and machine-oriented rather than helpful to humans.

**Implementation Tip:**
Consider what information would be most helpful to a user, not just what your program is doing internally. Use plain language and provide context.

**Common Pitfall:**
Exposing implementation details or using technical jargon that most users won't understand.

## Modularity and Composability

**Principle:**
Design small, focused tools that do one thing well and can be combined with other tools through standard mechanisms like pipes, redirection, and exit codes.

**Good Example:**
The classic pipe-based workflow:
```
$ find . -name "*.log" | grep "error" | sort | uniq -c
```

**Bad Example:**
A monolithic tool that tries to do everything:
```
$ superapp find-and-filter-and-sort-and-count --name "*.log" --contains "error"
```

**Implementation Tip:**
Follow the Single Responsibility Principle. If your command seems to be doing too many things, consider breaking it into subcommands or separate tools.

**Common Pitfall:**
Creating a "Swiss Army knife" tool that has too many options and becomes difficult to learn and use.

## Consistency

**Principle:**
Follow established patterns and conventions that users already know from other commands.

**Good Example:**
Using standard flag names like `--verbose` and `--help` that users will recognize.

**Bad Example:**
Creating unique, unfamiliar syntax:
```
$ mycmd /show-me-help
$ othercmd ?details
```

**Implementation Tip:**
Research existing tools in your domain and adopt their conventions where they make sense.

**Common Pitfall:**
Reinventing conventions for the sake of being different, forcing users to learn new patterns unnecessarily.

## Robustness

**Principle:**
Create tools that handle errors gracefully, validate input properly, and feel dependable to users.

**Good Example:**
A command that validates input and provides a clear error message:
```
$ deploy --target production --config invalid.yml
Error: Configuration file 'invalid.yml' is not valid YAML.
Hint: Check line 23, which contains unbalanced quotes.
```

**Bad Example:**
A command that crashes with a stack trace:
```
$ deploy --target production --config invalid.yml
Traceback (most recent call last):
  File "./deploy", line 145, in <module>
    config = yaml.load(open(args.config))
  File "/usr/lib/python3.8/site-packages/yaml/__init__.py", line 114, in load
    return loader.get_single_data()
yaml.scanner.ScannerError: while scanning a double-quoted scalar at line 23
```

**Implementation Tip:**
Anticipate errors and handle them at appropriate levels of abstraction. Hide implementation details when they don't help the user.

**Common Pitfall:**
Letting exceptions bubble up to the user with technical stack traces.

## Empathy

**Principle:**
Design your tool with understanding and consideration for your users' needs, frustrations, and goals.

**Good Example:**
A command that guides the user when they make a common mistake:
```
$ git push origin
fatal: The current branch feature/new-widget has no upstream branch.
To push the current branch and set the remote as upstream, use:

    git push --set-upstream origin feature/new-widget
```

**Bad Example:**
A command that offers no guidance:
```
$ git push origin
fatal: The current branch feature/new-widget has no upstream branch.
```

**Implementation Tip:**
Regularly put yourself in the position of different types of users – beginners, experienced users, users in a hurry – and consider their needs.

**Common Pitfall:**
Designing only for users who are like you, forgetting that others may have different needs and mental models.

# B. Command Structure and Syntax

## Basic Command Anatomy

**Principle:**
Commands should have a clear, consistent structure that follows standard patterns.

**Good Structure:**
```
command [global options] subcommand [subcommand options] [arguments]
```

**Example:**
```
$ git --no-pager log --oneline -n 5 feature-branch
```
Here, `--no-pager` is a global option, `log` is the subcommand, `--oneline` and `-n 5` are subcommand options, and `feature-branch` is an argument.

**Implementation Tip:**
Use an argument parsing library appropriate for your language, which will help enforce a consistent structure.

**Common Pitfall:**
Creating ad-hoc parsing that leads to inconsistent handling of options and arguments.

## Arguments vs. Flags

**Principle:**
Use arguments for required inputs and primary objects; use flags/options for optional behavior modifications.

**Good Example:**
```
$ cp source.txt destination.txt
$ ls -l /home/user
```
In the first command, the source and destination are necessary arguments. In the second command, `-l` is a flag that modifies the behavior, and `/home/user` is an argument specifying what to list.

**Bad Example:**
```
$ copy --source=source.txt --destination=destination.txt
```
This makes simple operations unnecessarily verbose.

**Implementation Tip:**
Prefer flags to arguments for clarity when there are multiple parameters that could be confused. But keep common operations concise by using arguments.

**Common Pitfall:**
Using positional arguments when their meaning isn't obvious, or requiring flags for essential operations.

## Subcommands

**Principle:**
Use subcommands to organize complex functionality into logical groups.

**Good Example:**
```
$ docker container create
$ docker container list
$ docker image build
$ docker image list
```
This organizes Docker commands by the object they operate on, then the action.

**Bad Example:**
Flat command structure with long, unique command names:
```
$ docker-create-container
$ docker-list-containers
$ docker-build-image
$ docker-list-images
```

**Implementation Tip:**
Group related functionality under subcommands with a consistent naming pattern (typically noun-verb or verb-noun).

**Common Pitfall:**
Creating a shallow hierarchy that doesn't scale as functionality grows.

## Order and Positioning

**Principle:**
Commands should be flexible about the order of options and arguments where possible.

**Good Example:**
A command that accepts options in any position:
```
$ find -type f -name "*.txt" /home
$ find /home -type f -name "*.txt"
```
Both variations work the same way.

**Bad Example:**
A command that requires a specific order:
```
$ search /home (works)
$ search -modified-after 2023-01-01 /home (fails)
```

**Implementation Tip:**
Use an argument parsing library that properly handles option positioning and doesn't impose unnecessary ordering constraints.

**Common Pitfall:**
Creating commands where options must come before arguments, or where the order of options matters.

# C. Naming Conventions

## Command Naming

**Principle:**
Command names should be simple, memorable, lowercase words that are easy to type.

**Good Examples:**
- `curl` (clear meaning, easy to type)
- `grep` (short, memorable)
- `docker` (product name, distinct)

**Bad Examples:**
- `HTTPDownloader` (mixed case, too verbose)
- `dl-with-custom-headers` (too specific, hard to remember)
- `x` (too short, non-descriptive)

**Implementation Tip:**
Aim for a name that's a simple noun or verb, 2-6 characters if possible.

**Common Pitfall:**
Choosing names that are too generic (like `run`, `test`, `convert`) that might conflict with other common tools.

## Flag and Option Naming

**Principle:**
Flags should have both short (`-a`) and long (`--all`) forms for common options. Use standard names for common operations.

**Good Examples:**
- `-v, --verbose`: Increased verbosity
- `-o, --output`: Output file
- `-f, --force`: Force operation without confirmation

**Bad Examples:**
- `--detail-level-increase` (too verbose)
- `-output-file` (using a single dash for a long option)
- `-V` (using uppercase for a common operation)

**Implementation Tip:**
Reserve single-letter flags for the most common options. Use standard names (like `--help`, `--version`) where they exist.

**Common Pitfall:**
Creating non-standard alternatives to widely-used flag names (like using `--describe` instead of `--help`).

## Subcommand Naming

**Principle:**
Subcommands should follow a consistent pattern, usually noun-verb (like `git branch create`) or verb-noun (like `npm install package`).

**Good Examples:**
- `git commit`, `git push`, `git pull` (verb pattern)
- `docker container list`, `docker image build` (noun-verb pattern)

**Bad Examples:**
- Mixed patterns: `docker run` vs `docker container delete`
- Inconsistent terminology: `git add` vs `git remove` (not `git delete`)

**Implementation Tip:**
Choose one pattern (noun-verb or verb-noun) and stick with it throughout your application.

**Common Pitfall:**
Mixing different naming patterns across subcommands, creating confusion.

## Standard Names

**Principle:**
Use standard, widely-recognized names for common operations.

**Standard Flag Names:**
- `-h, --help`: Display help
- `-v, --version`: Display version
- `-V, --verbose`: Increase verbosity
- `-q, --quiet`: Decrease verbosity
- `-f, --force`: Force an operation without confirmation
- `-o, --output`: Specify output file
- `-d, --debug`: Enable debugging output
- `--json`: Output in JSON format
- `--no-color`: Disable colored output
- `--no-input`: Disable all interactive prompts

**Implementation Tip:**
Research existing tools in your domain to identify common flag names and follow those conventions.

**Common Pitfall:**
Creating unique flag names for common operations, forcing users to learn new conventions.

# D. Help and Documentation

## Inline Help Design

**Principle:**
Help text should be concise, focused on common usage, and include examples.

**Good Example:**
```
$ jq --help
jq - commandline JSON processor [version 1.6]

Usage: jq [options] <filter> [file...]

Basic options:
  -h         This help text
  -V         Show version of jq
  -c         Compact output
  -n         Use `null` as the single input value
  -r         Output raw strings, not JSON texts

Examples:
  jq '.' file.json      # Pretty-print JSON
  jq '.[] | .name' file.json   # Extract the name field from each item
```

**Bad Example:**
```
$ tool --help
Usage: tool [options] [arguments]

Options:
  --config,-c    Config file
  --verbose,-v   Verbose
  --quiet,-q     Quiet
  --help,-h      Help
```
This lacks examples and doesn't explain the purpose of the tool.

**Implementation Tip:**
Lead with a one-line description, show common usage patterns, and include 2-3 practical examples.

**Common Pitfall:**
Providing an exhaustive list of options without examples or context, making it hard for new users to get started.

## Man Pages

**Principle:**
Man pages should provide comprehensive documentation in a standard format.

**Good Example:**
A well-structured man page with clear sections:
- NAME (command and brief description)
- SYNOPSIS (usage syntax)
- DESCRIPTION (detailed explanation)
- OPTIONS (all available options)
- EXAMPLES (several use cases)
- SEE ALSO (related commands)

**Implementation Tip:**
Use a tool like ronn to generate man pages from markdown, making them easier to maintain.

**Common Pitfall:**
Not providing man pages, or creating them with poor structure that makes information hard to find.

## Web Documentation

**Principle:**
Web documentation should be comprehensive, searchable, and include tutorials for common tasks.

**Good Example:**
- Hierarchical navigation with clear categories
- Search functionality
- Getting started guide
- Reference documentation
- Tutorials for common scenarios
- Examples with explanations
- API documentation if applicable

**Implementation Tip:**
Use a documentation generator like Sphinx, MkDocs, or Docusaurus that makes it easy to maintain and update documentation.

**Common Pitfall:**
Creating static documentation that becomes outdated, or fragmented documentation spread across multiple sources.

## Examples and Tutorials

**Principle:**
Examples should progress from simple to complex and cover common use cases.

**Good Example:**
A tutorial that builds on concepts progressively:
```
# Basic usage
mycmd create project

# Adding configuration
mycmd create project --config=config.yml

# Advanced scenario
mycmd create project --config=config.yml --template=custom --deploy
```

**Bad Example:**
Jumping straight to complex examples:
```
# Using mycmd
mycmd create project --config=config.yml --template=custom --deploy --environment=staging --no-cache
```

**Implementation Tip:**
Start with minimal examples that work, then add options to demonstrate more complex scenarios.

**Common Pitfall:**
Only providing simplistic examples that don't help with real-world usage, or providing complex examples without explaining the components.

# E. Error Handling and Messaging

## User-Friendly Error Messages

**Principle:**
Error messages should clearly explain what went wrong and how to fix it.

**Good Example:**
```
$ deploy app.zip
Error: Cannot deploy 'app.zip': File exceeds the maximum size of 100MB.
Consider splitting your application or using the '--large-app' flag.
```

**Bad Example:**
```
$ deploy app.zip
ERROR 40932: SIZE_LIMIT_EXCEEDED
```

**Implementation Tip:**
Structure error messages in three parts: what happened, why it happened, and how to fix it.

**Common Pitfall:**
Using technical error codes or internal error messages that don't help the user solve the problem.

## Error Codes

**Principle:**
Exit codes should follow standard conventions: 0 for success, non-zero for errors, with specific codes for different error types.

**Good Example:**
```
1 - General error
2 - Misuse of shell builtins
126 - Command invoked cannot execute
127 - Command not found
128 - Invalid argument to exit
128+n - Fatal error signal "n"
```

**Implementation Tip:**
Define a range of error codes for your application and document them for users who might want to script around your tool.

**Common Pitfall:**
Using arbitrary error codes, or not returning non-zero exit codes on failures, breaking shell scripting.

## Debugging Information

**Principle:**
Provide optional detailed debugging information that doesn't overwhelm normal output.

**Good Example:**
```
$ mycmd --verbose deploy app.zip
INFO: Checking app.zip size...
INFO: Size is 25MB, within limits
INFO: Validating contents...
INFO: Connecting to deployment server...
ERROR: Connection failed: Could not resolve host 'deploy.example.com'
```

**Bad Example:**
Either no debug info:
```
$ mycmd deploy app.zip
Error: Deployment failed.
```

Or overwhelming debug info by default:
```
$ mycmd deploy app.zip
[DEBUG] Entering function validate_app_package()
[DEBUG] Opening file with mode 'rb'
[DEBUG] Reading first 4 bytes to check signature
...hundreds of lines of debug output...
Error: Deployment failed.
```

**Implementation Tip:**
Implement multiple verbosity levels (e.g., `-v`, `-vv`, `-vvv`) for progressively more detailed output.

**Common Pitfall:**
Providing too much or too little information, or mixing debugging details with normal output.

## Suggestions for Corrections

**Principle:**
When users make a mistake, suggest the correct command or action if possible.

**Good Example:**
```
$ git statsu
git: 'statsu' is not a git command. See 'git --help'.

The most similar command is
        status
```

**Bad Example:**
```
$ git statsu
Error: Unknown command 'statsu'
```

**Implementation Tip:**
Implement fuzzy matching for commands and provide suggestions when a mistyped command is close to a valid one.

**Common Pitfall:**
Only reporting that a command is unknown, without helping the user find the correct command.

# F. Input and Output Formatting

## Human-Readable Output

**Principle:**
Output should be clear, well-formatted, and easy for humans to understand.

**Good Example:**
```
$ ls -lh
total 128K
-rw-r--r-- 1 user group 14K Oct 10 10:23 document.pdf
drwxr-xr-x 3 user group 4.0K Oct 15 14:42 projects/
-rw-r--r-- 1 user group 256 Oct 12 09:15 notes.txt
```

**Bad Example:**
```
$ ls -l | awk '{print $5 $9}'
14336document.pdf
4096projects/
256notes.txt
```

**Implementation Tip:**
Use tables, alignment, and appropriate spacing to make output readable. Consider using a library for consistent table formatting.

**Common Pitfall:**
Creating dense, unformatted output that's difficult to scan visually.

## Machine-Readable Options

**Principle:**
Provide options for machine-readable output formats (like JSON, CSV) for integration with other tools.

**Good Example:**
```
$ mycmd list --json
[
  {"name": "project1", "status": "active", "created": "2023-01-15"},
  {"name": "project2", "status": "archived", "created": "2022-11-03"}
]
```

**Bad Example:**
A tool that only outputs formatted tables with color and no machine-readable option.

**Implementation Tip:**
Implement a `--json` flag for structured data output, and consider `--csv` for tabular data. Use `--plain` for simple, unformatted text output suitable for piping to other tools.

**Common Pitfall:**
Creating "pretty" output that's difficult to parse programmatically and not providing a machine-readable alternative.

## Progress Indicators

**Principle:**
For operations that take more than a second or two, show progress to reassure the user that the program is working.

**Good Example:**
```
$ mycmd download large-file.dat
Downloading large-file.dat: [====================] 100% | 125MB/125MB | 8.5MB/s | 0:00:15 elapsed
```

**Bad Example:**
```
$ mycmd download large-file.dat
(no output for 15 seconds)
Download complete.
```

**Implementation Tip:**
Use a progress bar library appropriate for your language, which will handle terminal width, animation, and rate calculation. Disable progress indicators when output is not to a terminal.

**Common Pitfall:**
Not showing progress for long-running operations, leaving users wondering if the program has hung.

## Color and Formatting

**Principle:**
Use color and text formatting to enhance readability, but ensure it degrades gracefully when color isn't available.

**Good Example:**
Using color to highlight important information or status:
```
$ git status
On branch main
Your branch is up to date with 'origin/main'.

Changes not staged for commit:
  (use "git add <file>..." to update what will be committed)
  (use "git restore <file>..." to discard changes in working directory)
        modified:   README.md

no changes added to commit (use "git add" and/or "git commit -a")
```

**Bad Example:**
Using color without consideration for readability:
```
$ mycmd status
🔴 ERROR! 🔴 
Something went wrong with your command!
Please fix it and try again!
```

**Implementation Tip:**
Use color to enhance meaning, not as the sole indicator. Always check if the output is going to a terminal before using color, and respect `NO_COLOR` environment variable.

**Common Pitfall:**
Relying on color alone to convey important information, or using so many colors that the output becomes difficult to read.

# G. Performance Considerations

## Responsiveness

**Principle:**
Commands should provide immediate feedback, even for operations that take time.

**Good Example:**
```
$ mycmd optimize huge-database.db
Starting optimization of huge-database.db (this may take several minutes)
Phase 1/3: Analyzing structure... done
Phase 2/3: Reindexing... 
```

**Bad Example:**
```
$ mycmd optimize huge-database.db
(no output for several minutes)
```

**Implementation Tip:**
Print initial feedback within 100ms of starting a command, and provide regular updates for long-running operations.

**Common Pitfall:**
Waiting until an operation completes before providing any feedback, leaving the user wondering if the program is working.

## Parallelism

**Principle:**
Perform operations in parallel when it makes sense, but provide clear output about what's happening.

**Good Example:**
```
$ mycmd build --parallel
Building 4 targets in parallel:
  [1/4] target1: Compiling... done
  [2/4] target2: Compiling... done
  [3/4] target3: Compiling... 
  [4/4] target4: Waiting...
```

**Bad Example:**
Interleaved output from parallel processes:
```
$ mycmd build --parallel
Starting build of target1
Starting build of target2
target1: Compiling file1.c
target2: Compiling fileA.c
target1: Compiling file2.c
target2: Linking
target1: Compiling file3.c
...
```

**Implementation Tip:**
Use a library for managing parallel processes and their output, rather than trying to build this yourself.

**Common Pitfall:**
Allowing output from parallel processes to be interleaved, creating confusion about what's happening.

## Time-Consuming Operations

**Principle:**
For operations that take significant time, provide options to run in the background or to checkpoint progress.

**Good Example:**
```
$ mycmd backup --background
Backup started in the background. Track progress with:
  mycmd backup --status

$ mycmd backup --status
Backup in progress: 45% complete
Estimated time remaining: 12 minutes
```

**Bad Example:**
```
$ mycmd backup
(locks up the terminal for 20 minutes)
```

**Implementation Tip:**
For long operations, consider implementing a daemon mode or using job control to allow the user to continue working.

**Common Pitfall:**
Blocking the terminal for extended periods without a way to background the task or check its status.

## Resource Usage

**Principle:**
Be mindful of memory, CPU, and disk usage, especially for tools that might run on resource-constrained environments.

**Good Example:**
A tool that processes large files in chunks to limit memory usage:
```
$ mycmd process large-log.txt
Processing large-log.txt (2.5GB) in chunks to minimize memory usage
Chunk 1/25: Processed 100MB
Chunk 2/25: Processed 100MB
...
```

**Bad Example:**
A tool that loads entire files into memory:
```
$ mycmd process large-log.txt
Error: Cannot allocate memory
```

**Implementation Tip:**
Process large datasets incrementally, monitor resource usage, and provide configuration options for resource limits.

**Common Pitfall:**
Assuming the user's environment has abundant resources, leading to crashes or poor performance on constrained systems.

# H. Accessibility and Inclusivity

## Universal Design Principles

**Principle:**
Design your CLI to be usable by people with a wide range of abilities and circumstances.

**Good Example:**
A command that provides both visual and text-based indicators:
```
$ mycmd status
Project: MyProject
Status: Running [===================] 95%
Memory: 234MB/512MB
Errors: None
```

**Bad Example:**
A command that relies solely on color:
```
$ mycmd status
Project: MyProject [RED]
```

**Implementation Tip:**
Follow universal design principles: provide multiple ways to understand output, ensure compatibility with screen readers, and avoid relying solely on color.

**Common Pitfall:**
Creating interfaces that are inaccessible to users with visual impairments or those using non-standard terminals.

## Internationalization

**Principle:**
Design your CLI to support multiple languages if your user base is international.

**Good Example:**
A command that respects locale settings:
```
$ LANG=fr_FR mycmd --help
Utilisation: mycmd [options] commande

Options:
  --help      Affiche ce message d'aide
  --version   Affiche la version
```

**Implementation Tip:**
Use internationalization libraries appropriate for your language, and separate text from code to make translation easier.

**Common Pitfall:**
Hardcoding English messages throughout your code, making translation difficult or impossible.

## Accommodating Different Skill Levels

**Principle:**
Design your CLI to be approachable for beginners while still powerful for experts.

**Good Example:**
A command with progressive disclosure:
```
$ mycmd
Welcome to MyCMD! Here are the most common commands:
  mycmd create - Create a new project
  mycmd deploy - Deploy a project
  mycmd help   - Show all available commands

$ mycmd help advanced
Advanced commands:
  mycmd optimize   - Optimize project performance
  mycmd benchmark  - Run performance tests
```

**Bad Example:**
A command that's equally unfriendly to both beginners and experts:
```
$ mycmd
Error: No command specified. Run 'mycmd --help' for usage.

$ mycmd --help
Usage: mycmd [options] [command] [arguments]
...long list of commands with no organization or examples...
```

**Implementation Tip:**
Implement progressive disclosure: make common operations simple, but provide power user features for those who need them.

**Common Pitfall:**
Designing only for your own skill level, making the tool either too simplistic for experts or too complex for beginners.

## Cultural Considerations

**Principle:**
Be mindful of cultural differences in your design and communication.

**Good Example:**
A command that uses universal symbols and avoids culturally specific references:
```
$ mycmd status
✓ Service is running
✓ Database is connected
✗ Cache needs refresh
```

**Bad Example:**
A command that uses culturally specific metaphors or references:
```
$ mycmd status
Service is running like a home run in the bottom of the ninth!
Database is connected like Thanksgiving dinner!
Cache is as stale as last week's news!
```

**Implementation Tip:**
Use universal symbols and plain language. Avoid idioms, cultural references, and humor that may not translate well.

**Common Pitfall:**
Assuming your cultural references and metaphors are universally understood.

# I. Versioning and Backwards Compatibility

## Semantic Versioning

**Principle:**
Use semantic versioning (MAJOR.MINOR.PATCH) to communicate the nature of changes.

**Good Example:**
Clear communication about version changes:
```
mycmd v2.0.0 - Major release with breaking changes to the command syntax
mycmd v1.1.0 - Added new subcommands for advanced features
mycmd v1.0.1 - Fixed bug in error handling
```

**Implementation Tip:**
Follow semantic versioning rules: increment MAJOR for incompatible changes, MINOR for new compatible features, and PATCH for bug fixes.

**Common Pitfall:**
Making breaking changes in minor versions, or incrementing the major version too frequently, devaluing its meaning.

## Deprecation Policies

**Principle:**
Deprecate features gradually with clear warnings before removing them.

**Good Example:**
```
$ mycmd old-feature
Warning: 'old-feature' is deprecated and will be removed in version 2.0.0.
Please use 'new-feature' instead.
```

**Implementation Tip:**
Add deprecation warnings at least one minor version before removal, and document migration paths clearly.

**Common Pitfall:**
Removing features without warning, or keeping deprecated features around indefinitely without a clear timeline for removal.

## Maintaining Compatibility

**Principle:**
Preserve backwards compatibility whenever possible, especially for scripted usage.

**Good Example:**
Adding new capabilities without breaking existing scripts:
```
# Old command continues to work
$ mycmd process file.txt

# New enhanced version also works
$ mycmd process file.txt --optimize
```

**Bad Example:**
Breaking existing scripts with a new version:
```
# Old command that no longer works
$ mycmd process file.txt
Error: 'process' now requires the '--type' flag

# New required syntax
$ mycmd process --type=text file.txt
```

**Implementation Tip:**
Add new capabilities through optional flags rather than changing the behavior of existing commands. If you must change behavior, provide a compatibility mode.

**Common Pitfall:**
Changing the behavior of existing commands or flags in ways that break scripts or surprise users.

## Communicating Changes

**Principle:**
Clearly communicate changes to users, especially breaking changes.

**Good Example:**
Providing a detailed changelog:
```
# Changelog for mycmd v2.0.0

## Breaking Changes
- The 'old-feature' command has been removed. Use 'new-feature' instead.
- The '--format' flag now defaults to 'json' instead of 'text'.

## New Features
- Added 'analyze' command for performance analysis.
- Added '--compact' flag to reduce output verbosity.

## Bug Fixes
- Fixed handling of files with special characters.
- Improved error messages for network failures.
```

**Implementation Tip:**
Maintain a detailed changelog, highlight breaking changes, and consider creating upgrade guides for major versions.

**Common Pitfall:**
Not informing users about changes, or burying important breaking changes in a long list of minor updates.

# J. Testing and Quality Assurance

## Testing Frameworks

**Principle:**
Use specialized testing frameworks designed for CLI applications.

**Good Example:**
A comprehensive test suite that covers command behavior:
```
def test_file_creation():
    result = runner.invoke(cli, ['create', 'test-file.txt'])
    assert result.exit_code == 0
    assert 'Created test-file.txt' in result.output
    assert os.path.exists('test-file.txt')
```

**Implementation Tip:**
Use frameworks like Python's Click testing, Node.js's commander.test, or Rust's assert_cmd that are designed for CLI testing.

**Common Pitfall:**
Testing only internal functions and not the actual command behavior as experienced by users.

## User Testing

**Principle:**
Get real users to test your CLI, especially those with different experience levels.

**Good Approach:**
Conduct structured user testing:
1. Define tasks for users to complete
2. Observe users without intervention
3. Note points of confusion or errors
4. Interview users about their experience
5. Iterate on the design based on feedback

**Implementation Tip:**
Include both novice and experienced users in testing, and observe them using your tool in realistic scenarios.

**Common Pitfall:**
Testing only with experienced users or developers on your team, missing usability issues that new users might encounter.

## Common Edge Cases

**Principle:**
Test edge cases that are common for CLI applications.

**Key Edge Cases to Test:**
- Empty input
- Very large input
- Unicode and special characters
- Interrupted commands (Ctrl+C)
- Network failures
- Full disk conditions
- Missing dependencies
- Invalid configurations
- Simultaneous execution of the same command

**Implementation Tip:**
Create automated tests for these edge cases, and include them in your CI pipeline.

**Common Pitfall:**
Testing only the "happy path" and not handling edge cases that users will inevitably encounter.

## Automated Testing

**Principle:**
Automate CLI testing as part of your development workflow.

**Good Example:**
A CI pipeline that:
- Runs unit tests for each command
- Tests cross-platform compatibility
- Verifies help text and documentation
- Checks for regression in behavior
- Validates exit codes for different scenarios

**Implementation Tip:**
Integrate CLI testing into your CI/CD pipeline, and automate tests for exit codes, output formatting, and error handling.

**Common Pitfall:**
Relying solely on manual testing, which can miss regressions or platform-specific issues.

# Conclusion

Designing effective command-line interfaces is both an art and a science. The best CLIs blend traditional UNIX philosophy with modern usability principles, creating tools that are powerful yet approachable.

## Key Takeaways

1. **Design for humans first** - Make your CLI intuitive and helpful, not just technically functional.
2. **Follow established patterns** - Leverage existing conventions where possible so users can apply their existing knowledge.
3. **Promote discoverability** - Help users learn your tool through good help text, sensible defaults, and progressive examples.
4. **Communicate clearly** - Provide meaningful feedback, progress indicators, and error messages.
5. **Embrace composability** - Create tools that work well with others in the command-line ecosystem.
6. **Respect backwards compatibility** - Change cautiously and communicate clearly when breaking changes are necessary.
7. **Test thoroughly** - Validate your CLI with both automated tests and real user feedback.
8. **Show empathy** - Remember that users have different needs, abilities, and expectations.

By following these principles, you'll create command-line tools that users find reliable, intuitive, and even delightful to use.

## Additional Resources

- [Command Line Interface Guidelines](https://clig.dev/)
- [12 Factor CLI Apps](https://medium.com/@jdxcode/12-factor-cli-apps-dd3c227a0e46)
- [The Art of Command Line](https://github.com/jlevy/the-art-of-command-line)
- [GNU Coding Standards](https://www.gnu.org/prep/standards/)
- [POSIX Utility Conventions](https://pubs.opengroup.org/onlinepubs/9699919799/basedefs/V1_chap12.html)
- [Docopt](http://docopt.org/) - Command-line interface description language
- [Click](https://click.palletsprojects.com/) - Python package for creating command-line interfaces
- [Cobra](https://github.com/spf13/cobra) - A Commander for modern Go CLI interactions

Remember that a great CLI is an ongoing conversation between your software and its users. Keep listening, keep improving, and keep empathizing with the people who use your tools.
