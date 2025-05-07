# Changelog

## 0.1.0-alpha.45

### Added
- Package llm-md as a Racket package for easier installation

### Changed
- Refactor codebase to provide consistent package structure
- Update Dockerfile for better build process

### Fixed
- Append next user message header to conversation
- Fix path to documentation in info.rkt
- Fix environment requirements

## 0.1.0-alpha.44

### Added
- Generate context variables for more dynamic prompts
- Lazy load demo GIF for better documentation performance

### Fixed
- Handle filename conflicts in create context subcommand
- Organize context subfolders properly
- Fix bug in update subcommand
- Simplify URN validation
- Set default request function for Together API integration

## 0.1.0-alpha.43

### Added
- Support for shell commands as variables
- Template for open issues

### Fixed
- Insert metadata such as filepath into prompts
- Properly resolve context file paths when main file contains root-dir path
- Handle PATH tokens in user messages
- Update build job configuration

### Changed
- Update readme with new logo

## 0.1.0-alpha.42

### Added
- Add PATH token to shell-command parser
- Add favicons and demo GIF

### Fixed
- Update user documentation

## 0.1.0-alpha.41

### Added
- Initial work on patch apply functionality
- Extract code blocks for patch operations

### Fixed
- Fix apply and revert subcommands
- Escape PATH tokens properly

### Changed
- Remove flaky test for better reliability

## 0.1.0-alpha.40

### Added
- Support for image file input for Anthropic API
- Root-dir specification to allow using llm-md at different paths

### Fixed
- Update supported OpenAI models
- Fix image link parsing
- Improve formatting of thinking parameters in create subcommand

## 0.1.0-alpha.39

### Added
- Context keyword to define a file or list of files with context variables
- Support for global ~/.llmmdrc configuration

## 0.1.0-alpha.38

### Added
- Support for nested variables in context using dot notation

## 0.1.0-alpha.37

### Fixed
- Improve formatting of parameters in create command

## 0.1.0-alpha.36

### Changed
- Refactor llm-md create wizard for better user experience

### Fixed
- Improve user input handling in create subcommand

## 0.1.0-alpha.35

### Added
- Splice functionality to pipe stdin to {{@input}} then evaluate
- Documentation for splice feature

### Fixed
- Escape control statement tokens
- Update release script
- Only update minor versions in info.rkt

## 0.1.0-alpha.34

### Fixed
- Ensure update subcommand runs the update correctly

## 0.1.0-alpha.33

### Added
- Support for Racket style comment syntax

### Fixed
- Improve parsing of control statements
- Handle pending responses in variable assignment
- Enhance parsing of escaped content

## 0.1.0-alpha.32

### Added
- Interactive llm-md file creation command
- Wizard to guide creation of new llm-md files

### Fixed
- Improve confirmation message in wizard

## 0.1.0-alpha.31

### Added
- Validate subcommand to check llm-md syntax of input files
- Rendered technical documentation

### Changed
- Switch to verb-based subcommands for better usability
- Add version command and suppress debugging output

## Earlier versions

Many more improvements and fixes in earlier versions focused on:
- Building a robust CLI interface
- Supporting various LLM providers
- Adding file operations and patching
- Implementing context and variable management
- Establishing cross-platform builds
- Creating comprehensive documentation
- Setting up CI/CD pipelines
