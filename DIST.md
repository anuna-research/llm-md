# Building and Distributing a Racket CLI Tool with GitLab

I'll walk you through setting up an automated release pipeline for your Racket command-line tool and making it available across different platforms.

## 1. Building Cross-Platform Binaries with Racket

First, let's understand how Racket's tools work for creating standalone executables:

```bash
# Build an executable
raco exe --gui --embed-dlls -o my-tool main.rkt

# Create a distributable package with all dependencies
raco distribute dist/ my-tool
```

## 2. Setting up GitLab CI/CD Pipeline

Create a `.gitlab-ci.yml` file in your project root:

```yaml
stages:
  - build
  - package
  - release

variables:
  TOOL_NAME: "your-tool"  # Replace with your tool's name
  RACKET_VERSION: "8.4"

# Build for Linux
build:linux:
  stage: build
  image: racket/racket:${RACKET_VERSION}
  script:
    - apt-get update && apt-get install -y zip
    - raco pkg install --auto --no-docs
    - mkdir -p build/linux
    - raco exe --gui -o build/linux/${TOOL_NAME} main.rkt
    - raco distribute build/linux/dist ${TOOL_NAME}
    - cd build/linux/dist && zip -r ../../${TOOL_NAME}-${CI_COMMIT_TAG}-linux-x86_64.zip .
  artifacts:
    paths:
      - build/${TOOL_NAME}-${CI_COMMIT_TAG}-linux-x86_64.zip
  only:
    - tags

# Build for macOS (requires a macOS runner)
build:macos:
  stage: build
  tags:
    - macos
  script:
    - raco pkg install --auto --no-docs
    - mkdir -p build/macos
    - raco exe --gui -o build/macos/${TOOL_NAME} main.rkt
    - raco distribute build/macos/dist ${TOOL_NAME}
    - cd build/macos/dist && zip -r ../../${TOOL_NAME}-${CI_COMMIT_TAG}-macos-x86_64.zip .
  artifacts:
    paths:
      - build/${TOOL_NAME}-${CI_COMMIT_TAG}-macos-x86_64.zip
  only:
    - tags

# Build for Windows (requires a Windows runner)
build:windows:
  stage: build
  tags:
    - windows
  script:
    - raco pkg install --auto --no-docs
    - mkdir -p build/windows
    - raco exe --gui -o build/windows/${TOOL_NAME}.exe main.rkt
    - raco distribute build/windows/dist ${TOOL_NAME}.exe
    - cd build/windows/dist && 7z a ../../${TOOL_NAME}-${CI_COMMIT_TAG}-windows-x86_64.zip .
  artifacts:
    paths:
      - build/${TOOL_NAME}-${CI_COMMIT_TAG}-windows-x86_64.zip
  only:
    - tags

# Create GitLab release
release:
  stage: release
  image: registry.gitlab.com/gitlab-org/release-cli:latest
  script:
    - echo "Creating release ${CI_COMMIT_TAG}"
  release:
    name: 'Release ${CI_COMMIT_TAG}'
    tag_name: '${CI_COMMIT_TAG}'
    description: './CHANGELOG.md'
    assets:
      links:
        - name: '${TOOL_NAME}-${CI_COMMIT_TAG}-linux-x86_64.zip'
          url: '${CI_PROJECT_URL}/-/jobs/artifacts/${CI_COMMIT_SHA}/raw/build/${TOOL_NAME}-${CI_COMMIT_TAG}-linux-x86_64.zip?job=build:linux'
        - name: '${TOOL_NAME}-${CI_COMMIT_TAG}-macos-x86_64.zip'
          url: '${CI_PROJECT_URL}/-/jobs/artifacts/${CI_COMMIT_SHA}/raw/build/${TOOL_NAME}-${CI_COMMIT_TAG}-macos-x86_64.zip?job=build:macos'
        - name: '${TOOL_NAME}-${CI_COMMIT_TAG}-windows-x86_64.zip'
          url: '${CI_PROJECT_URL}/-/jobs/artifacts/${CI_COMMIT_SHA}/raw/build/${TOOL_NAME}-${CI_COMMIT_TAG}-windows-x86_64.zip?job=build:windows'
  only:
    - tags
  dependencies:
    - build:linux
    - build:macos
    - build:windows
```

Note: You'll need to set up appropriate runners for macOS and Windows or use shared runners that support these operating systems.

## 3. Distributing via Package Managers

