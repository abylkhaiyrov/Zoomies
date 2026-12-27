#!/usr/bin/env python3
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RUNNERS = ("cat", "dog", "horse")


def grid(path):
    return [line for line in path.read_text(encoding="utf-8").splitlines() if line]


def crop(frames):
    cells = [(x, y) for frame in frames for y, row in enumerate(frame) for x, cell in enumerate(row) if cell == "#"]
    left, right = min(x for x, _ in cells), max(x for x, _ in cells) + 1
    top, bottom = min(y for _, y in cells), max(y for _, y in cells) + 1
    return [[row[left:right] for row in frame[top:bottom]] for frame in frames]


def frames(runner):
    folder = ROOT / "art" / "runners" / runner
    run = [grid(folder / f"frame_{index}.txt") for index in range(8)]
    idle = [grid(folder / f"idle_{index}.txt") for index in range(2)]
    cropped = crop(run + idle)
    return {"run": cropped[: len(run)], "idle": cropped[len(run) :]}


def main():
    data = {runner: frames(runner) for runner in RUNNERS}
    target = ROOT / "website" / "runner-data.js"
    target.write_text(f"export const runners = {json.dumps(data, separators=(',', ':'))};\n", encoding="utf-8")
    print(f"wrote {target.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
