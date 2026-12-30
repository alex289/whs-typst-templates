#!/bin/bash
set -euo pipefail

# Create a GitHub release (<template>-v<version>) from HEAD for every template
# whose typst.toml version is on Typst Universe but has no release tag yet.
# Run by .github/workflows/release.yml. Needs the full history including tags,
# typst, and an authenticated gh.

TEMPLATES_REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=scripts/check-versions.sh
source "$TEMPLATES_REPO/scripts/check-versions.sh"
cd "$TEMPLATES_REPO"

head=$(git rev-parse HEAD)
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
released=false

for manifest in templates/*/typst.toml; do
  template="$(basename "$(dirname "$manifest")")"
  check_template "$template"
  version=$(get_version "$template")
  tag="$template-v$version"
  if git rev-parse --quiet --verify "refs/tags/$tag" >/dev/null; then
    info "$tag is already released"
    continue
  fi
  package="modern-whs-$template-$version"
  status=$(curl --silent --show-error --head --retry 3 --output /dev/null --write-out '%{http_code}' \
    "https://packages.typst.org/preview/$package.tar.gz")
  case "$status" in
    200) ;;
    404) warn "$package is not on Typst Universe yet, skipping"; continue ;;
    *) error "Typst Universe answered $status for $package"; exit 1 ;;
  esac
  OUT_DIR="$out" bash scripts/build-examples.sh "$template"
  bash scripts/release-notes.sh "$template" "$version" "$head" > "$out/$template.md"
  gh release create "$tag" "$out/$template.pdf" \
    --target "$head" \
    --title "modern-whs-$template $version" \
    --notes-file "$out/$template.md"
  info "Released $tag"
  released=true
done

# Fail so that a manual run that did nothing is not mistaken for a release.
if ! "$released"; then
  error "Nothing to release"
  exit 1
fi
