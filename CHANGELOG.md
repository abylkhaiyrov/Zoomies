# Changelog

All notable changes to Zoomies are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses [semantic versioning](https://semver.org/).

## [Unreleased]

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

[Unreleased]: https://github.com/abylkhaiyrov/Zoomies/compare/v1.0.0...HEAD
[1.0.0]: https://github.com/abylkhaiyrov/Zoomies/releases/tag/v1.0.0
