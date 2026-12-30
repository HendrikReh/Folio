"""Compare complete Folio InteractionTests logs from the same Release machine."""

import argparse
import json
import math
from pathlib import Path
import re

# Milliseconds. The cold loupe and isolated query are diagnostic controls.
TARGETS = {
    "window.rating": 50,
    "window.navigation": 50,
    "window.loupe.hit": 100,
    "window.filter": 250,
    "window.develop": 100,
    "window.loupe.miss": None,
    "database.grid": None,
}


def read_run(log):
    if "Suite InteractionTests passed" not in log or "Suite InteractionTests failed" in log:
        raise ValueError("expected a successful InteractionTests suite")
    machines = set(re.findall(r"^interaction Release (.+?) imported=", log, re.MULTILINE))
    if len(machines) != 1:
        raise ValueError("missing or inconsistent hardware and macOS details")
    times = {}
    for name, reported, raw in re.findall(
        r"^interaction (\S+) ms first=\S+ p95=(\S+) repeated=(.+)$", log, re.MULTILINE
    ):
        if name not in TARGETS:
            continue
        if name in times:
            raise ValueError(f"{name} appears twice, use one log per run")
        values = json.loads(raw)
        if not isinstance(values, list) or len(values) != 20 or not all(
            type(x) in (float, int) and math.isfinite(x) and x >= 0 for x in values
        ):
            raise ValueError(f"{name} needs 20 finite, nonnegative samples")
        times[name] = sorted(values)[18]
        if times[name] != float(reported):
            raise ValueError(f"inconsistent p95 for {name}")
    missing = TARGETS.keys() - times.keys()
    if missing:
        raise ValueError("missing measurements for " + ", ".join(sorted(missing)))
    return machines.pop(), times


def summarize(logs):
    runs = [read_run(log) for log in logs]
    if len(runs) < 2:
        raise ValueError("provide at least two Release runs")
    if len({machine for machine, _ in runs}) != 1:
        raise ValueError("hardware or macOS version differs between runs")
    lines = [f"{runs[0][0]}  |  {len(runs)} runs  |  p95 in ms",
             "scenario                 min       max    target    over / runs"]
    exceeded = False
    for name, limit in TARGETS.items():
        values = [run[name] for _, run in runs]
        result = "control"
        if limit is not None:
            over = sum(value > limit for value in values)
            exceeded |= over > 0
            result = f"{limit:8}    {over} / {len(runs)}" + ("  OVER" if over else "")
        lines.append(f"{name:20} {min(values):7.2f} {max(values):9.2f}  {result}")
    return "\n".join(lines), exceeded


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("logs", nargs="+", type=Path)
    parser.add_argument("--enforce", action="store_true", help="exit 1 if any run exceeds a target")
    args = parser.parse_args()
    try:
        table, exceeded = summarize(path.read_text(encoding="utf-8") for path in args.logs)
    except (OSError, ValueError, OverflowError) as error:
        parser.error(str(error))
    print(table)
    return int(args.enforce and exceeded)


if __name__ == "__main__":
    raise SystemExit(main())
