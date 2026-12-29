#!/usr/bin/env python3
import csv
import statistics
import sys
from datetime import datetime

FOOTPRINT_GROWTH_LIMIT_MB = 2.0
CPU_LIMIT_PERCENT = 0.3
WAKEUPS_LIMIT = 8.0
FOOTPRINT_LIMIT_MB = 25.0
WARMUP_SECONDS = 600
TREND_MIN_HOURS = 6
SHORT_RUN_GROWTH_LIMIT_MB = 0.5


def load(path):
    rows = []
    with open(path, newline="") as handle:
        for row in csv.DictReader(handle):
            if row["footprint_mb"] == "process exited":
                rows.append(None)
                continue
            rows.append(
                {
                    "elapsed": int(row["elapsed_s"]),
                    "cpu": float(row["cpu_percent"]) if row["cpu_percent"] else None,
                    "wakeups": float(row["wakeups_per_s"]) if row["wakeups_per_s"] else None,
                    "footprint": float(row["footprint_mb"]),
                }
            )
    return rows


def slope_per_hour(points):
    if len(points) < 2:
        return 0.0
    xs = [x for x, _ in points]
    ys = [y for _, y in points]
    mean_x = statistics.fmean(xs)
    mean_y = statistics.fmean(ys)
    denominator = sum((x - mean_x) ** 2 for x in xs)
    if denominator == 0:
        return 0.0
    return sum((x - mean_x) * (y - mean_y) for x, y in points) / denominator * 3600


def verdict(ok):
    return "ok" if ok else "FAIL"


def main():
    if len(sys.argv) != 2:
        print("usage: soak-summary.py <soak.csv>", file=sys.stderr)
        return 2
    rows = load(sys.argv[1])
    exited = any(row is None for row in rows)
    rows = [row for row in rows if row is not None]
    if len(rows) < 2:
        print("not enough samples")
        return 1
    hours = rows[-1]["elapsed"] / 3600
    cpu = [row["cpu"] for row in rows if row["cpu"] is not None]
    wakeups = [row["wakeups"] for row in rows if row["wakeups"] is not None]
    footprint = [row["footprint"] for row in rows]
    settled = [(row["elapsed"], row["footprint"]) for row in rows if row["elapsed"] >= WARMUP_SECONDS]
    if len(settled) < 2:
        settled = [(row["elapsed"], row["footprint"]) for row in rows]
    growth_per_hour = slope_per_hour(settled)
    growth_24h = growth_per_hour * 24
    growth_observed = settled[-1][1] - settled[0][1]

    print(f"samples:            {len(rows)} over {hours:.2f} h" + ("  (process exited early)" if exited else ""))
    print(f"footprint first:    {footprint[0]:.2f} MB")
    print(f"footprint last:     {footprint[-1]:.2f} MB")
    print(f"footprint min/max:  {min(footprint):.2f} / {max(footprint):.2f} MB")
    print(f"growth, observed:   {growth_observed:+.2f} MB since the {WARMUP_SECONDS // 60}-minute mark")
    print(f"growth, trend:      {growth_per_hour:+.3f} MB/h, {growth_24h:+.2f} MB per 24 h")
    print(f"cpu mean/max:       {statistics.fmean(cpu):.3f}% / {max(cpu):.3f}%")
    print(f"wakeups mean/max:   {statistics.fmean(wakeups):.2f} / {max(wakeups):.2f} per s")
    print()
    checks = [
        (not exited, "process stayed alive"),
        (max(footprint) <= FOOTPRINT_LIMIT_MB, f"footprint <= {FOOTPRINT_LIMIT_MB:.0f} MB"),
        (
            (growth_24h <= FOOTPRINT_GROWTH_LIMIT_MB, f"growth per 24 h <= {FOOTPRINT_GROWTH_LIMIT_MB:.0f} MB (trend)")
            if hours >= TREND_MIN_HOURS
            else (
                growth_observed <= SHORT_RUN_GROWTH_LIMIT_MB,
                f"observed growth <= {SHORT_RUN_GROWTH_LIMIT_MB} MB (run is shorter than {TREND_MIN_HOURS} h, the 24 h trend is not judged)",
            )
        ),
        (statistics.fmean(cpu) <= CPU_LIMIT_PERCENT, f"mean cpu <= {CPU_LIMIT_PERCENT}% (idle target)"),
        (statistics.fmean(wakeups) <= WAKEUPS_LIMIT, f"mean wakeups <= {WAKEUPS_LIMIT:.0f}/s"),
    ]
    for ok, label in checks:
        print(f"[{verdict(ok)}] {label}")
    return 0 if all(ok for ok, _ in checks) else 1


if __name__ == "__main__":
    sys.exit(main())
