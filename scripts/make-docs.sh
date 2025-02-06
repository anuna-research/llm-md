#!/bin/bash

# Name: generate-docs.sh
# Description: Documentation generator for multiple formats

# Configuration
SCRIBBLE_SOURCE="scribblings/index.scrbl"
OUTPUT_DIR="docs"
DOC_NAME="llm-md"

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
    local total_formats=4
    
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
    
    return $success_count
}

main() {
    log "info" "Starting documentation generation process..."
    
    check_dependencies
    setup_environment
    
    local success_count
    generate_all_formats
    success_count=$?
    
    # Summary
    if [ "$success_count" -eq 4 ]; then
        log "success" "All documentation formats generated successfully"
        log "info" "Documentation available in: $OUTPUT_DIR"
    else
        log "error" "Generated $success_count out of 4 formats"
        exit 1
    fi
}

# Execute main function
main
