#!/usr/bin/env python3
import json
import os
import shutil
import struct
import subprocess
import sys
import zlib

ART = "art/runners"
OUT = "Zoomies/Resources/Runners"
FRAME_HEIGHT = 36
FRAME_HEIGHT_1X = 18


def read_grid(path):
    with open(path) as handle:
        rows = [line.rstrip("\n") for line in handle if line.strip()]
    width = len(rows[0])
    if any(len(row) != width for row in rows) or any(set(row) - {"#", "."} for row in rows):
        raise SystemExit(f"{path}: rows must be equal-length strings of # and .")
    return rows


def write_png(path, rows):
    width, height = len(rows[0]), len(rows)
    raw = bytearray()
    for row in rows:
        raw.append(0)
        for cell in row:
            raw += bytes((0, 0, 0, 255 if cell == "#" else 0))

    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    header = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as handle:
        handle.write(png)


def build(runner):
    source = os.path.join(ART, runner)
    target = os.path.join(OUT, runner)
    os.makedirs(target, exist_ok=True)
    for name in os.listdir(target):
        if name.endswith(".png"):
            os.remove(os.path.join(target, name))
    shutil.copyfile(os.path.join(source, "manifest.json"), os.path.join(target, "manifest.json"))
    widths = {}
    for name in sorted(os.listdir(source)):
        if not name.endswith(".txt"):
            continue
        rows = read_grid(os.path.join(source, name))
        is_1x = name.endswith("@1x.txt")
        expected = FRAME_HEIGHT_1X if is_1x else FRAME_HEIGHT
        if len(rows) != expected:
            raise SystemExit(f"{runner}/{name}: expected {expected} rows, found {len(rows)}")
        widths.setdefault(is_1x, set()).add(len(rows[0]))
        write_png(os.path.join(target, name[:-4] + ".png"), rows)
    for is_1x, found in widths.items():
        if len(found) != 1:
            raise SystemExit(f"{runner}: frames of one scale must share one width, found {sorted(found)}")
    if False in widths and True in widths and (min(widths[False]) + 1) // 2 != min(widths[True]):
        raise SystemExit(f"{runner}: @1x width must be half of the @2x width")
    frames = sum(1 for n in os.listdir(source) if n.startswith("frame_") and n.endswith(".txt") and "@" not in n)
    print(f"{runner}: {frames} frames, width {min(widths[False])} px")


def main():
    runners = sorted(entry for entry in os.listdir(ART) if os.path.isdir(os.path.join(ART, entry)))
    for runner in runners:
        build(runner)
    if shutil.which("oxipng"):
        pngs = [os.path.join(OUT, r, n) for r in runners for n in os.listdir(os.path.join(OUT, r)) if n.endswith(".png")]
        subprocess.run(["oxipng", "-o", "max", "--strip", "all", "-q", *pngs], check=True)
    else:
        print("warning: oxipng not found, PNGs are not recompressed", file=sys.stderr)
    for runner in runners:
        print(runner, sum(os.path.getsize(os.path.join(OUT, runner, n)) for n in os.listdir(os.path.join(OUT, runner))), "bytes")


if __name__ == "__main__":
    main()
