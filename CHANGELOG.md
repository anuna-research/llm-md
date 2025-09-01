# Changelog
## 0.1.0-alpha.68 - 2025-08-31

### Added
- Implement prompt tool for in-repo prompting workflows
- Add tool introspection directive to discover installed tools

### Changed
- Default fetch-urls to true for improved ergonomics
- Update and expand documentation: capability system, prompt tool, human interaction prompt, runtime recovery, event bus

### Fixed
- Fix eval! implementation
- Fix multiline variable assignment parsing when using parentheses
- Fix agent-loop variable parsing

## 0.1.0-alpha.67 - 2025-08-24

### Added
- Implement environmental cost tracking using the Wilkins inference model

### Changed
- Update environmental cost model with GPT-5 and Claude 4 support

## 0.1.0-alpha.66 - 2025-08-17

### Changed
- Move patch parser into the parser module for better cohesion and reuse
- Update release pipeline to allow repository codename changes

## 0.1.0-alpha.65 - 2025-08-12

### Fixed
- Update patches to use new cache format
- Revert fuzzy matching threshold to improve patch accuracy
- Fix report subcommand

## 0.1.0-alpha.64 - 2025-08-10

### Fixed
- Restore create subcommand
- Patch parsing bug
- Patch application failures

## 0.1.0-alpha.63 - 2025-08-09

