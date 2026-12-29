#!/bin/bash
set -euo pipefail

if [ $# -ne 4 ]; then
    echo "usage: scripts/soak.sh <Zoomies.app> <hours> <interval-seconds> <output-dir>" >&2
    exit 2
fi

APP=$1
HOURS=$2
INTERVAL=$3
OUT=$4
HERE=$(cd "$(dirname "$0")" && pwd)
DURATION=$(python3 -c 'import sys; print(int(float(sys.argv[1]) * 3600))' "$HOURS")

mkdir -p "$OUT"
swiftc -O "$HERE/soak-sampler.swift" -o "$OUT/soak-sampler"

RUN="$OUT/Zoomies.app"
rm -rf "$RUN"
ditto "$APP" "$RUN"
codesign --force --deep --options runtime --entitlements "$HERE/soak.entitlements" -s - "$RUN"

open -n "$RUN"
sleep 30
PID=$(pgrep -f "$RUN/Contents/MacOS/Zoomies" | head -n 1 || true)
if [ -z "$PID" ]; then
    echo "Zoomies did not start" >&2
    exit 1
fi
echo "pid $PID, $HOURS h, sample every $INTERVAL s, output $OUT"

caffeinate -i -w $$ &

leaks "$PID" > "$OUT/leaks-start.txt" 2>&1 || true
grep -E "^Process $PID: [0-9]+ leaks" "$OUT/leaks-start.txt" || true

"$OUT/soak-sampler" "$PID" "$INTERVAL" "$DURATION" "$OUT/soak.csv" || true

if kill -0 "$PID" 2>/dev/null; then
    leaks "$PID" > "$OUT/leaks-end.txt" 2>&1 || true
    grep -E "^Process $PID: [0-9]+ leaks" "$OUT/leaks-end.txt" || true
    kill "$PID"
else
    echo "Zoomies exited during the run" >&2
fi

python3 "$HERE/soak-summary.py" "$OUT/soak.csv"
