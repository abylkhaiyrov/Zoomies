# Custom metrics format

An external script (launchd, cron, Shortcuts…) writes a JSON file; Zoomies only reads it. Zoomies never runs scripts
and never touches the network.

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

`~/bin/zoomies-disk-metric.sh` — reports the used share of the system volume:

```sh
#!/bin/bash
set -euo pipefail
DIR="$HOME/Library/Application Support/Zoomies/Metrics"
mkdir -p "$DIR"

used=$(df -k / | awk 'NR == 2 { gsub("%", "", $5); print $5 }')
level=normal
[ "$used" -ge 80 ] && level=warning
[ "$used" -ge 95 ] && level=critical

tmp="$DIR/.disk.tmp"
cat > "$tmp" <<JSON
{
  "schemaVersion": 1,
  "metrics": [
    {
      "id": "disk-used",
      "title": "Disk used",
      "value": $used,
      "max": 100,
      "unit": "%",
      "level": "$level",
      "updatedAt": "$(date +%Y-%m-%dT%H:%M:%S%z | sed -E 's/([+-][0-9]{2})([0-9]{2})$/\1:\2/')",
      "ttl": 300
    }
  ]
}
JSON
mv "$tmp" "$DIR/disk.json"
```

`~/Library/LaunchAgents/com.example.zoomies-disk.plist` — runs it every minute:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>com.example.zoomies-disk</string>
  <key>ProgramArguments</key>
  <array><string>/bin/bash</string><string>/Users/YOU/bin/zoomies-disk-metric.sh</string></array>
  <key>StartInterval</key><integer>60</integer>
  <key>RunAtLoad</key><true/>
</dict>
</plist>
```

```sh
chmod +x ~/bin/zoomies-disk-metric.sh
launchctl load ~/Library/LaunchAgents/com.example.zoomies-disk.plist
```
