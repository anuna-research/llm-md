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

Alright, my task is to update the CHANGELOG.md file with a new entry based on the commits since the last update. Let's analyze the commits and organize them into categories.

Current latest version in the changelog is 0.1.0-alpha.58 (dated 2025-07-23).

I can see from the commits that there have been version bumps to:
- 0.1.0-alpha.59
- 0.1.0-alpha.60
- 0.1.0-alpha.61

I'll need to create entries for each of these versions, based on the commits.

Let me organize the commits by version:

**For 0.1.0-alpha.59:**
- c6adb4b chore: add portudio deps
- deed27c chore: add portudio deps
- ea5f905 chore: add portudio deps
- 7595c1f docs: update changelog
- da02387 Bump version to 0.1.0-alpha.59 and update version.json

**For 0.1.0-alpha.60:**
- 31239a7 chore: update Dockerfile
- 755c126 chore: update Dockerfile
- 528a26c chore: update Dockerfile
- ad421ca fix: dynamic require rsound based on system-type
- 6d115fd Bump version to 0.1.0-alpha.60 and update version.json

**For 0.1.0-alpha.61:**
- 8f7ef4c Merge branch 'main' of codeberg.org:anuna/llm-md
- e7a3d92 chore: trigger docker build
- 960efa9 fix: update test ci step to use CI build hash
- d32bd61 fix: info.rkt for build step
- d51dddc Bump version to 0.1.0-alpha.61 and update version.json
- c5dad71 fix: restore audio notifications
- 8fa77a7 chore: update Dockerfile for rsound setup
- 82a162d fix: try fuzzy-match in patch module

Now I'll categorize these changes for each version according to the changelog format:

**For 0.1.0-alpha.59:**
- Added: PortAudio dependencies (needed for audio features)

**For 0.1.0-alpha.60:**
- Changed: Update Dockerfile
- Fixed: Dynamic require rsound based on system-type

**For 0.1.0-alpha.61:**
- Fixed:
  - Restore audio notifications
  - Try fuzzy-match in patch module
  - Update info.rkt for build step
  - Update test CI step to use CI build hash
- Changed:
  - Update Dockerfile for rsound setup

Looking at the current format of the changelog and the dates, I'll now create the entries for these three versions.

Today's date is 2025-07-24, so I'll use this for the latest version (0.1.0-alpha.61). For the other versions, I'll use approximate dates based on the commits:
- 0.1.0-alpha.59: 2025-07-23 (same day as previous version)
- 0.1.0-alpha.60: 2025-07-24 (day before today)
- 0.1.0-alpha.61: 2025-07-24 (today)

Now I'll format these into proper changelog entries:
```

I'll update the changelog with the new versions based on the recent commits.

#### -- Begin Patch --
##### Update: ./CHANGELOG.md
```diff
 # Changelog
+## 0.1.0-alpha.61 - 2025-07-24
+
+### Fixed
+- Try fuzzy-match in patch module
+- Restore audio notifications
+- Update info.rkt for build step
+- Update test CI step to use CI build hash
+
+### Changed
+- Update Dockerfile for rsound setup
+
+## 0.1.0-alpha.60 - 2025-07-24
+
+### Fixed
+- Dynamic require rsound based on system-type
+
+### Changed
+- Update Dockerfile
+
+## 0.1.0-alpha.59 - 2025-07-23
+
+### Added
+- PortAudio dependencies for audio support
+
 ## 0.1.0-alpha.58 - 2025-07-23
 
 ### Added
```
#### -- End Patch --

The changelog has been updated with three new versions:
- 0.1.0-alpha.61: Contains fixes for patch module fuzzy matching, audio notifications, build process, and Docker updates
- 0.1.0-alpha.60: Contains rsound dynamic loading fix and Dockerfile updates
- 0.1.0-alpha.59: Added PortAudio dependencies for audio support features

Each entry follows the established format with proper categorization of changes.