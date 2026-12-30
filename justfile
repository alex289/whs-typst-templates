# List available recipes
default:
    @just --list

# Format all Typst templates
fmt:
    typstyle -i templates

# Check Typst formatting without modifying files
fmt-check:
    typstyle --diff templates

# Check shell script syntax and run shellcheck when available
lint:
    bash -n sync.sh scripts/check-versions.sh scripts/build-examples.sh scripts/release-notes.sh scripts/release.sh
    @if command -v shellcheck >/dev/null 2>&1; then \
        shellcheck -x sync.sh scripts/check-versions.sh scripts/build-examples.sh scripts/release-notes.sh scripts/release.sh; \
    else \
        echo "shellcheck not installed (skipping)"; \
    fi

# Check that template manifests and example imports share the same version
versions:
    bash scripts/check-versions.sh

# Run sync and release script unit tests
test:
    python3 -m unittest discover -s tests -v

# Compile template examples into build/
build *templates:
    bash scripts/build-examples.sh {{templates}}

# Run all local checks (mirrors CI)
check: fmt-check lint versions test build

# Sync a template release to typst-packages
sync *args:
    ./sync.sh {{args}}

# Remove local build output
clean:
    rm -rf build
