# Zoomies

A tiny menu bar runner for macOS. A cat (or dog, or horse) runs in your menu bar, and the faster your Mac works, the
faster it runs. Click it to see CPU, memory, disk and battery, plus metrics of your own.

[Русская версия](README.ru.md)

- Native Swift/AppKit, no third-party dependencies, no network access, no telemetry.
- Light on resources: one frame timer and one poll timer, both with leeway; frames are decoded once; everything pauses
  during sleep and while the screen is locked.
- Extensible without rebuilding: add your own [runners](docs/runner-format.md) and
  [metrics](docs/metrics-format.md) by dropping files into a folder.
- English, Russian, Spanish and Simplified Chinese.

Requires macOS 14 Sonoma or newer (Apple Silicon and Intel).

## Install

1. Download `Zoomies-vX.Y.Z.zip` from [Releases](https://github.com/abylkhaiyrov/Zoomies/releases) and unzip it.
2. Move `Zoomies.app` to `/Applications` and open it.

Zoomies is not notarized, so macOS warns about an unknown developer the first time. Either right-click the app and
choose **Open**, or remove the quarantine flag:

```sh
xattr -dr com.apple.quarantine /Applications/Zoomies.app
```

## Use

Click the runner to open the panel. Its sections refresh once a second while the panel is open and cost nothing when it is closed:

| Section    | Shows                                                                                          |
| ---------- | ---------------------------------------------------------------------------------------------- |
| Processor  | Total load, system / user / free, and a 60-second graph                                        |
| Memory     | Used share, memory pressure, app, wired and compressed memory                                  |
| Storage    | Used share and used / total                                                                    |
| Battery    | Charge, status, power source, maximum capacity, cycles, temperature (hidden without a battery) |
| Network    | Interface, local IP, download and upload speed (read from interface counters, no requests)     |
| My Metrics | Your own metrics from JSON files, with an **Errors** list if any file is broken                |

Below the sections: **Runner**, **Speed Source**, **Show Percentage**, **Settings…**, **Open Zoomies Folder**,
**Open Activity Monitor**, **Launch at Login**, **About**, **Report a Problem** and **Quit**. Sections can be reached with the
arrow keys and open Activity Monitor (or the Zoomies folder for My Metrics) on Return.

## Add a runner

Put a folder with PNG frames (36 px tall) and an optional `manifest.json` into
`~/Library/Application Support/Zoomies/Runners/`. It shows up in the menu immediately.
Details: [docs/runner-format.md](docs/runner-format.md).

## Add a metric

Have a script write a JSON file into `~/Library/Application Support/Zoomies/Metrics/`:

```json
{
  "schemaVersion": 1,
  "metrics": [{ "id": "build-queue", "title": "Build queue", "value": 3, "max": 10 }]
}
```

Details, JSON Schema and a launchd example: [docs/metrics-format.md](docs/metrics-format.md).
Zoomies only reads these files; it never runs scripts.

## Build from source

Requires Xcode 26.6 or newer (the version CI uses; the deployment target is macOS 14).

```sh
git clone https://github.com/abylkhaiyrov/Zoomies.git
cd Zoomies
xcodebuild -project Zoomies.xcodeproj -scheme Zoomies -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build build
open build/Build/Products/Release/Zoomies.app
```

Tests for the logic layer (`ZoomiesCore`):

```sh
cd Packages/ZoomiesCore && swift test
```

Useful scripts: `scripts/render-runners.sh` (SVG → PNG frames), `scripts/check-size.sh` (size budget),
`scripts/check-translations.py` (all four languages translated), `scripts/check-coverage.py`,
`scripts/check-png-optimized.sh`.
Logs are in Console.app under the subsystem `com.abylkhaiyrov.zoomies`. Auto-pause shows up in the `engine`
category as `paused: screenLocked` (or `systemSleep`, `displaySleep`) and `resumed`.

## Regenerate the Xcode project

`Zoomies.xcodeproj` is generated from [`project.yml`](project.yml) with [XcodeGen](https://github.com/yonaskolb/XcodeGen).
Edit `project.yml` (for example to add a build setting), never the `.pbxproj` by hand. New source files inside
`Zoomies/` are picked up automatically.

```sh
brew install xcodegen      # CI pins 2.49.1: scripts/install-xcodegen.sh
xcodegen generate
```

CI regenerates the project and fails if it differs from the committed one, so commit the regenerated
`Zoomies.xcodeproj` together with your `project.yml` change.

## License

[MIT](LICENSE). The cat, dog and horse frames are original artwork made for this project.
