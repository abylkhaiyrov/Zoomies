# Runner format

A runner is a folder of PNG frames with an optional `manifest.json`. Built-in runners live in
`Zoomies.app/Contents/Resources/Runners/<id>/`. Your own go to

```
~/Library/Application Support/Zoomies/Runners/<id>/
```

Zoomies watches this folder: add, change or delete a runner and the menu updates without a restart. A user runner
with the same `id` as a built-in one replaces it. If the selected runner disappears, Zoomies switches back to `cat`.

```
horse/
  manifest.json
  frame_0.png … frame_N.png
```

## manifest.json

```json
{
  "id": "horse",
  "name": { "en": "Horse", "ru": "Лошадь", "es": "Caballo", "zh-Hans": "马" },
  "template": true,
  "speedFactor": 1.0,
  "author": "abylkhaiyrov"
}
```

| Field         | Type                | Default     | Meaning                                                                                                   |
| ------------- | ------------------- | ----------- | --------------------------------------------------------------------------------------------------------- |
| `id`          | string              | folder name | Unique key. Letters, digits, `-` and `_`, up to 64 characters.                                            |
| `name`        | string or object    | folder name | Menu title. An object maps language codes to names; if the language is missing, `en`, then the first one. |
| `template`    | bool                | `true`      | `true`: the system recolours frames for light/dark menu bars. `false`: frames keep their colours.         |
| `speedFactor` | number, 0.25 – 4    | `1.0`       | Multiplier for animation speed (use more than 1 for long animation cycles).                               |
| `author`      | string              | none        | Who made the frames.                                                                                      |

## Frames

- PNG with a transparent background, **36 px tall** (18 pt at @2x), **10–100 px wide**; all frames the same size.
- 2 to 32 frames, played in order of the number at the end of the file name (`frame_2.png` before `frame_10.png`).
- For `template: true` use black with transparency.
- One file ≤ 64 KB, the whole runner ≤ 50 KB. Compress losslessly: `oxipng -o max --strip all *.png`.
- Symbolic links that point outside `~/Library/Application Support/Zoomies/` are ignored.

A runner that breaks these rules is not loaded: it appears greyed out in the **Runner** menu and the reason is shown in
its tooltip. The same messages are written to the log (subsystem `com.abylkhaiyrov.zoomies`, category `runners`).

## Drawing the built-in runners

The sources are SVG files in `art/runners/<id>/`. Edit a frame and run

```sh
scripts/render-runners.sh
```

to render PNGs at 36 px height into `Zoomies/Resources/Runners/` (and recompress them when `oxipng` is installed).
