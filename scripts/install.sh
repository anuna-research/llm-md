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

# Find the distribution directory
DIST_DIR=$(find "${TMP_DIR}/extract" -type d -name "${EXTRACT_DIR_PATTERN}" | head -1)
if [ -z "$DIST_DIR" ]; then
    echo "Error: Could not find distribution directory (${EXTRACT_DIR_PATTERN}) in the extracted archive"
    echo "Archive contents:"
    find "${TMP_DIR}/extract" -type d | sort
    exit 1
fi

echo "Found distribution directory at: $DIST_DIR"

# Find the binary path relative to the distribution directory
BINARY_PATH=$(find "$DIST_DIR" -name "${BINARY_NAME}" -type f | head -1)
if [ -z "$BINARY_PATH" ]; then
    echo "Error: Could not find ${BINARY_NAME} binary in the distribution directory"
    echo "Directory contents:"
    find "$DIST_DIR" -type f | sort
    exit 1
fi

echo "Found binary at: $BINARY_PATH"

# Create installation directory
INSTALL_BASE_DIR="${HOME}/.local/share/${TOOL_NAME}"
mkdir -p "${INSTALL_BASE_DIR}"

# Install the entire distribution
echo "Installing distribution to ${INSTALL_BASE_DIR}..."
rm -rf "${INSTALL_BASE_DIR}"/*
cp -R "$DIST_DIR"/* "${INSTALL_BASE_DIR}/"

# Create bin directory if it doesn't exist
BIN_DIR="${HOME}/.local/bin"
mkdir -p "${BIN_DIR}"

# Create a symlink to the binary in ~/.local/bin 
# Determine the relative path to the binary in the installed distribution
REL_BINARY_PATH=$(find "${INSTALL_BASE_DIR}" -name "${BINARY_NAME}" -type f | head -1)
echo "Creating symlink from ${REL_BINARY_PATH} to ${BIN_DIR}/${TOOL_NAME}"
ln -sf "${REL_BINARY_PATH}" "${BIN_DIR}/${TOOL_NAME}"
chmod +x "${REL_BINARY_PATH}"

echo "Installed ${TOOL_NAME} to ${BIN_DIR}/${TOOL_NAME}"

# Check if directory is in PATH
if [[ ":$PATH:" != *":${BIN_DIR}:"* ]]; then
    echo "Warning: ${BIN_DIR} is not in your PATH."
    
    # Determine appropriate RC file based on OS and shell
    if [ -n "$ZSH_VERSION" ]; then
        RC_FILE="$HOME/.zshrc"
    elif [ -n "$BASH_VERSION" ]; then
        RC_FILE="$HOME/.bashrc"
    elif [ "$OS" = "darwin" ]; then
        RC_FILE="$HOME/.zshrc"  # Default to zsh on macOS
    else
        RC_FILE="$HOME/.bashrc"  # Default to bash on Linux
    fi
    
    # Ask user if they want to add to PATH automatically
    echo "Would you like to automatically add ${BIN_DIR} to your PATH in ${RC_FILE}? (y/n)"
    read -r RESPONSE
    if [[ "$RESPONSE" =~ ^([yY][eE][sS]|[yY])$ ]]; then
        # Check if the entry already exists to avoid duplication
        if ! grep -q "export PATH=\"\$PATH:${BIN_DIR}\"" "$RC_FILE"; then
            echo "Adding ${BIN_DIR} to PATH in ${RC_FILE}..."
            echo "" >> "$RC_FILE"
            echo "# Added by llm-md installer" >> "$RC_FILE"
            echo "export PATH=\"\$PATH:${BIN_DIR}\"" >> "$RC_FILE"
            echo "PATH has been updated in ${RC_FILE}"
            echo "To use llm-md in the current session, run: source ${RC_FILE}"
        else
            echo "PATH entry already exists in ${RC_FILE}, but isn't active in current session."
            echo "To use llm-md in the current session, run: source ${RC_FILE}"
        fi
    else
        echo "You can manually add it with:"
        echo "  echo 'export PATH=\"\$PATH:${BIN_DIR}\"' >> ${RC_FILE}"
        echo "  source ${RC_FILE}"
    fi
fi

echo "Installation completed successfully! You can now run 'llm-md'"
