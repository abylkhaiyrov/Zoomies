# Zoomies

[![CI](https://github.com/abylkhaiyrov/Zoomies/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/abylkhaiyrov/Zoomies/actions/workflows/ci.yml)
[![Latest release](https://img.shields.io/github/v/release/abylkhaiyrov/Zoomies?include_prereleases&label=release)](https://github.com/abylkhaiyrov/Zoomies/releases)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-lightgrey.svg)](#requirements)

A tiny menu bar runner for macOS: the harder your Mac works, the faster the cat runs. [Русская версия](README.ru.md)

![A cat running in the menu bar, speeding up from 5% to 100% load and back](docs/images/zoomies-running.gif)

## Features

- **Runners.** A cat, a dog and a horse, drawn for this project. The animation speed follows the CPU load, memory use
  or a metric of your own.
- **Metrics.** Click the runner for a panel with Processor (and a 60-second graph), Memory, Storage, Battery, Network
  and your own metrics. It refreshes once a second while open and costs nothing while closed.
- **Your own metrics.** Any script can write a small JSON file; Zoomies shows it and can even run the runner by it.
- **Your own runners.** Drop a folder of PNG frames into a folder and it appears in the menu without a restart.
- **Four languages.** English, Russian, Spanish and Simplified Chinese.
- **Auto-pause.** The animation stops during sleep, display sleep and while the screen is locked, and slows down in
  Low Power Mode.

## Screenshots

|                    Light                    |                    Dark                    |
| :-----------------------------------------: | :----------------------------------------: |
| ![Menu, light](docs/images/menu-en-light.png) | ![Menu, dark](docs/images/menu-en-dark.png) |

The three built-in runners in the menu bar (light and dark menu bars):

![Cat, dog and horse on a light menu bar](docs/images/menubar-runners-light.png)
![Cat, dog and horse on a dark menu bar](docs/images/menubar-runners-dark.png)

The screenshots are produced by the debug-only demo mode with made-up numbers (see [Build from source](#build-from-source)).

## Install

1. Download `Zoomies-vX.Y.Z.zip` from [Releases](https://github.com/abylkhaiyrov/Zoomies/releases) and unzip it.
2. Move `Zoomies.app` to `/Applications`.
3. Open it. Zoomies is not notarized, so macOS warns about an unknown developer on the first launch. Right-click the
   app and choose **Open**, or remove the quarantine flag:

   ```sh
   xattr -dr com.apple.quarantine /Applications/Zoomies.app
   ```

   On macOS 15 and newer the right-click shortcut may be missing; use **System Settings → Privacy & Security → Open
   Anyway** or the command above.

The SHA-256 of every zip is in its release notes.

## Requirements

macOS 14 Sonoma or newer, Apple Silicon or Intel (the app is a universal binary).

## Custom runners

A runner is a folder with PNG frames (36 px tall, transparent background, 2 to 32 frames) and an optional
`manifest.json`:

```
~/Library/Application Support/Zoomies/Runners/fox/
  manifest.json
  frame_0.png  frame_1.png  …  frame_N.png
```

```json
{
  "id": "fox",
  "name": { "en": "Fox", "ru": "Лиса", "es": "Zorro", "zh-Hans": "狐狸" },
  "template": true,
  "speedFactor": 1.0,
  "author": "you"
}
```

`template: true` lets the system recolour black frames for light and dark menu bars. Full format and limits:
[docs/runner-format.md](docs/runner-format.md).

## Custom metrics

A script writes a JSON file into `~/Library/Application Support/Zoomies/Metrics/`; Zoomies watches the folder and only
reads the files (it never runs scripts). The schema is [schemas/metrics.schema.json](schemas/metrics.schema.json):

```json
{
  "schemaVersion": 1,
  "metrics": [
    {
      "id": "build-queue",
      "title": "Build queue",
      "value": 4,
      "max": 10,
      "unit": "jobs",
      "level": "normal",
      "updatedAt": "2026-12-21T12:00:00+05:00",
      "ttl": 600
    }
  ]
}
```

`id` and `title` are required; `max` lets the metric drive the runner (load = `value / max`); `level` is `normal`,
`warning` or `critical`; a metric older than `ttl` seconds is shown greyed out.

An example script that reports disk usage, run every minute by launchd (`~/bin/zoomies-disk.sh`):

```sh
#!/bin/bash
set -euo pipefail
DIR="$HOME/Library/Application Support/Zoomies/Metrics"
mkdir -p "$DIR"
used=$(df -k / | awk 'NR == 2 { gsub("%", "", $5); print $5 }')
tmp="$DIR/.disk.tmp"
printf '{"schemaVersion":1,"metrics":[{"id":"disk-used","title":"Disk used","value":%s,"max":100,"unit":"%%","ttl":300}]}\n' "$used" > "$tmp"
mv "$tmp" "$DIR/disk.json"
```

`~/Library/LaunchAgents/com.example.zoomies-disk.plist`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>com.example.zoomies-disk</string>
  <key>ProgramArguments</key>
  <array><string>/bin/bash</string><string>/Users/YOU/bin/zoomies-disk.sh</string></array>
  <key>StartInterval</key><integer>60</integer>
  <key>RunAtLoad</key><true/>
</dict>
</plist>
```

```sh
chmod +x ~/bin/zoomies-disk.sh
launchctl load ~/Library/LaunchAgents/com.example.zoomies-disk.plist
```

More (levels, stale metrics, safe writes): [docs/metrics-format.md](docs/metrics-format.md).

## Privacy

Zoomies makes no network connections and has no telemetry or analytics. Everything it shows is read locally: system
counters (CPU, memory, disk, battery, network interface byte counters) and the files in its own folder. Nothing leaves
your Mac. The code is small enough to check this yourself.

## Performance

Measured on an Apple M2 Pro, macOS 26, Release build, with `proc_pid_rusage`:

| Metric                                      | Result                          | Target     |
| ------------------------------------------- | ------------------------------- | ---------- |
| CPU, idle system                            | 0.20–0.30 %                     | ≤ 0.3 %    |
| CPU, system under load (runner at full speed) | 0.6 %                         | ≤ 1 %      |
| Wake-ups, idle                              | 6.4–7.0 per second              | ≤ 8        |
| Wake-ups, screen locked (paused)            | 0.1 per second                  | —          |
| Memory footprint                            | 12.5 MB                         | ≤ 25 MB    |
| Memory growth over 1 hour                   | +0.06 MB (12.53 → 12.59)                  | ≤ 2 MB/24 h |
| Leaks reported by `leaks`                   | 0 of its own; 3 system XPC cycles (14 KB), not growing                      | 0 from Zoomies |
| App size / universal binary / zip           | 1.25 MB / 1.11 MB / 0.55 MB     | ≤ 5 MB     |

## Known limitations

- **Several displays.** The menu bar can be light on one display and dark on another when the wallpapers differ.
  Zoomies picks the icon colour from the menu bar appearance the system reports for its status item, so on the other
  display the icon may have lower contrast.
- **Not notarized.** See [Install](#install) for the first launch.
- **`leaks` reports system objects.** On macOS 26 `leaks` lists about 290 small leaks (14 KB, constant over time) in the system's own `com.apple.linkd.autoShortcut` XPC connections created by AppKit; none come from Zoomies code.

## Build from source

Requires Xcode 26.6 or newer (the version CI uses; the deployment target is macOS 14).

```sh
git clone https://github.com/abylkhaiyrov/Zoomies.git
cd Zoomies
xcodebuild -project Zoomies.xcodeproj -scheme Zoomies -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build build
open build/Build/Products/Release/Zoomies.app
```

`Zoomies.xcodeproj` is generated from [`project.yml`](project.yml) with [XcodeGen](https://github.com/yonaskolb/XcodeGen).
Edit `project.yml`, never the `.pbxproj` by hand, and regenerate (CI fails if the project is out of sync):

```sh
brew install xcodegen     # CI pins 2.49.1: scripts/install-xcodegen.sh
xcodegen generate
```

Tests for the logic layer: `cd Packages/ZoomiesCore && swift test`.

Debug builds understand `--demo`: made-up metric values, IP `192.168.1.10` and an example custom metric, with the
real preferences and files untouched. `scripts/demo-images.sh` uses it to regenerate `docs/images/`. The demo code is
compiled out of Release builds, and CI checks that.

Logs are in Console.app under the subsystem `com.abylkhaiyrov.zoomies`. Auto-pause appears in the `engine` category as
`paused: screenLocked` (or `systemSleep`, `displaySleep`) and `resumed`.

## License

[MIT](LICENSE). The cat, dog and horse frames are original artwork made for this project.
