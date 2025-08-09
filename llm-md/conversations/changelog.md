### context >>>
lang = "llm-md"
system = "You are an expert command line interface designer and racket lang programmer"
model = "urn:llm:openai:gpt-5"
parameters = { max_completion_tokens = 32000}
git-log-since-last-tag = "git log $(git describe --tags --abbrev=0)..HEAD --pretty=format:\"%h - %s\""
git-log-since-last-update = "git log v$(awk '/^## / {print $2; exit}' CHANGELOG.md)..HEAD --oneline"
current-date = "echo \"Current date: $(date +\"%Y-%m-%d %H:%M:%S\")\""
cli-guide = "llm-md/corpus/CLI-GUIDE.md"
dsl-guide = "llm-md/corpus/DSL-GUIDE.md"
llm-md-docs = "docs/llm-md.txt"
racket-guide = "llm-md/corpus/RACKET-GUIDE.md"
main-app = "./main.rkt"
cli = "./cli.rkt"
man-page = "man/llm-md.1.md"
readme = "README.md"
last-tag = "awk '/^## / {print $2; exit}' CHANGELOG.md"
user-docs = "pollen/user-docs.html.pm"
tech-docs =  "scribblings/index.scrbl"
main-docs = "docs/tech-docs.md"
make-docs = "scripts/make-docs.sh"
parser = "src/parser/parser.rkt"
root-dir = "../"
context = "llm-md/corpus/context.md"
info  = "./info.rkt"
llm-md-module = "./llm-md.rkt"
changelog = "CHANGELOG.md"
patch = true

### user >>>

Your task is to update our changelog.

Here is our current changelog;

{{@changelog}}

{{$ @current-date}}

Here are the commits since the last update.

{{$ @git-log-since-last-update}}

Follow this format, create a new heading for each release tag;

[](https://common-changelog.org/)


### assistant >>>

#### -- Begin Patch --
##### Update: ./CHANGELOG.md
```diff
 # Changelog
+## 0.1.0-alpha.63 - 2025-08-09
+
+### Added
+- Complete LLM-MD tools system: registry, permissions, versioning (semver), soft pipe operator, data flow, installation, custom tools, and multiple built-ins (planner, explanations, agent-knowledge, advanced reasoning, non-monotonic reasoning, repo map)
+- Interactive Shell Session Management (#63)
+- Safe mode for sandboxed operations (--safe-mode) (#41)
+- Support for GPT-5 family (gpt-5, gpt-5-mini, gpt-5-nano)
+
+### Changed
+- Reorganize source code and align tools modules with Racket style guide
+- Provide cost metadata in responses
+- Refactor agent contracts and planner tool
+- Update and expand documentation (tools specs, planning guide, usage vs MCP, plugin/registry docs)
+
+### Fixed
+- Update OpenAI model pricing
+- Default to assistant when agent name is missing
+- Planner and parsing-related fixes
+
+### Removed
+- Remove dist and coverage folders from repository
+
+## 0.1.0-alpha.62 - 2025-08-04
+
+### Changed
+- Switch alerts to WAV-based playback and simplify sound handling
+- Adjust Dockerfile to remove rsound dependency and related setup
+
+### Fixed
+- Restore audio notifications across platforms
+- Improve fuzzy matching in patch module
+
+## 0.1.0-alpha.61 - 2025-07-31
+
+### Fixed
+- Dynamically require rsound based on system type
+- CI/build fixes (info.rkt adjustment, use CI build hash)
+
+## 0.1.0-alpha.60 - 2025-07-28
+
+### Changed
+- Update Dockerfile for build environment improvements
+
+## 0.1.0-alpha.59 - 2025-07-26
+
+### Changed
+- Add PortAudio dependencies to build environment
+
 ## 0.1.0-alpha.58 - 2025-07-23
 
 ### Added
 - Batch processing and agent network (WIP)
 - Batch as parameter for LLM
 - Exit on critical error (#48)
 - Completion alert sound
 - Error sound on error
```
#### -- End Patch --

