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

# Determine the correct archive name and expected binary name based on OS and architecture
if [ "$OS" = "linux" ]; then
    ARCHIVE_NAME="llm-md-linux-${ARCH}.tar.gz"
    BINARY_NAME="llm-md"
    EXTRACT_DIR_PATTERN="llm-md-dist"
elif [ "$OS" = "darwin" ]; then
    if [ "$ARCH" = "arm64" ]; then
        ARCHIVE_NAME="llm-md-macos-arm64.tar.gz"
        BINARY_NAME="llm-md-arm"
        EXTRACT_DIR_PATTERN="llm-md-arm-dist"
    else
        ARCHIVE_NAME="llm-md-macos-x86_64.tar.gz"
        BINARY_NAME="llm-md-intel"
        EXTRACT_DIR_PATTERN="llm-md-intel-dist"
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

echo "Extracted archive contents to ${TMP_DIR}/extract"

# Find the binary with the correct name
BINARY_PATH=$(find "${TMP_DIR}/extract" -name "${BINARY_NAME}" -type f | grep "/bin/" | head -1)

if [ -z "$BINARY_PATH" ]; then
    echo "Error: Could not find ${BINARY_NAME} binary in the extracted archive"
    echo "Archive contents:"
    find "${TMP_DIR}/extract" -type f | sort
    exit 1
fi

echo "Found binary at: $BINARY_PATH"

# Install binary
INSTALL_DIR="${HOME}/.local/bin"
mkdir -p "${INSTALL_DIR}"
cp "$BINARY_PATH" "${INSTALL_DIR}/${TOOL_NAME}"
chmod +x "${INSTALL_DIR}/${TOOL_NAME}"

echo "Installed ${BINARY_NAME} as ${INSTALL_DIR}/${TOOL_NAME}"

# Find and install man page if present
MAN_PATH=$(find "${TMP_DIR}/extract" -name "llm-md.1.gz" | head -1)
if [ -n "$MAN_PATH" ]; then
    MANDIR="${HOME}/.local/share/man/man1"
    mkdir -p "${MANDIR}"
    cp "$MAN_PATH" "${MANDIR}/"
    echo "Installed man page to ${MANDIR}/llm-md.1.gz"
fi

# Check if directory is in PATH
if [[ ":$PATH:" != *":${INSTALL_DIR}:"* ]]; then
    echo "Warning: ${INSTALL_DIR} is not in your PATH."
    if [ "$OS" = "darwin" ]; then
        RC_FILE="$HOME/.zshrc"
        echo "You can add it with:"
        echo "  echo 'export PATH=\"\$PATH:${INSTALL_DIR}\"' >> ${RC_FILE}"
        echo "  source ${RC_FILE}"
    else
        RC_FILE="$HOME/.bashrc"
        echo "You can add it with:"
        echo "  echo 'export PATH=\"\$PATH:${INSTALL_DIR}\"' >> ${RC_FILE}"
        echo "  source ${RC_FILE}"
    fi
fi

echo "Installation completed successfully! You can now run 'llm-md'"
