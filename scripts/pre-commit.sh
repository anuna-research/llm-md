#!/bin/bash

# Get list of staged .rkt files
files=$(git diff --cached --name-only --diff-filter=ACM | grep '\.rkt$')

if [ -n "$files" ]; then
  # Format each staged .rkt file
  for file in $files; do
    raco fmt -i "$file"
    # Re-stage the formatted file
    git add "$file"
  done
  echo "Formatted staged .rkt files"
fi

# Check if there are relevant changes in src/web directory
if echo "$STAGED_FILES" | grep -q "^src"; then
    echo "Changes detected in src/web/. Running unit tests..."
    
    # Run unit tests
    if ! raco test ./src; then
        echo "❌ Unit tests failed"
        exit 1
    fi
    echo "✅ All tests passed"
else
    echo "No changes in ./src - Skipping unit tests."
fi

exit 0
