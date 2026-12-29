#!/bin/bash
set -euo pipefail

BINARY=${1:?usage: scripts/check-no-demo.sh <Zoomies.app>}/Contents/MacOS/Zoomies
FORBIDDEN=("192.168.1.10" "ZoomiesDemo" "DemoMode" "DemoCapture" "DemoData" "--demo" "zoomies.demo")

failed=0
for architecture in $(lipo -archs "$BINARY"); do
    thin=$(mktemp)
    text=$(mktemp)
    lipo -thin "$architecture" "$BINARY" -output "$thin"
    strings -a "$thin" > "$text"
    for word in "${FORBIDDEN[@]}"; do
        if grep -qF -- "$word" "$text"; then
            echo "FAIL: '$word' found in the $architecture slice" >&2
            failed=1
        fi
    done
    rm -f "$thin" "$text"
done
[ "$failed" -eq 0 ] && echo "ok: no demo-mode code in the Release binary"
exit "$failed"
