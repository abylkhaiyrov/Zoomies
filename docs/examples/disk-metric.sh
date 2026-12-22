#!/bin/bash
set -euo pipefail
DIR="$HOME/Library/Application Support/Zoomies/Metrics"
mkdir -p "$DIR"
used=$(df -k / | awk 'NR == 2 { gsub("%", "", $5); print $5 }')
now=$(date +%Y-%m-%dT%H:%M:%S%z | sed -E 's/([+-][0-9]{2})([0-9]{2})$/\1:\2/')
tmp="$DIR/.disk.tmp"
printf '{"schemaVersion":1,"metrics":[{"id":"disk-used","title":"Disk used","value":%s,"max":100,"unit":"%%","updatedAt":"%s","ttl":300}]}\n' "$used" "$now" > "$tmp"
mv "$tmp" "$DIR/disk.json"
