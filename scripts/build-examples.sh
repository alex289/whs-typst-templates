#!/bin/bash
set -euo pipefail

TEMPLATES_REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=scripts/check-versions.sh
source "$TEMPLATES_REPO/scripts/check-versions.sh"

out_dir="${OUT_DIR:-build}"
if [ -z "${TYPST_FONT_PATHS:-}" ] && [ -d "$TEMPLATES_REPO/fonts" ]; then
  export TYPST_FONT_PATHS="$TEMPLATES_REPO/fonts"
fi

templates=("$@")
if [ "${#templates[@]}" -eq 0 ]; then
  templates=(thesis assignment)
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$out_dir"

for t in "${templates[@]}"; do
  ver=$(get_version "$t")
  mkdir -p "$tmp/pkg/local/modern-whs-$t/$ver" "$tmp/ex/$t"
  cp -R "$TEMPLATES_REPO/templates/$t/." "$tmp/pkg/local/modern-whs-$t/$ver/"
  cp -R "$TEMPLATES_REPO/templates/$t/example/." "$tmp/ex/$t/"
  sed -E "s|@preview(/modern-whs-$t:)|@local\1|" "$TEMPLATES_REPO/templates/$t/example/main.typ" > "$tmp/ex/$t/main.typ"
  typst compile --package-path "$tmp/pkg" "$tmp/ex/$t/main.typ" "$out_dir/$t.pdf" \
    2>"$tmp/$t.log" || { cat "$tmp/$t.log" >&2; exit 1; }
  cat "$tmp/$t.log" >&2
  if grep -Eq '^warning:' "$tmp/$t.log"; then
    exit 1
  fi
done
