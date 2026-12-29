#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

hits=$(grep -rnE '^[[:space:]]*(//|/\*)' --include='*.swift' --exclude-dir=.build Packages Zoomies scripts \
    | grep -v '^Packages/ZoomiesCore/Package.swift:1:// swift-tools-version:' || true)

if [ -n "$hits" ]; then
    echo "$hits"
    echo "FAIL: comments are not allowed in .swift files" >&2
    exit 1
fi
echo "ok: no comments in .swift files"
