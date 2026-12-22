#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

HOME_DIR=$(mktemp -d)
trap 'rm -rf "$HOME_DIR"' EXIT
HOME="$HOME_DIR" docs/examples/disk-metric.sh

python3 - "$HOME_DIR/Library/Application Support/Zoomies/Metrics/disk.json" <<'PY'
import json
import sys
from datetime import datetime, timezone

document = json.load(open(sys.argv[1]))
assert document["schemaVersion"] == 1
metric = document["metrics"][0]
for field in ("id", "title", "value", "max", "unit", "updatedAt", "ttl"):
    assert field in metric, field
age = (datetime.now(timezone.utc) - datetime.fromisoformat(metric["updatedAt"])).total_seconds()
assert -5 <= age <= 30, f"updatedAt is {age:.0f} s old"
assert age < metric["ttl"]
print("ok: the metric example writes a fresh, valid file")
PY

for readme in README.md README.ru.md; do
    python3 - "$readme" <<'PY'
import sys

script = open("docs/examples/disk-metric.sh").read().strip()
readme = open(sys.argv[1]).read()
assert script in readme, f"{sys.argv[1]} does not contain docs/examples/disk-metric.sh verbatim"
PY
done
echo "ok: the READMEs show the same script"