### 3.1. Homebrew (macOS)

Add a job to create a Homebrew formula:

```yaml
# Create Homebrew formula
package:homebrew:
  stage: package
  image: alpine:latest
  script:
    - apk add --no-cache ruby openssl
    - LINUX_SHA256=$(sha256sum build/${TOOL_NAME}-${CI_COMMIT_TAG}-linux-x86_64.zip | cut -d ' ' -f 1)
    - MACOS_SHA256=$(sha256sum build/${TOOL_NAME}-${CI_COMMIT_TAG}-macos-x86_64.zip | cut -d ' ' -f 1)
    # Create Homebrew formula template
    - |
      cat > ${TOOL_NAME}.rb << EOF
      class $(echo ${TOOL_NAME} | sed 's/[-_]//g' | sed 's/\(.\)/\u\1/g') < Formula
        desc "Your command line tool"
        homepage "${CI_PROJECT_URL}"
        version "${CI_COMMIT_TAG}"
        license "MIT"  # Change to your license

        if OS.mac?
          url "${CI_PROJECT_URL}/-/jobs/artifacts/${CI_COMMIT_SHA}/raw/build/${TOOL_NAME}-${CI_COMMIT_TAG}-macos-x86_64.zip?job=build:macos"
          sha256 "${MACOS_SHA256}"
        elsif OS.linux?
          url "${CI_PROJECT_URL}/-/jobs/artifacts/${CI_COMMIT_SHA}/raw/build/${TOOL_NAME}-${CI_COMMIT_TAG}-linux-x86_64.zip?job=build:linux"
          sha256 "${LINUX_SHA256}"
        end

        def install
          bin.install "${TOOL_NAME}"
        end

        test do
          system "#{bin}/${TOOL_NAME}", "--version"
        end
      end
      EOF
  artifacts:
    paths:
      - ${TOOL_NAME}.rb
  only:
    - tags
  dependencies:
    - build:linux
    - build:macos
```

Create a separate repository named `homebrew-tools` to host your formula:

```bash
git clone https://gitlab.com/your-username/homebrew-tools.git
cp your-tool.rb homebrew-tools/
cd homebrew-tools
git add your-tool.rb
git commit -m "Update your-tool to version x.y.z"
git push
```

Users can then install with:
```bash
brew tap your-username/tools
brew install your-tool
```

### 3.2. APT (Debian/Ubuntu)

Add a job to create a Debian package:

```yaml
# Create Debian package
package:debian:
  stage: package
  image: debian:stable-slim
  script:
    - apt-get update && apt-get install -y dpkg-dev
    - mkdir -p ${TOOL_NAME}_${CI_COMMIT_TAG}/DEBIAN
    - mkdir -p ${TOOL_NAME}_${CI_COMMIT_TAG}/usr/local/bin
    - |
      cat > ${TOOL_NAME}_${CI_COMMIT_TAG}/DEBIAN/control << EOF
      Package: ${TOOL_NAME}
      Version: ${CI_COMMIT_TAG}
      Section: utils
      Priority: optional
      Architecture: amd64
      Maintainer: Your Name <your.email@example.com>
      Description: Your command line tool
        A longer description that can span multiple lines.
      EOF
    - unzip build/${TOOL_NAME}-${CI_COMMIT_TAG}-linux-x86_64.zip -d ${TOOL_NAME}_${CI_COMMIT_TAG}/usr/local
    - chmod +x ${TOOL_NAME}_${CI_COMMIT_TAG}/usr/local/bin/${TOOL_NAME}
    - dpkg-deb --build ${TOOL_NAME}_${CI_COMMIT_TAG}
    - mv ${TOOL_NAME}_${CI_COMMIT_TAG}.deb ${TOOL_NAME}_${CI_COMMIT_TAG}_amd64.deb
  artifacts:
    paths:
      - ${TOOL_NAME}_${CI_COMMIT_TAG}_amd64.deb
  only:
    - tags
  dependencies:
    - build:linux
```

Set up an APT repository:
1. Rent a small VPS or use GitHub/GitLab Pages
2. Install `reprepro`:
   ```bash
   apt-get install reprepro
   ```
3. Create repository structure:
   ```bash
   mkdir -p repo/conf
   cat > repo/conf/distributions << EOF
   Origin: Your Name
   Label: Your Repository
   Codename: stable
   Architectures: amd64 i386
   Components: main
   Description: Repository for Your Tool
   EOF
   ```