### Added
- Complete LLM-MD tools system: registry, permissions, versioning (semver), soft pipe operator, data flow, installation, custom tools, and multiple built-ins (planner, explanations, agent-knowledge, advanced reasoning, non-monotonic reasoning, repo map)
- Interactive Shell Session Management (#63)
- Safe mode for sandboxed operations (--safe-mode) (#41)
- Support for GPT-5 family (gpt-5, gpt-5-mini, gpt-5-nano)

### Changed
- Reorganize source code and align tools modules with Racket style guide
- Provide cost metadata in responses
- Refactor agent contracts and planner tool
- Update and expand documentation (tools specs, planning guide, usage vs MCP, plugin/registry docs)

### Fixed
- Update OpenAI model pricing
- Default to assistant when agent name is missing
- Planner and parsing-related fixes

### Removed
- Remove dist and coverage folders from repository

## 0.1.0-alpha.62 - 2025-08-04

### Changed
- Switch alerts to WAV-based playback and simplify sound handling
- Adjust Dockerfile to remove rsound dependency and related setup

### Fixed
- Restore audio notifications across platforms
- Improve fuzzy matching in patch module

## 0.1.0-alpha.61 - 2025-07-31

### Fixed
- Dynamically require rsound based on system type
- CI/build fixes (info.rkt adjustment, use CI build hash)

## 0.1.0-alpha.60 - 2025-07-28

### Changed
- Update Dockerfile for build environment improvements

## 0.1.0-alpha.59 - 2025-07-26

### Changed
- Add PortAudio dependencies to build environment

## 0.1.0-alpha.58 - 2025-07-23

### Added
- Batch processing and agent network (WIP)
- Batch as parameter for LLM
- Exit on critical error (#48)
- Completion alert sound
- Error sound on error

### Changed
- Create generic batch processing interface

### Fixed
- Fix tests in src directory
- Fix test tests

## 0.1.0-alpha.57 - 2025-07-20

### Added
- MCP module integration (#13)
- Provider smoke tests

### Fixed
- Handling of parameters

## 0.1.0-alpha.56 - 2025-07-23

### Added
- MCP (Model Context Protocol) module (#13)
- Report subcommand for generating reports (#51)
- Show-cost option to display token costs (#32)

### Fixed
- Parameter handling in various contexts
- Escape path, variable and URI in escaped text
- Format response issues
- Update and improve test coverage

## 0.1.0-alpha.55 - 2025-07-15

### Added
- Agent-registry module for better agent management
- Agent-contracts for improved type safety
- Execute-agent-loop with continuations
- Eval! and agent-loop syntax support
- Patch integration tests

### Changed
- Refactor patch command to be idempotent with improved reversions
- Refactor agent-chain, agent-loop, and agent-definitions modules
- Improve handling of agent contracts
- Update OpenAI models list
- Split agent-chain into separate modules for better organization

### Fixed
- Agents use correct LLM in agent loop
- Agent loop appends response with correct agent name
- Loop iteration budget handling
- Use 'system' not 'system_message' in agent configuration
- Custom model parameter handling
- Various agent-chain test fixes

## 0.1.0-alpha.54 - 2025-07-08

### Added
- Prompt subcommand to interpret llm-md files and output to stdout (#50)
- Agent loop contracts and documentation
- Agent loop diagram and semantics documentation
- Tests for prompt subcommand and agent contracts

### Fixed
- Agent and variable contracts in agent-loop
- Agent name display in agent-loop
- Agent-loop test fixes
- Source code test updates

### Changed
- Update README documentation
- Add specification agents for testing

## 0.1.0-alpha.53 - 2025-07-03

### Fixed
- Improve edge case handling of patch (#61)


## 0.1.0-alpha.52 - 2025-07-02

### Fixed
- Pass in full conversation history to each element in agent-chain

## 0.1.0-alpha.51 - 2025-06-29

### Added
- Implement agent-chain and agent-definitions functionality for multi-agent conversations (#56)
- Add test LLM provider on localhost for better testing
- Add LLM tests with test-provider

### Fixed
- Patch create should create new files instead of failing (#45)
- Better summary messages for patch and revert operations (#49)
- Number patches for clarity in output (#54)
- Patch directive should be passed in agent-chain execution (#57)
- Better parser error logging for improved debugging
- Update interface for better usability
- Multi-agent conversation regression tests
- Various agent-chain execution issues and error states
- Logger debug mode and duplicate log entries
- Parse URN model correctly
- Allow thunk's multiple values to pass through transparently in with-new-context
- Agent-chain module tests and broken test cases
- Import issues and duplicate code removal

### Changed
- Refactor agent-definitions module for better organization

## 0.1.0-alpha.50 - 2025-06-25

### Added
- New models from Anthropic and OpenAI APIs

### Changed
- Move CLI implementation to src directory for better project structure

## 0.1.0-alpha.49 - 2023-09-28

### Added
- Implement patch / apply / revert functionality for managing changes from LLM output (#25, #40)
- Add tests for patch module functionality

### Fixed
- Improve error messages for better troubleshooting
- Create context for parent directories
- Remove erroneous `#t` from main in CLI
- Replace `printf` with `log-debug` in commands.rkt for better logging consistency
- Remove log-info from create-context handler
- Fix apply-diff-operations in patch module

### Changed
- Update documentation with MCP integration specifications
- Update agent specification documentation
- Remove hamburger menu from documentation for cleaner interface

## 0.1.0-alpha.47 - 2023-09-20

### Fixed
- Improve parse error readability (#10)
- Add option to send part of the conversation for evaluation (#23)
- Parse nested values through dot notation in shell variables (#22)
- Add all nested files within a folder to the conversation (#27)
- Implement `--output`/`-o` flag to pipe last message to STDOUT (#33)
- Ensure install script adds bin to PATH (#16)
- Provide llm-md-file struct and related utilities

### Changed
- Use struct-out to provide predicates, accessors and mutators

### Added
- Update man documentation
- Add call-agent implementation plan

## 0.1.0-alpha.46 - 2023-09-15

### Fixed
- Export AST structs for use in llm-md package
- Print context variables for directories up from current directory
- Enable creation of context and passing multiple directories
- Improve CLI argument parsing for handling multiple flags and arguments
- Refactor process-llm-md into simpler functions
- Update Dockerfile
- Fix collection type in info.rkt
- Fix path to index.scrbl in info.rkt
- Fix environment requirements
- Ensure next user message header is appended to conversation

### Changed
- Package as a single file package
- Remove name from info.rkt
- Refactor codebase to provide as a Racket package

### Added
- Add CHANGELOG with earlier release notes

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

## 0.1.0-alpha.30

### Fixed
- Update installation script with correct binary names
- Improve documentation

## 0.1.0-alpha.25-29

### Added
- ARM64 build support
- Command time limits for improved reliability

### Fixed
- Multiple build process improvements
- Cross-compilation enhancements

## 0.1.0-alpha.20-24

### Added
- Cross-compilation support for multiple platforms
- Installation script improvements

### Fixed
- Release pipeline enhancements
- Package installation issues

## 0.1.0-alpha.15-19

### Added
- macOS build support
- Release automation

### Fixed
- Various cross-platform build issues

## 0.1.0-alpha.10-14

### Added
- Documentation for CLI usage
- Installation script

### Fixed
- Release pipeline configuration

## 0.1.0-alpha.5-9

### Added
- Initial distribution mechanisms
- Basic documentation structure

### Fixed
- Installation and release scripts

## 0.1.0-alpha.1-4

### Added
- Core LLM processing functionality
- Basic CLI interface
- Parser and lexer implementation
- Support for multiple LLM providers
- Initial documentation
- Testing framework
