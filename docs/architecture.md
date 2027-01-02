# Project layout

## Repository

| Path | Contents |
| ---- | -------- |
| `Packages/ZoomiesCore/` | Logic without AppKit: tempo, metrics, runners, limits, external IP, settings. All unit tests live here. |
| `Zoomies/` | The macOS app. |
| `art/` | Runner frames as text grids and the icon source. |
| `desktop/` | Go port for the Windows notification area, in progress. Its cat frames are in `art/tray/`. |
| `scripts/` | Build, check and picture scripts. Their tests are in `scripts/tests/`. |
| `docs/` | Formats, pictures, videos and this page. |
| `website/` | Static project page. |
| `video/` | Remotion project for the demo video. |

## App

| Folder | Responsibility |
| ------ | -------------- |
| `Zoomies/App/` | Entry point, app delegate and dependency wiring. |
| `Zoomies/StatusItem/` | The menu bar item and its animation. |
| `Zoomies/Menu/` | The menu: structure, actions and refresh. |
| `Zoomies/Panel/` | The sections shown at the top of the menu: models, content builder and views. |
| `Zoomies/Settings/` | Settings window, view, model and storage. |
| `Zoomies/Services/` | System probes, file watching and other side effects. |
| `Zoomies/Support/` | Localized names and messages. |
| `Zoomies/Demo/` | Debug-only demo data and picture capture. CI checks that none of it reaches Release. |

`project.yml` includes the whole `Zoomies/` folder. After adding or moving a file, run `xcodegen generate` and commit
`Zoomies.xcodeproj`.

## Releases

See [releasing.md](releasing.md).

## Pictures and videos

Run every command from the repository root.

| Output | Command |
| ------ | ------- |
| Screenshots and GIF in `docs/images/` | `scripts/demo-images.sh` |
| `website/runner-data.js` from `art/runners/` | `scripts/build-website-data.py` |
| `docs/media/zoomies-demo.mp4` | `npm --prefix video install && npm --prefix video run render` |
| Poster of the demo video | `npm --prefix video run poster` |

The demo video uses the runner frames and the screenshots in `docs/images/`, so regenerate those first. Remotion has its
own [license terms](https://www.remotion.dev/license); check them before using the video project in a company.

## Website

```sh
python3 -m http.server 8731 --bind 127.0.0.1
```

Then open <http://127.0.0.1:8731/website/>. The page reads pictures and video from `docs/`, so serve the repository root,
not `website/`. The 3D cat loads Three.js from jsDelivr.

The 3D cat is built in the browser by `website/voxel-cat.js`: each filled pixel of a frame becomes a column of cubes,
deeper the farther the pixel is from the outline.

The page repeats the tempo curve of `ZoomiesCore` in `website/main.js`, and the video does the same in
`video/src/tempo.js`. Change them together with `TempoCurve`.

`docs/media/website-tour.mp4` and its GIF are a screen recording of this page made with the Playwright CLI
(`video-start`, `video-stop`). Record them again after changing the page.

## AI limits

See [ai-limits.md](ai-limits.md). Parsing lives in `ZoomiesCore/AILimits.swift`, account naming in
`LimitAccountPlan.swift`, their environment and command line in `LimitTools.swift`, and running the tools with a
deadline and an output limit in `LimitClients.swift` and `ToolProcess.swift`. `Zoomies/Services/LimitsService.swift` schedules the reads; `CodexLimitsReader.swift` and
`ClaudeUsageReader.swift` find the programs.

## Panel and animation

`ZoomiesCore/TopProcesses.swift` ranks processes by the processor time between two samples;
`Zoomies/Services/ProcessProbe.swift` takes the samples while the panel is open. `AnimationConditions` in
`ZoomiesCore/Animation.swift` decides which frame to show and how often to wake, including pause and Reduce motion.

## Network and processes

What runs and what goes to the network is listed in [privacy.md](privacy.md). CI runs
`scripts/check-network-and-processes.sh`, which fails when `URLSession` or `Process` appears in a file that the script
does not list.

## Tests

```sh
swift test --package-path Packages/ZoomiesCore
python3 -m unittest discover -s scripts/tests
```
