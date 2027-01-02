# Zoomies

[![CI](https://github.com/abylkhaiyrov/Zoomies/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/abylkhaiyrov/Zoomies/actions/workflows/ci.yml)
[![Latest release](https://img.shields.io/github/v/release/abylkhaiyrov/Zoomies?include_prereleases&label=release)](https://github.com/abylkhaiyrov/Zoomies/releases)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-lightgrey.svg)](#requirements)

A pixel runner in your Mac's menu bar: the harder your Mac works, the faster it runs. [Русская версия](README.ru.md)

![A cat running in the menu bar, speeding up from 5% to 100% load and back](docs/images/zoomies-running.gif)

## Video

[Watch the 20-second demo](docs/media/zoomies-demo.mp4).

A tour of the [project page](website/index.html), which has a load slider and a 3D cat
([MP4](docs/media/website-tour.mp4)):

![A tour of the Zoomies project page](docs/media/website-tour.gif)

## Features

- **Three runners** (cat, dog, horse), drawn on a pixel grid; the dog and the horse follow Muybridge's photographs.
  Each has its own tempo.
- **Honest speed.** The tempo follows the load on a perception curve and eases in and out; below 2 % the runner sits.
- **A panel** with Processor (a 60-second graph and the three busiest processes of your account), Memory, Storage,
  Battery and Network, refreshed once a second only while it is open.
- **AI limits** for Codex and Claude Code, several accounts side by side, with reset times. A limit can also drive the
  runner's speed. See [AI limits](docs/ai-limits.md).
- **Your own metrics** from small JSON files, and your own runners from folders of PNG frames, picked up without a restart.
- **Four languages:** English, Russian, Spanish, Simplified Chinese.
- **Auto-pause** during sleep and while the screen is locked.
- **Reduce motion** of macOS is respected: the runner rests and the percentage keeps updating.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/menu-en-dark.png">
  <img alt="The Zoomies panel" src="docs/images/menu-en-light.png" width="380">
</picture>

## Install

1. Download `Zoomies-vX.Y.Z.zip` from [Releases](https://github.com/abylkhaiyrov/Zoomies/releases) and unzip it.
2. Move `Zoomies.app` to `/Applications`.
3. Open it. Zoomies is not notarized, so macOS blocks the first launch:
   - macOS 15 and newer: try to open it, then go to **System Settings → Privacy & Security** and click **Open Anyway**.
   - macOS 14: right-click the app and choose **Open**.
   - Or run `xattr -dr com.apple.quarantine /Applications/Zoomies.app`.

Requires macOS 14 or newer, Apple Silicon or Intel. The SHA-256 of each zip is in its release notes.

Releases newer than 1.3.1 also carry a build provenance attestation. With the [GitHub CLI](https://cli.github.com) you
can check that a zip was built by this repository:

```sh
gh attestation verify Zoomies-vX.Y.Z.zip --repo abylkhaiyrov/Zoomies
```

## Your own runners and metrics

A runner is a folder of 36 px PNG frames (plus optional idle and @1x frames) in
`~/Library/Application Support/Zoomies/Runners/`. A metric is a JSON file in
`~/Library/Application Support/Zoomies/Metrics/`. Zoomies only reads these files and never runs scripts. Formats:
[runners](docs/runner-format.md), [metrics](docs/metrics-format.md) and its [schema](schemas/metrics.schema.json).

A script that reports disk usage (`docs/examples/disk-metric.sh`); run it once to see the metric in the panel, or let
launchd run it every minute with [this plist](docs/examples/com.example.zoomies-disk.plist):

```sh
#!/bin/bash
set -euo pipefail
DIR="$HOME/Library/Application Support/Zoomies/Metrics"
mkdir -p "$DIR"
used=$(df -k / | awk 'NR == 2 { gsub("%", "", $5); print $5 }')
now=$(date +%Y-%m-%dT%H:%M:%S%z | sed -E 's/([+-][0-9]{2})([0-9]{2})$/\1:\2/')
tmp="$DIR/.disk.tmp"
printf '{"schemaVersion":1,"metrics":[{"id":"disk-used","title":"Disk used","value":%s,"max":100,"unit":"%%","updatedAt":"%s","ttl":300}]}\n' "$used" "$now" > "$tmp"
mv "$tmp" "$DIR/disk.json"
```

## Privacy

Zoomies reads system counters (CPU, memory, disk, battery, network byte counters), the names and processor time of your
processes while the panel is open, and the files in its own folder. It has no telemetry. Network access comes only from three optional settings, all off by default.

**Show Codex Limits** and **Show Claude Limits** run the `codex` and `claude` programs on your Mac, which ask OpenAI and
Anthropic for your limits with the sign-in they already have. Zoomies never sees the tokens.

**Show External IP** is in Settings. When you turn it on and open the panel, Zoomies sends one HTTPS request to `api.ipify.org` (at most every 5
minutes, 3-second timeout) and shows the address it returns. That service can see your external IP address, as every
website you visit does, and only while this setting is on. Nothing else leaves your Mac.

The first time you turn on a limits setting, Zoomies shows the program it found and the exact command, and stays off
unless you agree. Every setting, command and address: [docs/privacy.md](docs/privacy.md).

## Performance

Release build on an Apple M2 Pro, macOS 26, measured with `proc_pid_rusage`:

| Metric | Result |
| ------ | ------ |
| CPU, quiet system | 0.22 % |
| CPU, system under heavy load | 0.24 % |
| Wake-ups, quiet system / under load | 5.4 / 16.5 per second |
| Memory footprint | 12.3 MB |
| App / universal binary / zip | 1.35 MB / 1.20 MB / 0.61 MB |

## Known limitations

- On several displays the menu bar can be light on one and dark on another; the icon colour follows the menu bar the
  system reports for it, so contrast on the other display may be lower.
- `leaks` lists about 290 small leaks (14 KB, constant) in the system's own `com.apple.linkd.autoShortcut` XPC
  connections that AppKit creates; none come from Zoomies code.
- The busiest processes in the panel are only your own. An app without administrator rights cannot read the processor
  time of other users' processes, so system services such as `WindowServer` are not listed. The shares are of the whole
  Mac; Activity Monitor counts one core as 100 %.

## Build from source

Requires Xcode 26.6 or newer. The project is generated from [`project.yml`](project.yml) with
[XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`, then `xcodegen generate`).

```sh
git clone https://github.com/abylkhaiyrov/Zoomies.git
cd Zoomies
xcodebuild -project Zoomies.xcodeproj -scheme Zoomies -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build build
open build/Build/Products/Release/Zoomies.app
```

Tests: `cd Packages/ZoomiesCore && swift test`. Debug builds accept `--demo` (made-up values, nothing real is read or
written); `scripts/demo-images.sh` uses it for the pictures in `docs/images/`. The runner art is described in
[docs/runner-art.md](docs/runner-art.md). The folders, the project page and the video are
described in [docs/architecture.md](docs/architecture.md).

## License

[MIT](LICENSE). The runner frames are original pixel drawings; the dog and horse poses follow Eadweard
Muybridge's public-domain photographs.
