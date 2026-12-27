#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

OUT=${1:-docs/images}
BUILD=${BUILD_DIR:-build/demo}
FRAMES=$(mktemp -d)
trap 'rm -rf "$FRAMES"' EXIT

xcodebuild -project Zoomies.xcodeproj -scheme Zoomies -configuration Debug -derivedDataPath "$BUILD" build \
    | grep -E "error|BUILD" || true
BINARY="$BUILD/Build/Products/Debug/Zoomies.app/Contents/MacOS/Zoomies"
mkdir -p "$OUT"

capture() {
    "$BINARY" --demo --out "$FRAMES" "$@" -ApplePersistenceIgnoreState YES >/dev/null 2>&1 &
    local pid=$!
    for _ in $(seq 60); do
        kill -0 "$pid" 2>/dev/null || break
        sleep 0.5
    done
    if kill -0 "$pid" 2>/dev/null; then
        kill "$pid"
        echo "capture timed out: $*" >&2
        exit 1
    fi
}

for pair in en:en_US ru:ru_RU; do
    language=${pair%%:*}
    locale=${pair##*:}
    for appearance in light dark; do
        name="menu-$language-$appearance"
        capture --capture menu --name "$name" --appearance "$appearance" -AppleLanguages "($language)" \
            -AppleLocale "$locale"
        cp "$FRAMES/$name.png" "$OUT/$name.png"
    done
done

for appearance in light dark; do
    name="menubar-runners-$appearance"
    capture --capture closeup --name "$name" --appearance "$appearance"
    cp "$FRAMES/$name.png" "$OUT/$name.png"
done

capture --capture settings --name settings --appearance dark -AppleLanguages "(en)" -AppleLocale en_US
cp "$FRAMES/settings.png" "$OUT/settings.png"

capture --capture gif --name run --runner cat --appearance dark
ffmpeg -v error -y -framerate 25 -i "$FRAMES/run/frame_%04d.png" \
    -vf "split[a][b];[a]palettegen=max_colors=24:stats_mode=diff[p];[b][p]paletteuse=dither=none" \
    -loop 0 "$OUT/zoomies-running.gif"

if command -v oxipng >/dev/null 2>&1; then
    oxipng -o max --strip all -q "$OUT"/*.png
else
    echo "warning: oxipng not found" >&2
fi

ls -l "$OUT"
