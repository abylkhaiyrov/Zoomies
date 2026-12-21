#!/bin/bash
# Installs the pinned XcodeGen release (checksum verified) and adds it to PATH on GitHub Actions.
# Pinned so that regenerating Zoomies.xcodeproj gives the same bytes locally and in CI.
set -euo pipefail

VERSION="2.49.1"
SHA256="85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b"
DEST="${1:-${RUNNER_TEMP:-/tmp}/xcodegen-$VERSION}"

mkdir -p "$DEST"
curl -fsSL -o "$DEST/xcodegen.zip" "https://github.com/yonaskolb/XcodeGen/releases/download/$VERSION/xcodegen.zip"
echo "$SHA256  $DEST/xcodegen.zip" | shasum -a 256 -c -
unzip -q -o "$DEST/xcodegen.zip" -d "$DEST"
"$DEST/xcodegen/bin/xcodegen" --version
if [ -n "${GITHUB_PATH:-}" ]; then echo "$DEST/xcodegen/bin" >> "$GITHUB_PATH"; fi
