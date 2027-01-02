# Changelog

All notable changes to Zoomies are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses [semantic versioning](https://semver.org/).

## [Unreleased]

## [1.4.0] - 2027-01-02

### Added
- The Processor section shows the three processes using the most processor time, as a share of the whole Mac. They are
  read only while the panel is open; processes of other users are not visible and are left out.
- With **Reduce motion** turned on in macOS the runner rests, the percentage keeps updating, and no restart is needed.
- The first time you turn on Codex or Claude limits, Zoomies shows the program it found, the exact command, how often it
  runs and who it contacts, and stays off unless you agree. Settings show the program in use.
- Release zips carry a build provenance attestation that `gh attestation verify` checks.
- The release workflow can sign with a Developer ID and notarize; without the secrets it signs ad hoc as before.
- [docs/privacy.md](docs/privacy.md) lists every program, address and moment of network access; CI fails when network
  access or a child process appears outside the listed files.

### Changed
- The cat runs with a new 8-frame cycle: both front legs are visible in every frame, reach forward in flight and land
  one after the other, the hind legs land apart, and the back stays nearly level. The @1x frames are drawn separately.
- Codex now receives only a short list of environment variables (the proxy variables among them) instead of everything
  Zoomies was started with. `CODEX_HOME` is set only for an added account folder, as before.

### Fixed
- The horse legs in frames 5 and 6 have the same thickness as in the other frames.
- The horse keeps its tail through the whole cycle.
- The first dog frame has the same size as the others.
- The install steps name the right way to open the app: **Open Anyway** on macOS 15 and newer, right-click on macOS 14.

## [1.3.1] - 2026-12-29

### Changed
- The release workflow runs the tests before it builds.
- The project page checks the integrity of the Three.js files it loads.

### Fixed
- Reading AI limits can no longer hang when `codex` or `claude` ignores the request to stop, and their output is
  limited in size.
- Editing a frame or the manifest of your own runner in place now updates the runner without a restart.
- Closing the panel while the external IP is loading no longer allows a new request before 5 minutes have passed.
- A limit account no longer shows the reading of a removed folder with the same name.

## [1.3.0] - 2026-12-28

### Added
- AI Limits panel section: Codex and Claude Code usage for several accounts, with reset times.
- A limit can be the speed source.

## [1.2.0] - 2026-12-28

### Added
- Settings show the runners as animated cards, and moving a speed slider previews the tempo.
- Project page in `website/` with a load slider and a 3D voxel cat.
- Demo video made with Remotion and a recorded tour of the project page in `docs/media/`.
- `docs/architecture.md` describes the project layout.

### Changed
- Redesigned panel: each section has an icon, a large value and a graph or usage bar, separated by hairlines.
- Menu: Runner and Speed Source show the current choice; less frequent actions moved into a More submenu.
- Settings are grouped into Runner, Frame duration and General.
- App sources are grouped into `Menu`, `Panel`, `Settings` and `Support` folders.

## [1.1.0] - 2026-12-22

### Added
- Redrawn runners: 8-frame cycles for the cat, dog and horse built from Eadweard Muybridge's photographs, with idle
  poses and separate @1x frames. Each runner can set its own tempo (`speedFactor`).
- Tempo follows the load on a perception curve and changes smoothly; below 2 % the runner rests.
- Network: connection type, a 60-second download graph, an explicit "No connection" state, and an optional external IP
  (Settings → Show External IP, off by default; one HTTPS request to api.ipify.org at most every 5 minutes while the
  panel is open).
- Runner format: optional `idle_N.png` and `@1x` frames; error codes instead of internal names in the log.
- My Metrics without data shows a hint and a "How to add a metric" button; the panel has larger values and the memory
  bar follows memory pressure.
- The speed range in Settings now means cycles per second of an 8-frame runner (defaults 0.5 to 3); the old default
  values are migrated.

### Changed
- The gap between the runner and the percentage is 4 pt.
- A broken runner shows one translated reason.
- The metric example script writes a fresh `updatedAt`, so it no longer shows as stale.

### Fixed
- When the metric used as the speed source disappears, the source switches to CPU and the panel says so.
- Launch at Login is disabled with a hint outside the Applications folder instead of showing an error alert.
- Changing the language starts the new instance only after the old one has quit.
- Tempo no longer changes in steps.
- Removed unused code and strings.

## [1.0.0] - 2026-12-21

### Added
- Animated runner in the menu bar whose speed follows CPU load, memory, or a custom metric.
- Three built-in runners (cat, dog, horse) and custom runners from
  `~/Library/Application Support/Zoomies/Runners`, picked up without a restart.
- Panel with Processor (and a 60-second graph), Memory, Storage, Battery, Network and My Metrics sections; the
  battery section is hidden on Macs without a battery.
- Custom metrics from JSON files in `~/Library/Application Support/Zoomies/Metrics`, with stale detection (`ttl`)
  and an error list in the menu.
- Settings window: runner, speed source, speed range, percentage text, launch at login, language.
- Automatic pause during sleep, display sleep and screen lock; frame rate capped in Low Power Mode.
- Interface in English, Russian, Spanish and Simplified Chinese.
- No network access and no telemetry: everything is read from the system and from your own files, and stays on the Mac.
- Built-in runners redrawn as original 10-frame gallop cycles.

[Unreleased]: https://github.com/abylkhaiyrov/Zoomies/compare/v1.4.0...HEAD
[1.4.0]: https://github.com/abylkhaiyrov/Zoomies/releases/tag/v1.4.0
[1.3.1]: https://github.com/abylkhaiyrov/Zoomies/releases/tag/v1.3.1
[1.3.0]: https://github.com/abylkhaiyrov/Zoomies/releases/tag/v1.3.0
[1.2.0]: https://github.com/abylkhaiyrov/Zoomies/releases/tag/v1.2.0
[1.1.0]: https://github.com/abylkhaiyrov/Zoomies/releases/tag/v1.1.0
[1.0.0]: https://github.com/abylkhaiyrov/Zoomies/releases/tag/v1.0.0
