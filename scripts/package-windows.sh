#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

ARCH=${1:-amd64}
VERSION=${VERSION:-0.1.0-dev.$(git rev-parse --short HEAD)}
OUT=$PWD/build/windows
STAGE=$OUT/zoomies-windows-$ARCH
ZIP=$STAGE.zip

rm -rf "$STAGE" "$ZIP"
mkdir -p "$STAGE"
CGO_ENABLED=0 GOOS=windows GOARCH=$ARCH go build -C desktop -trimpath \
    -ldflags "-s -w -H windowsgui -X main.version=$VERSION" -o "$STAGE/zoomies.exe" ./cmd/zoomies
awk '{ sub(/\r$/, ""); printf "%s\r\n", $0 }' desktop/packaging/windows/report.bat > "$STAGE/report.bat"
{
    printf '\xEF\xBB\xBF'
    awk '{ sub(/\r$/, ""); printf "%s\r\n", $0 }' desktop/packaging/windows/README.txt
} > "$STAGE/README.txt"
(cd "$STAGE" && zip -q -X "$ZIP" zoomies.exe report.bat README.txt)
echo "$ZIP"