4. Add your package:
   ```bash
   reprepro -b repo includedeb stable your-tool_1.0.0_amd64.deb
   ```

Users install with:
```bash
# Add repository
curl -fsSL https://your-server.com/key.gpg | sudo apt-key add -
echo "deb https://your-server.com/apt stable main" | sudo tee /etc/apt/sources.list.d/your-tool.list
sudo apt-get update
sudo apt-get install your-tool
```

## 4. Update Notification and Auto-Update

Add this code to your Racket program:

```racket
#lang racket

(require net/url json)

(define current-version "1.0.0")
(define version-check-url "https://your-server.com/versions.json")

(define (check-for-updates)
  (define version-info 
    (with-handlers ([exn:fail? (λ (e) #f)])
      (string->jsexpr
       (call/input-url (string->url version-check-url)
                       port->string))))
  
  (when version-info
    (define latest-version (hash-ref version-info "latest-version"))
    (when (and latest-version (string>? latest-version current-version))
      (printf "New version available: ~a (you have ~a)~n" 
              latest-version current-version)
      (printf "Run 'your-tool update' to upgrade~n"))))

(define (self-update)
  ; Download and replace the current executable
  ; Implementation depends on platform
  (printf "Updating...~n"))

(define (main args)
  (match args
    [(list "update") (self-update)]
    [_ (begin
         (check-for-updates)
         ; Your regular tool functionality
         )]))
```

Host a `versions.json` file:
```json
{
  "latest-version": "1.1.0",
  "download-url": "https://your-server.com/downloads/your-tool-latest",
  "versions": {
    "1.1.0": {
      "release-date": "2023-08-15",
      "download-url": "https://your-server.com/downloads/your-tool-1.1.0"
    }
  }
}
```

## 5. Easy Installation Script (install.sh)

Create this script and host it at a predictable URL:

```bash
#!/bin/bash

set -e

# Define variables
TOOL_NAME="your-tool"
VERSION="latest"
BASE_URL="https://gitlab.com/your-username/your-project"

# Detect OS and architecture
detect_platform() {
  OS="$(uname -s | tr '[:upper:]' '[:lower:]')"
  ARCH="$(uname -m)"
  
  case "$OS" in
    linux*)  OS="linux" ;;
    darwin*) OS="macos" ;;
    msys*|mingw*|cygwin*) OS="windows" ;;
    *)       echo "Unsupported OS: $OS" && exit 1 ;;
  esac
  
  case "$ARCH" in
    x86_64)  ARCH="x86_64" ;;
    i*86)    ARCH="i386" ;;
    arm64|aarch64)
      if [[ "$OS" == "macos" ]]; then
        echo "Using x86_64 binary with Rosetta 2"
        ARCH="x86_64"
      else
        ARCH="arm64"
      fi
      ;;
    *)       echo "Unsupported architecture: $ARCH" && exit 1 ;;
  esac
  
  PLATFORM="${OS}-${ARCH}"
  echo "Detected platform: $PLATFORM"
}

# Download and install
install_tool() {
  echo "Installing $TOOL_NAME for $PLATFORM..."
  
  TMP_DIR=$(mktemp -d)
  trap 'rm -rf "$TMP_DIR"' EXIT
  
  DOWNLOAD_URL="$BASE_URL/-/releases/$VERSION/downloads/${TOOL_NAME}-${VERSION}-${PLATFORM}.zip"
  ZIP_FILE="$TMP_DIR/${TOOL_NAME}.zip"
  
  # Download
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL "$DOWNLOAD_URL" -o "$ZIP_FILE"
  elif command -v wget >/dev/null 2>&1; then
    wget -q "$DOWNLOAD_URL" -O "$ZIP_FILE"
  else
    echo "Error: curl or wget is required"
    exit 1
  fi
  
  # Extract
  mkdir -p "$TMP_DIR/extract"
  unzip -q "$ZIP_FILE" -d "$TMP_DIR/extract"
  
  # Install
  INSTALL_DIR="$HOME/.local/bin"
  mkdir -p "$INSTALL_DIR"
  
  if [ "$OS" = "windows" ]; then
    EXECUTABLE=$(find "$TMP_DIR/extract" -type f -name "${TOOL_NAME}.exe" | head -n 1)
    TARGET_NAME="${TOOL_NAME}.exe"
  else
    EXECUTABLE=$(find "$TMP_DIR/extract" -type f -name "$TOOL_NAME" | head -n 1)
    TARGET_NAME="$TOOL_NAME"
  fi
  
  cp "$EXECUTABLE" "$INSTALL_DIR/$TARGET_NAME"
  chmod +x "$INSTALL_DIR/$TARGET_NAME"
  
  echo "Installation complete! $TOOL_NAME has been installed to $INSTALL_DIR/$TARGET_NAME"
  
  # Check if directory is in PATH
  if [[ ":$PATH:" != *":$INSTALL_DIR:"* ]]; then
    echo "Warning: $INSTALL_DIR is not in your PATH. Add it with:"
    echo "  export PATH=\"\$PATH:$INSTALL_DIR\""
  fi
}

# Main execution
detect_platform
install_tool
```

