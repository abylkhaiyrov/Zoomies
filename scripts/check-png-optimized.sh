#!/bin/bash
# Fails if the committed PNGs could be noticeably smaller with `oxipng -o max --strip all`.
# Usage: scripts/check-png-optimized.sh [dir ...]   (default: built-in runner frames)
set -euo pipefail
cd "$(dirname "$0")/.."

command -v oxipng >/dev/null || { echo "oxipng not found (brew install oxipng)" >&2; exit 2; }
DIRS=("$@")
[ ${#DIRS[@]} -gt 0 ] || DIRS=(Zoomies/Resources/Runners)

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
# Names repeat across runners, so copy under unique names.
i=0
while IFS= read -r file; do i=$((i + 1)); cp "$file" "$TMP/$i.png"; done < <(find "${DIRS[@]}" -name '*.png')

total() { cat "$TMP"/*.png | wc -c | tr -d ' '; }
before=$(total)
oxipng -o max --strip all -q "$TMP"/*.png
after=$(total)
echo "PNG bytes: $before committed, $after optimized"
# Allow 2 % slack: other oxipng versions squeeze a few more bytes.
if [ $((before - after)) -gt $((before / 50)) ]; then
    echo "FAIL: PNGs are not optimized. Run scripts/render-runners.sh or oxipng -o max --strip all." >&2
    exit 1
fi
