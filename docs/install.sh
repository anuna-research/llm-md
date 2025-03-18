#!/bin/bash

set -e

# Define variables
TOOL_NAME="llm-md"
VERSION_JSON=$(curl -s https://llm.md/version.json)
if [ $? -ne 0 ] || [ -z "$VERSION_JSON" ]; then
    echo "Warning: Could not fetch version information from https://llm.md/version.json"
    VERSION="0.1.0-alpha.30"  # fallback version
else
    # Extract version using a more flexible pattern
    VERSION=$(echo "$VERSION_JSON" | sed -n 's/.*"version": *"\([^"]*\)".*/\1/p')
    if [ -z "$VERSION" ]; then
        echo "Warning: Could not parse version from version.json"
        VERSION="0.1.0-alpha.30"  # fallback version
    else
        echo "Found version: $VERSION"
    fi
fi

# Make sure VERSION has a 'v' prefix for the download URL
if [[ ! $VERSION == v* ]]; then
    DOWNLOAD_VERSION="v${VERSION}"
else
    DOWNLOAD_VERSION="${VERSION}"
fi

BASE_URL="https://codeberg.org/anuna/llm-md/releases/download/${DOWNLOAD_VERSION}"

# Detect platform
OS="$(uname -s | tr '[:upper:]' '[:lower:]')"
ARCH="$(uname -m)"

# Determine the correct archive name based on OS and architecture
if [ "$OS" = "linux" ]; then
    ARCHIVE_NAME="llm-md-linux-${ARCH}.tar.gz"
    EXTRACT_DIR="llm-md-dist"
elif [ "$OS" = "darwin" ]; then
    if [ "$ARCH" = "arm64" ]; then
        ARCHIVE_NAME="llm-md-macos-arm64.tar.gz"
        EXTRACT_DIR="llm-md-arm-dist"
    else
        ARCHIVE_NAME="llm-md-macos-x86_64.tar.gz"
        EXTRACT_DIR="llm-md-intel-dist"
    fi
else
    echo "Error: Unsupported operating system: $OS"
    exit 1
fi

echo "Installing ${TOOL_NAME} ${VERSION} for ${OS} on ${ARCH}..."

# Create temporary directory
TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

# Download archive
DOWNLOAD_URL="${BASE_URL}/${ARCHIVE_NAME}"
echo "Downloading from ${DOWNLOAD_URL}..."
curl -fsSL "${DOWNLOAD_URL}" -o "${TMP_DIR}/${TOOL_NAME}.tar.gz"
if [ $? -ne 0 ]; then
    echo "Error: Failed to download from ${DOWNLOAD_URL}"
    exit 1
fi

# Extract archive
mkdir -p "${TMP_DIR}/extract"
tar -xzf "${TMP_DIR}/${TOOL_NAME}.tar.gz" -C "${TMP_DIR}/extract"

# Install binary
INSTALL_DIR="${HOME}/.local/bin"
mkdir -p "${INSTALL_DIR}"
cp "${TMP_DIR}/extract/${EXTRACT_DIR}/bin/llm-md" "${INSTALL_DIR}/"
chmod +x "${INSTALL_DIR}/llm-md"

echo "Installed ${TOOL_NAME} to ${INSTALL_DIR}/llm-md"

# Install man page if present
if [ -d "${TMP_DIR}/extract/${EXTRACT_DIR}/share/man/man1" ]; then
    MANDIR="${HOME}/.local/share/man/man1"
    mkdir -p "${MANDIR}"
    cp "${TMP_DIR}/extract/${EXTRACT_DIR}/share/man/man1/llm-md.1.gz" "${MANDIR}/"
    echo "Installed man page to ${MANDIR}/llm-md.1.gz"
fi

# Check if directory is in PATH
if [[ ":$PATH:" != *":${INSTALL_DIR}:"* ]]; then
    echo "Warning: ${INSTALL_DIR} is not in your PATH."
    echo "You can add it with:"
    echo "  echo 'export PATH=\"\$PATH:${INSTALL_DIR}\"' >> ~/.bashrc"
    echo "  source ~/.bashrc"
    if [ "$OS" = "darwin" ]; then
        echo "Or for macOS:"
        echo "  echo 'export PATH=\"\$PATH:${INSTALL_DIR}\"' >> ~/.zshrc"
        echo "  source ~/.zshrc"
    fi
fi

echo "Installation completed successfully!"
