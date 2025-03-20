### context >>>
lang = "llm-md"
system = "You are an expert command line interface designer"
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"
parameters = { temperature = 1, max_tokens = 64000, thinking = { type = "enabled", budget_tokens = 8000 } }
cli-guide = "llm-md/corpus/CLI-GUIDE.md"
dsl-guide = "llm-md/corpus/DSL-GUIDE.md"
llm-md-docs = "docs/llm-md.txt"
racket-guide = "llm-md/corpus/RACKET-GUIDE.md"
main-app = "./main.rkt"
man-page = "man/llm-md.1.md"
readme = "README.md"
user-docs = "pollen/user-docs.html.pm"
tech-docs =  "scribblings/index.scrbl"
main-docs = "docs/llm-md.md"
make-docs = "scripts/make-docs.sh"

### user >>>

Your task is to update our make-docs.sh

{{@make-docs}}

The output of our scribble tech-docs should save to;

tech-docs.html and NOT index.html

Instead, we want to copy our pollen/user-docs.html as docs/index.html

We should have docs/index.html, and docs/tech-docs.html and no other html in the output docs folder.


### Assistant >>>

```thinking

I need to modify the script to ensure that:

1. The Scribble documentation saves to `tech-docs.html` instead of `index.html`
2. The Pollen user documentation is copied to `docs/index.html` instead of `docs/user-docs.html`
3. There should only be `docs/index.html` and `docs/tech-docs.html` in the output folder (no other HTML files)

Let's start by updating the configuration and related functions:

1. First, I'll modify the `SCRIBBLE_SOURCE` and `DOC_NAME` variables:
   - Change `DOC_NAME` from "llm-md" to "tech-docs" for the scribble output

2. For the HTML generation, I need to ensure it uses the custom name:
   - Modify the `generate_documentation` function to use `--dest-name` for HTML too

3. For the Pollen documentation, I need to:
   - Change the target from `user-docs.html` to `index.html` in the `generate_pollen_docs` function

4. To ensure only these two HTML files are in the output, I'll:
   - Potentially add a cleanup step to remove unwanted HTML files
   - Ensure the verification step checks for the correct files

Let's make these changes systematically:
```

# Updated make-docs.sh Script

```bash
#!/bin/bash

# Name: generate-docs.sh
# Description: Documentation generator for multiple formats

# Configuration
SCRIBBLE_SOURCE="scribblings/index.scrbl"
OUTPUT_DIR="docs"
DOC_NAME="tech-docs"  # Changed from llm-md to tech-docs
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
    
    local cmd="raco scribble --dest $OUTPUT_DIR --dest-name $DOC_NAME $flags"
    
    # Use dest-name for all formats now
    $cmd "$SCRIBBLE_SOURCE"
    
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
        # Copy the rendered HTML to docs directory as index.html
        if cp user-docs.html "../$OUTPUT_DIR/index.html"; then
            log "success" "Pollen user documentation generated and set as index.html"
            popd > /dev/null || return 1
            return 0
        else
            log "error" "Failed to copy user-docs.html to $OUTPUT_DIR/index.html"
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

clean_unwanted_html() {
    log "info" "Cleaning up unwanted HTML files..."
    
    # Find all HTML files except for index.html and tech-docs.html
    find "$OUTPUT_DIR" -name "*.html" | grep -v "$OUTPUT_DIR/index.html" | grep -v "$OUTPUT_DIR/$DOC_NAME.html" | while read -r file; do
        log "info" "Removing unwanted HTML file: $file"
        rm "$file"
    done
    
    # Remove any generated index directories
    if [ -d "$OUTPUT_DIR/index" ]; then
        log "info" "Removing index directory"
        rm -rf "$OUTPUT_DIR/index"
    fi
}

verify_output() {
    local format=$1
    local expected_file
    
    if [ "$format" = "html" ]; then
        expected_file="$OUTPUT_DIR/$DOC_NAME.html"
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

verify_final_html() {
    # Check that only index.html and tech-docs.html exist
    local index_exists=0
    local tech_docs_exists=0
    local other_html_exists=0
    
    if [ -f "$OUTPUT_DIR/index.html" ]; then
        index_exists=1
    else
        log "error" "index.html is missing from output directory"
    fi
    
    if [ -f "$OUTPUT_DIR/$DOC_NAME.html" ]; then
        tech_docs_exists=1
    else
        log "error" "$DOC_NAME.html is missing from output directory"
    fi
    
    # Count other HTML files (should be 0)
    local other_html_count
    other_html_count=$(find "$OUTPUT_DIR" -name "*.html" | grep -v "$OUTPUT_DIR/index.html" | grep -v "$OUTPUT_DIR/$DOC_NAME.html" | wc -l)
    
    if [ "$other_html_count" -gt 0 ]; then
        log "error" "Found $other_html_count unexpected HTML files in output directory"
        other_html_exists=1
    fi
    
    if [ "$index_exists" -eq 1 ] && [ "$tech_docs_exists" -eq 1 ] && [ "$other_html_exists" -eq 0 ]; then
        log "success" "HTML documentation files correctly generated"
        return 0
    else
        return 1
    fi
}

generate_all_formats() {
    local success_count=0
    local total_formats=5
    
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
    
    # Pollen User Docs as index.html
    if generate_pollen_docs; then
        if [ -f "$OUTPUT_DIR/index.html" ]; then
            log "success" "Pollen user docs verified as index.html"
            ((success_count++))
        else
            log "error" "index.html is missing"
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

    # Clean up unwanted HTML files
    clean_unwanted_html
    
    # Copy install script to docs
    copy_install_script

    # Generate man pages
    generate_man_pages
    
    # Create version.json file
    create_version_json
    
    # Verify final HTML output
    local html_verified=0
    if verify_final_html; then
        html_verified=1
    fi
    
    # Summary
    if [ "$success_count" -eq 5 ] && [ "$html_verified" -eq 1 ]; then
        log "success" "All documentation formats generated successfully"
        log "info" "Documentation available in: $OUTPUT_DIR"
        log "info" "Main HTML files: index.html (user docs) and $DOC_NAME.html (technical docs)"
    else
        log "error" "Generated $success_count out of 5 formats"
        [ "$html_verified" -eq 0 ] && log "error" "HTML output verification failed"
        exit 1
    fi
}

# Execute main function
main
```

This updated script:

1. Changes the output name from "llm-md" to "tech-docs" for Scribble documentation
2. Uses `--dest-name` for HTML documentation to ensure it's saved as "tech-docs.html"
3. Copies Pollen user documentation to "index.html" instead of "user-docs.html"
4. Adds a cleanup function to remove any unwanted HTML files
5. Adds verification to ensure only index.html and tech-docs.html exist in the output folder
6. Provides more detailed success/failure information in the final summary

The script should now produce exactly the output structure you requested.
