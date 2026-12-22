#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

THEME=${1:?usage: scripts/capture-menubar.sh <light|dark> [runner]}
RUNNER=${2:-cat}
OUT=${OUT_DIR:-docs/images}
BUILD=${BUILD_DIR:-build/demo}
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"; [ -n "${APP_PID:-}" ] && kill "$APP_PID" 2>/dev/null || true' EXIT

xcodebuild -project Zoomies.xcodeproj -scheme Zoomies -configuration Debug -derivedDataPath "$BUILD" build | grep -E "error|BUILD" || true
BINARY="$BUILD/Build/Products/Debug/Zoomies.app/Contents/MacOS/Zoomies"
mkdir -p "$OUT"

"$BINARY" --demo --ramp --runner "$RUNNER" --out "$WORK" --capture statusitem --name rect --hold 16 -AppleLanguages "(en)" >/dev/null 2>&1 &
APP_PID=$!
for _ in $(seq 40); do [ -f "$WORK/rect.txt" ] && break; sleep 0.5; done
RECT=$(cat "$WORK/rect.txt")
echo "status item at $RECT"

screencapture -x -R"$RECT" "$WORK/still.png"
screencapture -v -V 10 -R"$RECT" "$WORK/run.mov"

cp "$WORK/still.png" "$OUT/menubar-$RUNNER-$THEME.png"
ffmpeg -v error -y -i "$WORK/run.mov" -vf "fps=25,scale=iw*2:ih*2:flags=neighbor,split[a][b];[a]palettegen=max_colors=32:stats_mode=diff[p];[b][p]paletteuse=dither=none" -loop 0 "$OUT/menubar-$RUNNER-$THEME.gif"
if command -v oxipng >/dev/null 2>&1; then oxipng -o max --strip all -q "$OUT/menubar-$RUNNER-$THEME.png"; fi
ls -l "$OUT"/menubar-"$RUNNER"-"$THEME".*
