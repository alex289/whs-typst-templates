#!/bin/bash
set -euo pipefail

# Print Markdown release notes for one template, listing only the changes that
# touched it since its previous release tag.
# Usage: scripts/release-notes.sh <template> <version> [ref]

TEMPLATES_REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=scripts/check-versions.sh
source "$TEMPLATES_REPO/scripts/check-versions.sh"

template="${1:?template required}"
version="${2:?version required}"
ref="${3:-HEAD}"

repository=$(get_package_value "$template" repository)
tag="$template-v$version"
previous=$(git -C "$TEMPLATES_REPO" describe --tags --abbrev=0 --match "$template-v*" "$ref^" 2>/dev/null || true)

printf 'Typst Universe: [modern-whs-%s](https://typst.app/universe/package/modern-whs-%s)\n\n' "$template" "$template"
if [ -z "$previous" ]; then
  printf 'Initial release.\n\n**Full Changelog**: %s/commits/%s\n' "$repository" "$tag"
  exit 0
fi

# First-parent history lists a merged pull request once instead of every commit in it.
changes=$(git -C "$TEMPLATES_REPO" log --first-parent --reverse --format='- %s (%h)' \
  --invert-grep --grep='^chore: bump modern-whs-' "$previous..$ref" -- "templates/$template")
printf '## Changes\n\n%s\n\n' "${changes:-- No template changes}"
printf '**Full Changelog**: %s/compare/%s...%s\n' "$repository" "$previous" "$tag"
