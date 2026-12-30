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


GRID = "invalidated reading fetched indexing indexed published visible"
LOUPE = "detailRead detailFetched detailPublished loading cacheRead cacheReady"
STAGES = {
    "window.rating": "enqueued dequeued writing changed committed " + GRID,
    "window.navigation": "selected visible",
    "window.loupe.hit": LOUPE + " visible",
    "window.loupe.miss": LOUPE + " decoding decoded visible",
    "window.filter": GRID,
    "window.develop": "requested frame visible",
}


def stage_report(log, samples):
    """Match the actual nearest-rank trial, keeping the first use at index zero."""
    loads = {}
    traces = {}
    for line in log.splitlines():
        if line.startswith("load "):
            match = re.fullmatch(r"load (\S+) cores=([1-9]\d*) before=(\S+) during=(\S+)", line)
            if not match:
                raise ValueError(f"invalid CPU load: {line}")
            name, cores, before, during = match.groups()
            if name in loads or not all(0 <= float(v) <= 100 for v in (before, during)):
                raise ValueError(f"duplicate or invalid load for {name}")
            loads[name] = f"{cores} cores, CPU {float(before):.1f}% -> {float(during):.1f}%"
        if line.startswith("trace "):
            _, name, trial, unit, raw = line.split(maxsplit=4)
            key = name, int(trial)
            fields = [part.split("=", 1) for part in raw.split()]
            labels = " ".join(k for k, _ in fields)
            early = name == "window.rating" and labels == "enqueued dequeued writing changed observed"
            if unit != "ms" or key in traces or (not early and labels != STAGES.get(name)):
                raise ValueError(f"duplicate or invalid trace for {key}")
            values = {k: float(v) for k, v in fields}
            if not all(math.isfinite(v) and v >= 0 for v in values.values()):
                raise ValueError(f"invalid interval for {key}")
            traces[key] = values
    if loads.keys() != TARGETS.keys():
        raise ValueError("expected one CPU measurement per scenario")
    lines = []
    for name in TARGETS:
        times = samples[name]
        rank = sorted(range(1, len(times)), key=times.__getitem__)[18]
        lines.append(f"{name}  {loads[name]}  p95 trial {rank} = {times[rank]:.2f} ms")
        if name not in STAGES:
            continue
        for i, elapsed in enumerate(times):
            row = traces.get((name, i))
            if not row or not math.isclose(math.fsum(row.values()), elapsed, abs_tol=1e-6):
                raise ValueError(f"missing or inconsistent trace for {name} trial {i}")
        if name == "window.rating":
            early_count = sum("observed" in traces[name, i] for i in range(1, len(times)))
            lines.append(f"  early badges: {early_count} / 20 repeats")
        row = traces[name, rank]
        longest = max(row, key=row.get)
        lines.append(f"  longest: {longest}  " + " ".join(f"{k}={v:.2f}" for k, v in row.items()))
    if len(traces) != len(STAGES) * 21:
        raise ValueError("unexpected extra trials")
    return lines


def read_run(log, stages=False):
    if "Suite InteractionTests passed" not in log or "Suite InteractionTests failed" in log:
        raise ValueError("expected a successful InteractionTests suite")
    machines = set(re.findall(r"^interaction Release (.+?) imported=", log, re.MULTILINE))
    if len(machines) != 1:
        raise ValueError("missing or inconsistent hardware and macOS details")
    times = {}
    samples = {}
    for name, first, reported, raw in re.findall(
        r"^interaction (\S+) ms first=(\S+) p95=(\S+) repeated=(.+)$", log, re.MULTILINE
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
        samples[name] = [float(first)] + values
        times[name] = sorted(values)[18]
        if times[name] != float(reported):
            raise ValueError(f"inconsistent p95 for {name}")
    missing = TARGETS.keys() - times.keys()
    if missing:
        raise ValueError("missing measurements for " + ", ".join(sorted(missing)))
    return machines.pop(), times, stage_report(log, samples) if stages else []


def summarize(logs, stages=False):
    runs = [read_run(log, stages) for log in logs]
    if len(runs) < 2:
        raise ValueError("provide at least two Release runs")
    if len({machine for machine, _, _ in runs}) != 1:
        raise ValueError("hardware or macOS version differs between runs")
    lines = [f"{runs[0][0]}  |  {len(runs)} runs  |  p95 in ms",
             "scenario                 min       max    target    over / runs"]
    exceeded = False
    for name, limit in TARGETS.items():
        values = [run[name] for _, run, _ in runs]
        result = "control"
        if limit is not None:
            over = sum(value > limit for value in values)
            exceeded |= over > 0
            result = f"{limit:8}    {over} / {len(runs)}" + ("  OVER" if over else "")
        lines.append(f"{name:20} {min(values):7.2f} {max(values):9.2f}  {result}")
    if stages:
        for i, (_, _, details) in enumerate(runs, 1):
            lines.extend([f"\nRun {i}  |  CPU before -> during  |  interval ending at each mark (ms)", *details])
    return "\n".join(lines), exceeded


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("logs", nargs="+", type=Path)
    parser.add_argument("--enforce", action="store_true", help="exit 1 if any run exceeds a target")
    parser.add_argument("--stages", action="store_true", help="validate traces and show each p95 trial with CPU load")
    args = parser.parse_args()
    try:
        table, exceeded = summarize((path.read_text(encoding="utf-8") for path in args.logs), stages=args.stages)
    except (OSError, ValueError, OverflowError) as error:
        parser.error(str(error))
    print(table)
    return int(args.enforce and exceeded)


if __name__ == "__main__":
    raise SystemExit(main())
