#!/bin/bash

# Name: generate-docs.sh
# Description: Documentation generator for multiple formats

# Configuration
SCRIBBLE_SOURCE="scribblings/index.scrbl"
OUTPUT_DIR="docs"
DOC_NAME="llm-md"
POLLEN_DIR="./pollen"

# Utility functions
log() {
    local level=$1
    local msg=$2
    case $level in
        "info")     printf "\033[0;34m[INFO]\033[0m %s\n" "$msg" ;;
        "error")    printf "\033[0;31m[ERROR]\033[0m %s\n" "$msg" ;;
        "success")  printf "\033[0;32m[SUCCESS]\033[0m %s\n" "$msg" ;;
    esac
}

check_dependencies() {
    if ! command -v raco >/dev/null 2>&1; then
        log "error" "raco command not found. Please install Racket."
        exit 1
    fi
}

setup_environment() {
    if [ ! -f "$SCRIBBLE_SOURCE" ]; then
        log "error" "Source file $SCRIBBLE_SOURCE not found!"
        exit 1
    fi
    
    rm -rf "$OUTPUT_DIR"
    mkdir -p "$OUTPUT_DIR"
}

generate_documentation() {
    local format=$1
    local flags=$2
    
    log "info" "Generating $format documentation..."
    
    local cmd="raco scribble --dest $OUTPUT_DIR"
    
    # Handle HTML differently (no custom name)
    if [ "$format" = "html" ]; then
        $cmd $flags "$SCRIBBLE_SOURCE"
    else
        $cmd $flags --dest-name "$DOC_NAME" "$SCRIBBLE_SOURCE"
    fi
    
    return $?
}

generate_pollen_docs() {
    log "info" "Generating Pollen user documentation..."
    
    if [ ! -d "$POLLEN_DIR" ]; then
        log "error" "Pollen directory not found at $POLLEN_DIR"
        return 1
    fi
    
    # Change to pollen directory
    pushd "$POLLEN_DIR" > /dev/null || return 1
    
    # Render pollen documents
    if raco pollen render; then
        # Copy the rendered HTML to docs directory
        if cp user-docs.html "../$OUTPUT_DIR/user-docs.html"; then
            log "success" "Pollen user documentation generated successfully"
            popd > /dev/null || return 1
            return 0
        else
            log "error" "Failed to copy user-docs.html to $OUTPUT_DIR"
            popd > /dev/null || return 1
            return 1
        fi
    else
        log "error" "Failed to render Pollen documents"
        popd > /dev/null || return 1
        return 1
    fi
}

copy_install_script() {
    log "info" "Copying install.sh to docs directory..."
    
    if [ ! -f "./scripts/install.sh" ]; then
        log "error" "install.sh not found in scripts directory"
        return 1
    fi
    
    if cp ./scripts/install.sh "$OUTPUT_DIR/install.sh"; then
        log "success" "Copied install.sh to docs directory"
        chmod +x "$OUTPUT_DIR/install.sh"  # Ensure it's executable
        return 0
    else
        log "error" "Failed to copy install.sh to docs directory"
        return 1
    fi
}

generate_man_pages() {
    log "info" "Generating man pages..."
    
    # Create man directory in output
    mkdir -p "$OUTPUT_DIR/man/man1"
    
    # Check if pandoc is installed
    if ! command -v pandoc >/dev/null 2>&1; then
        log "error" "pandoc not found. Man pages will not be generated."
        return 1
    fi
    
    # Generate man page from markdown
    if pandoc "./man/llm-md.1.md" -s -t man -o "$OUTPUT_DIR/man/man1/llm-md.1"; then
        # Also compress it as is standard for man pages
        gzip -f "$OUTPUT_DIR/man/man1/llm-md.1"
        log "success" "Man pages generated successfully"
        return 0
    else
        log "error" "Failed to generate man pages"
        return 1
    fi
}

create_version_json() {
    log "info" "Creating version.json file..."
    
    # Get latest tag from git
    local latest_tag
    latest_tag=$(git describe --tags --abbrev=0 2>/dev/null || echo "v0.1.0-alpha")
    
    # Remove 'v' prefix if present
    local version=${latest_tag#v}
    
    # Create version.json file
    local version_json_path="$OUTPUT_DIR/version.json"
    cat > "$version_json_path" << EOF
{
  "version": "$version",
  "download_url": "https://codeberg.org/anuna/llm-md/releases/download/$latest_tag"
}
EOF
    
    if [ -f "$version_json_path" ]; then
        log "success" "Created version.json with version $version"
        return 0
    else
        log "error" "Failed to create version.json"
        return 1
    fi
}

verify_output() {
    local format=$1
    local expected_file
    
    if [ "$format" = "html" ]; then
        expected_file="$OUTPUT_DIR/index.html"
        [ -f "$OUTPUT_DIR/index/index.html" ] && expected_file="$OUTPUT_DIR/index/index.html"
    else
        expected_file="$OUTPUT_DIR/$DOC_NAME.$format"
    fi
    
    if [ -f "$expected_file" ]; then
        log "success" "$format documentation verified"
        return 0
    else
        log "error" "$format documentation missing"
        return 1
    fi
}

generate_all_formats() {
    local success_count=0
    local total_formats=5  # Increased to include pollen docs
    
    # HTML
    if generate_documentation "html" ""; then
        verify_output "html" && ((success_count++))
    fi
    echo "----------------------------------------"
    
    # PDF
    if generate_documentation "pdf" "--pdf"; then
        verify_output "pdf" && ((success_count++))
    fi
    echo "----------------------------------------"
    
    # Text
    if generate_documentation "txt" "--text"; then
        verify_output "txt" && ((success_count++))
    fi
    echo "----------------------------------------"
    
    # Markdown
    if generate_documentation "md" "--markdown"; then
        verify_output "md" && ((success_count++))
    fi
    echo "----------------------------------------"
    
    # Pollen User Docs
    if generate_pollen_docs; then
        if [ -f "$OUTPUT_DIR/user-docs.html" ]; then
            log "success" "Pollen user docs verified"
            ((success_count++))
        else
            log "error" "Pollen user docs missing"
        fi
    fi
    echo "----------------------------------------"
    
    return $success_count
}

main() {
    log "info" "Starting documentation generation process..."
    
    check_dependencies
    setup_environment
    
    local success_count
    generate_all_formats
    success_count=$?

    # Copy install script to docs
    copy_install_script

    # Generate man pages
    generate_man_pages
    
    # Create version.json file
    create_version_json
    
    # Summary
    if [ "$success_count" -eq 5 ]; then  # Updated to check for 5 formats
        log "success" "All documentation formats generated successfully"
        log "info" "Documentation available in: $OUTPUT_DIR"
    else
        log "error" "Generated $success_count out of 5 formats"  # Updated message
        exit 1
    fi
}

# Execute main function
main
