# Custom metrics format

An external script (launchd, cron, Shortcuts…) writes a JSON file; Zoomies only reads it. Zoomies never runs your
scripts, and custom metrics never use the network.

```
~/Library/Application Support/Zoomies/Metrics/*.json
```

One file may hold several metrics. Zoomies watches the folder with file system events (no polling), waits 250 ms after
a change and re-reads only the changed file.

## Schema (version 1)

```json
{
  "schemaVersion": 1,
  "metrics": [
    {
      "id": "claude-limit",
      "title": "Claude Code limit",
      "value": 42,
      "max": 100,
      "unit": "%",
      "level": "normal",
      "updatedAt": "2026-12-21T12:00:00+05:00",
      "ttl": 600
    }
  ]
}
```

| Field           | Type                              | Required | Meaning                                                              |
| --------------- | --------------------------------- | -------- | -------------------------------------------------------------------- |
| `schemaVersion` | int                               | yes      | Must be `1`. Files with another version are skipped.                 |
| `id`            | string, `[a-z0-9-]`, ≤ 32         | yes      | Unique key across all files.                                         |
| `title`         | string, ≤ 40                      | yes      | Label in the menu.                                                   |
| `value`         | number or string                  | yes      | Value. A string is shown as is.                                      |
| `max`           | number > 0                        | no       | Maximum. Without it the metric cannot drive the runner's speed.      |
| `unit`          | string, ≤ 8                       | no       | Unit after the value.                                                |
| `level`         | `normal` / `warning` / `critical` | no       | Colour of the indicator dot (green / orange / red).                  |
| `updatedAt`     | ISO 8601                          | no       | When the value was produced.                                         |
| `ttl`           | int, seconds                      | no       | After `updatedAt + ttl` the metric is shown greyed out as *stale*.   |

The formal schema is [`schemas/metrics.schema.json`](../schemas/metrics.schema.json).

**Display.** Each metric is a row `title — value unit` in the **My Metrics** section. A metric with `max` can be chosen
under **Speed Source**; the runner's load is then `value / max`, limited to 0…1.

**Limits.** A file ≤ 64 KB, at most 20 metrics in total. A broken file is skipped (or, if it was valid before, keeps its
previous values) and the reason is listed under **My Metrics → Errors** and in the log (`metrics` category).

## Writing the file safely

Write to a temporary file in the same folder and `mv` it over the old one. The rename is atomic, so Zoomies never reads
a half-written file. (Zoomies also notices in-place writes, but if it reads a partial file it keeps the old value and
reads again on the next event.) Name the temporary file so it does not end in `.json` or starts with a dot.

## Example: launchd job

[`docs/examples/disk-metric.sh`](examples/disk-metric.sh) reports the used share of the system volume. It writes the
current time into `updatedAt` on every run, so the metric is fresh (not greyed out) as long as the job keeps running
within the `ttl`:

```sh
cp docs/examples/disk-metric.sh ~/bin/zoomies-disk.sh
chmod +x ~/bin/zoomies-disk.sh
~/bin/zoomies-disk.sh
```

To run it every minute, put [`com.example.zoomies-disk.plist`](examples/com.example.zoomies-disk.plist) into
`~/Library/LaunchAgents/` (fix the path inside) and load it:

```sh
launchctl load ~/Library/LaunchAgents/com.example.zoomies-disk.plist
```

The example in the schema section above has a fixed `updatedAt`; it is only an illustration and will show as stale
after its `ttl` has passed. CI runs `scripts/check-metric-example.sh` to keep the script valid.
