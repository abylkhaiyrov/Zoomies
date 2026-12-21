#!/bin/bash
# SVG sources (art/runners/<id>/frame_N.svg) -> PNG frames (Zoomies/Resources/Runners/<id>/), 36 px tall,
# losslessly recompressed with oxipng when it is installed (brew install oxipng).
set -euo pipefail
cd "$(dirname "$0")/.."

OUT=Zoomies/Resources/Runners
swift scripts/render-runners.swift art/runners "$OUT"

if command -v oxipng >/dev/null 2>&1; then
    oxipng -o max --strip all -q "$OUT"/*/*.png
else
    echo "warning: oxipng not found, PNGs are not recompressed (brew install oxipng)" >&2
fi

du -sk "$OUT"/* | sed 's/^/KB  /'
