#!/bin/bash
# release.sh

set -e

if [ $# -ne 1 ]; then
    echo "Usage: ./release.sh VERSION"
    echo "Example: ./release.sh 0.1.0-alpha"
    exit 1
fi

VERSION=$1

# Make sure we're on the main branch
CURRENT_BRANCH=$(git rev-parse --abbrev-ref HEAD)
if [ "$CURRENT_BRANCH" != "main" ]; then
    echo "Error: You must be on the main branch to create a release"
    exit 1
fi

# Check for uncommitted changes
if ! git diff-index --quiet HEAD --; then
    echo "Error: You have uncommitted changes"
    exit 1
fi

# Update version in main.rkt (macOS/BSD compatible)
echo "Updating version in main.rkt to $VERSION"
if [[ "$OSTYPE" == "darwin"* ]]; then
    # macOS (BSD sed)
    sed -i '' "s/define current-version \"[^\"]*\"/define current-version \"$VERSION\"/" main.rkt
    if [ -f "info.rkt" ]; then
        echo "Updating version in info.rkt"
        sed -i '' "s/define version \"[^\"]*\"/define version \"$VERSION\"/" info.rkt
    fi
else
    # Linux/Unix (GNU sed)
    sed -i "s/define current-version \"[^\"]*\"/define current-version \"$VERSION\"/" main.rkt
    if [ -f "info.rkt" ]; then
        echo "Updating version in info.rkt"
        sed -i "s/define version \"[^\"]*\"/define version \"$VERSION\"/" info.rkt
    fi
fi

# Create version.json file
echo "Creating version.json file in docs/"
mkdir -p docs/
cat > docs/version.json << EOF
{
  "version": "${VERSION}",
  "download_url": "https://codeberg.org/anuna/llm-md/releases/download/v${VERSION}"
}
EOF

# Commit the version changes
git add main.rkt docs/version.json
[ -f "info.rkt" ] && git add info.rkt
git commit -m "Bump version to $VERSION and update version.json"

# Push the changes to main
git push origin main

# Create and push the tag
echo "Creating tag v$VERSION"
git tag -a "v$VERSION" -m "Release v$VERSION"
git push origin "v$VERSION"

echo "Release v$VERSION has been created and pushed to Codeberg!"
echo "The CI pipeline should now be building and publishing the release."
echo "Check status at: https://ci.codeberg.org/repos/anuna/llm-md"
