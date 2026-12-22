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
- Run frames: `frame_0.png … frame_N.png`, 2 to 32 frames, played in the order of the number at the end of the file
  name (`frame_2.png` before `frame_10.png`).
- Idle frames (optional): `idle_0.png … idle_N.png`, 1 to 8 frames of the same size. They are shown while the load is
  below 2 % (back to running at 3 %) and alternate about once a second. Without idle frames the runner keeps running
  slowly.
- @1x frames (optional): `frame_N@1x.png` and `idle_N@1x.png`, **18 px tall** and half as wide (rounded up). Used on
  displays that are not Retina. If you provide them, provide the whole set: every run frame and every idle frame.
- For `template: true` use black with transparency.
- One file ≤ 64 KB, the whole runner ≤ 100 KB. Compress losslessly: `oxipng -o max --strip all *.png`.
- Symbolic links that point outside `~/Library/Application Support/Zoomies/` are ignored.

A runner that breaks these rules is not loaded: it appears greyed out in the **Runner** menu and the first reason is
shown in its tooltip. The log (subsystem `com.abylkhaiyrov.zoomies`, category `runners`) holds the reason code, for
example `manifest-invalid` or `bad-height`.

## Speed

The animation tempo follows the load on a perception curve: the step between 5 % and 20 % feels as large as the step
between 50 % and 100 %. At 3 % a runner makes 0.5 cycles per second, at 100 % it makes 3 (a cycle is one pass through
all run frames). `speedFactor` scales both ends, so different runners can have different tempos: the built-in dog uses
0.7 and the horse 0.85 because their strides look frantic at the full speed of the cat. Tempo changes are smoothed over
about a third of a second.

## Drawing the built-in runners

The frames are pixel grids in `art/runners/<id>/*.txt`, one text file per frame (`#` is an opaque pixel, `.` is
transparent). Run

```sh
scripts/build-runners.py
```

to write the PNG files into `Zoomies/Resources/Runners/` (and recompress them when `oxipng` is installed). The sources
and how the frames were made are described in [runner-art.md](runner-art.md).
