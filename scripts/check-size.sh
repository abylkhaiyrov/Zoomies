#!/bin/bash
# Fails if a built Zoomies.app exceeds the size budget. Usage: scripts/check-size.sh path/to/Zoomies.app [path/to/Zoomies.zip]
set -euo pipefail

APP="${1:?usage: check-size.sh Zoomies.app [Zoomies.zip]}"
ZIP="${2:-}"
KB=1024
MB=$((1024 * 1024))

bytes() { find "$1" -type f -exec stat -f %z {} + | awk '{ s += $1 } END { print s + 0 }'; }
fail=0
check() { # name actual limit
    local pretty
    pretty=$(awk -v b="$2" 'BEGIN { printf "%.2f MB", b / 1048576 }')
    if [ "$2" -gt "$3" ]; then
        echo "FAIL  $1: $pretty > limit $(awk -v b="$3" 'BEGIN { printf "%.2f MB", b / 1048576 }')"
        fail=1
    else
        echo "ok    $1: $pretty"
    fi
}

check "Zoomies.app" "$(bytes "$APP")" $((5 * MB))
check "binary" "$(stat -f %z "$APP/Contents/MacOS/Zoomies")" $((3 * MB))
check "built-in runners" "$(bytes "$APP/Contents/Resources/Runners")" $((150 * KB))
ICON="$(find "$APP/Contents/Resources" -name 'AppIcon.icns' | head -n 1)"
if [ -n "$ICON" ]; then check "app icon" "$(stat -f %z "$ICON")" $((300 * KB)); fi
if [ -n "$ZIP" ]; then check "release zip" "$(stat -f %z "$ZIP")" $((2 * MB)); fi

lipo -info "$APP/Contents/MacOS/Zoomies"
exit $fail
