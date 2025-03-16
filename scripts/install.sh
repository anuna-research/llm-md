#!/bin/bash

set -e

# Define variables
TOOL_NAME="llm-md"
# Instead of querying the API for latest release, use a hardcoded version
# or get it from your version.json file hosted on llm.md
VERSION=$(curl -s https://llm.md/version.json | grep -o '"version":"[^"]*' | cut -d'"' -f4 || echo "0.1.0-alpha.5")
BASE_URL="https://codeberg.org/anuna/llm-md/releases/download/v${VERSION}"

echo "Installing ${TOOL_NAME} v${VERSION}..."

# Detect platform
OS="$(uname -s | tr '[:upper:]' '[:lower:]')"
ARCH="$(uname -m)"
PLATFORM="${OS}-${ARCH}"

# Create temporary directory
TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

# Download archive
DOWNLOAD_URL="${BASE_URL}/${TOOL_NAME}-${PLATFORM}.tar.gz"
echo "Downloading from ${DOWNLOAD_URL}..."

# Try to download, with error handling
if ! curl -fsSL "${DOWNLOAD_URL}" -o "${TMP_DIR}/${TOOL_NAME}.tar.gz"; then
    echo "Error: Failed to download from ${DOWNLOAD_URL}"
    echo "The specified version may not exist or may not have a build for your platform."
    exit 1
fi

# Extract archive
mkdir -p "${TMP_DIR}/extract"
tar -xzf "${TMP_DIR}/${TOOL_NAME}.tar.gz" -C "${TMP_DIR}/extract"

# Install binary
INSTALL_DIR="${HOME}/.local/bin"
mkdir -p "${INSTALL_DIR}"
cp "${TMP_DIR}/extract/llm-md-dist/bin/llm-md" "${INSTALL_DIR}/"
chmod +x "${INSTALL_DIR}/llm-md"

echo "Installed ${TOOL_NAME} to ${INSTALL_DIR}/llm-md"

# Install man page if present
if [ -d "${TMP_DIR}/extract/llm-md-dist/share/man/man1" ]; then
    MANDIR="${HOME}/.local/share/man/man1"
    mkdir -p "${MANDIR}"
    cp "${TMP_DIR}/extract/llm-md-dist/share/man/man1/llm-md.1.gz" "${MANDIR}/"
    echo "Installed man page to ${MANDIR}/llm-md.1.gz"
fi

# Check if directory is in PATH
if [[ ":$PATH:" != *":${INSTALL_DIR}:"* ]]; then
    echo "Warning: ${INSTALL_DIR} is not in your PATH."
    echo "You can add it with:"
    echo "  echo 'export PATH=\"\$PATH:${INSTALL_DIR}\"' >> ~/.bashrc"
    echo "  source ~/.bashrc"
fi
