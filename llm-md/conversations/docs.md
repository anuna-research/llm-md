### context >>>
lang = "llm-md"
system = "You are an expert command line interface designer"
model = "urn:llm:anthropic:claude-sonnet-20250214"
parameters = { temperature = 1, max_tokens = 32000, thinking = { type = "enabled", budget_tokens = 8000 } }
cli-guide = "llm-md/corpus/CLI-GUIDE.md"
dsl-guide = "llm-md/corpus/DSL-GUIDE.md"
llm-md-docs = "docs/llm-md.txt"
racket-guide = "llm-md/corpus/RACKET-GUIDE.md"
main = "main.rkt"
man-page = "man/llm-md.1.md"
readme = "README.md"
wizard = "src/llms/wizard.rkt"
user-docs = "pollen/user-docs.html.pm"
tech-docs =  "scribblings/index.scrbl"
root-dir = "../"
context = "llm-md/corpus/context.md"
interpreter-context-docs = "scribblings/context-doc.scrbl"
interpreter-context = "src/interpreter/context.rkt"
patch = true

### user >>> @changelog-agent

Update our changelog



### @changelog-agent >>>

```thinking

I need to update the changelog.md file based on the recent commits and follow the formatting guidelines provided. Let's analyze the commits since the last changelog entry (0.1.0-alpha.56) and create new entries for versions 0.1.0-alpha.57 and 0.1.0-alpha.58.

The commit history shows:

For 0.1.0-alpha.57:
- a715b6c docs: update CHANGELOG, remove auto versioning of package
- 1daa8bb fix: handling of params
- 4fa8576 feat: MCP module #13
- bb5ab15 test: add provider smoke tests

For 0.1.0-alpha.58:
- a1b79c6 test: add provider smoke tests
- 7050145 feat: batch processing, agent network WIP
- 80e9e36 test: fix src tests
- 5ddfa9f test: fix tests tests
- 471948d refactor: create generic batch processing interface
- 969b191 feat: batch as param for llm
- c07f608 feat: exit on critical error #48
- 16c6d72 feat: completion alert sound
- 4c9b5fa feat: error sound on error
- e751f0c Bump version to 0.1.0-alpha.58 and update version.json

Let me organize these into appropriate sections (Added, Changed, Fixed) for each version following the Common Changelog format.

For 0.1.0-alpha.57:
- Added: MCP module (#13)
- Fixed: Handling of params
- Added (test): Provider smoke tests

For 0.1.0-alpha.58:
- Added: Batch processing and agent network (WIP)
- Added: Batch as parameter for LLM
- Added: Exit on critical error (#48)
- Added: Completion alert sound
- Added: Error sound on error
- Changed: Create generic batch processing interface
- Fixed: Tests in src directory
- Fixed: Test tests

Now I'll format these according to the changelog guidelines.
```

I'll update the CHANGELOG.md file with entries for the new versions 0.1.0-alpha.57 and 0.1.0-alpha.58.

#### -- Begin Patch --
##### Update: ./CHANGELOG.md
```diff
 # Changelog
+## 0.1.0-alpha.58 - 2025-07-23
+
+### Added
+- Batch processing and agent network (WIP)
+- Batch as parameter for LLM
+- Exit on critical error (#48)
+- Completion alert sound
+- Error sound on error
+
+### Changed
+- Create generic batch processing interface
+
+### Fixed
+- Fix tests in src directory
+- Fix test tests
+
+## 0.1.0-alpha.57 - 2025-07-20
+
+### Added
+- MCP module integration (#13)
+- Provider smoke tests
+
+### Fixed
+- Handling of parameters
+
 ## 0.1.0-alpha.56 - 2025-07-23
 
 ### Added
```
#### -- End Patch --
<!-- patch-id: patch-7c442c40f994c83-1 -->

The changelog has been updated with entries for versions 0.1.0-alpha.57 and 0.1.0-alpha.58, following the Common Changelog format. Each entry includes the appropriate categories (Added, Changed, Fixed) with concise descriptions of the changes made in each version. I've maintained the same formatting style as the existing entries for consistency.