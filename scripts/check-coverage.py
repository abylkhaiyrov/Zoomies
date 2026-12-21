#!/usr/bin/env python3
"""Fails if line coverage of ZoomiesCore sources is below the threshold (default 80 %).

Run after `swift test --enable-code-coverage` inside Packages/ZoomiesCore.
"""
import glob
import json
import sys

THRESHOLD = float(sys.argv[1]) if len(sys.argv) > 1 else 80.0
paths = glob.glob("Packages/ZoomiesCore/.build/**/codecov/ZoomiesCore.json", recursive=True)
if not paths:
    sys.exit("no coverage report found; run `swift test --enable-code-coverage` first")

with open(paths[0]) as handle:
    files = json.load(handle)["data"][0]["files"]

total = covered = 0
for entry in files:
    if "/Sources/ZoomiesCore/" in entry["filename"]:
        lines = entry["summary"]["lines"]
        total += lines["count"]
        covered += lines["covered"]

percent = 100 * covered / total if total else 0
print(f"ZoomiesCore line coverage: {percent:.1f}% (threshold {THRESHOLD:.0f}%)")
sys.exit(0 if percent >= THRESHOLD else 1)
