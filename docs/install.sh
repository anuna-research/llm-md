#!/bin/bash

set -e

# Define variables
TOOL_NAME="llm-md"
VERSION=$(curl -s https://codeberg.org/api/v1/repos/anunaresearch/llm-md/releases/latest | grep -o '"tag_name":"[^"]*' | cut -d'"' -f4)
BASE_URL="https://codeberg.org/anunaresearch/llm-md/releases/download/${VERSION}"

# Detect platform
OS="$(uname -s | tr '[:upper:]' '[:lower:]')"
ARCH="$(uname -m)"
PLATFORM="${OS}-${ARCH}"

echo "Installing ${TOOL_NAME} ${VERSION} for ${PLATFORM}..."

# Create temporary directory
TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

# Download archive
DOWNLOAD_URL="${BASE_URL}/${TOOL_NAME}-${PLATFORM}.tar.gz"
echo "Downloading from ${DOWNLOAD_URL}..."
curl -fsSL "${DOWNLOAD_URL}" -o "${TMP_DIR}/${TOOL_NAME}.tar.gz"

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