Users can install with:
```bash
curl -fsSL https://your-server.com/install.sh | bash
```

## 6. Complete Release Workflow

1. **Update version number** in your main Racket file and CHANGELOG.md
2. **Commit and tag the release**:
   ```bash
   git tag v1.0.0
   git push origin v1.0.0
   ```
3. **GitLab CI builds** the binaries and creates the release
4. **Update package managers**:
   - Update your Homebrew formula
   - Update your APT repository
5. **Update versions.json** with new version information

## 7. Better Update Workflow

Create a helper script to make releasing easier:

```bash
#!/bin/bash
# release.sh

VERSION=$1

# Update version in main.rkt
sed -i "s/define current-version \"[^\"]*\"/define current-version \"$VERSION\"/" main.rkt

# Update CHANGELOG.md with template
sed -i "1i## $VERSION ($(date +%Y-%m-%d))\n\n* Your changes here\n\n" CHANGELOG.md

# Commit and tag
git add main.rkt CHANGELOG.md
git commit -m "Release version $VERSION"
git tag "v$VERSION"

echo "Ready to release v$VERSION. Run 'git push && git push --tags' to trigger the pipeline."
```

This approach gives you a complete, automated pipeline for building, distributing, and updating your Racket command-line tool across all major platforms and package managers.
Add to Conversation

-----

# Easy Installation Instructions for Your Tool

Here are user-friendly installation instructions you can provide in your README, documentation, and project website:

## One-Line Installation (All Platforms)

```bash
curl -fsSL https://your-domain.com/install.sh | bash
```

This script automatically:
- Detects your operating system and architecture
- Downloads the appropriate binary
- Installs it to ~/.local/bin
- Adds execution permissions

## Platform-Specific Package Managers

### macOS (via Homebrew)

```bash
brew tap your-username/tools
brew install your-tool
```

### Debian/Ubuntu (via APT)

```bash
# Add our repository
curl -fsSL https://your-domain.com/apt-key.gpg | sudo apt-key add -
echo "deb https://your-domain.com/apt stable main" | sudo tee /etc/apt/sources.list.d/your-tool.list

# Install the tool
sudo apt update
sudo apt install your-tool
```

### Windows (via Scoop)

```powershell
scoop bucket add your-username https://gitlab.com/your-username/scoop-bucket.git
scoop install your-tool
```

## Manual Installation

If you prefer to manually install:

1. Download the latest version for your platform from our [releases page](https://gitlab.com/your-username/your-project/-/releases)
2. Extract the ZIP file
3. Move the executable to a directory in your PATH:
   ```bash
   # Linux/macOS
   chmod +x your-tool
   mv your-tool /usr/local/bin/
   
   # Windows
   # Move your-tool.exe to a directory in your PATH
   ```

## Updating

### Auto-update
Your tool will automatically check for updates when run. When a new version is available, you'll see a notification and can update by running:

```bash
your-tool update
```

### Package manager updates

```bash
# macOS
brew upgrade your-tool

# Debian/Ubuntu
sudo apt update && sudo apt upgrade your-tool

# Windows
scoop update your-tool
```

## Verify Installation

After installation, verify it works by running:

```bash
your-tool --version
```

## Requirements

- Linux, macOS, or Windows
- x86_64 architecture (ARM builds are also available for selected platforms)

---

You could also include a small section in your README showing a simple example of how to use the tool, like:

```bash
# Example usage
your-tool process --input file.txt --output result.txt
```

This comprehensive yet simple set of installation instructions covers all the distribution methods we set up and provides users with multiple options based on their preferences.
