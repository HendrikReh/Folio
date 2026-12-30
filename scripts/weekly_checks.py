"""Run the synthetic Release suites separately. Only report known numeric fields."""

import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
SUITES = ("ScaleTests", "CacheProfileTests", "ColorTableTests", "PictureWorkTests", "BackupTests")


def environment(root, suite):
    env = {k: v for k, v in os.environ.items() if not k.startswith("FOLIO_")}
    env.update(TMPDIR=str(root), FOLIO_TEST_TMPDIR=str(root), FOLIO_ASSETS=str(root / "empty"))
    if suite == "ScaleTests":
        env.update(FOLIO_SCALE="100000", FOLIO_SCALE_CATALOG=str(root / "Scale.folio"))
    if suite == "CacheProfileTests":
        env["FOLIO_CACHE_PROFILE"] = "1"
    return env


def measurements(suite, log):
    if suite == "ScaleTests":
        return re.findall(
            r"^scale: ((?:grid, everything, stacks collapsed|timeline|filter menus|backup|check catalog|open catalog): "
            r"[0-9]+(?:[.,][0-9]+)? ms)(?= |,|$)", log, re.M)
    if suite == "CacheProfileTests":
        return re.findall(
            r"^cache (processPeakBytes=[0-9]+|pixels=[0-9]+ ms=[0-9.]+ hits=[0-9]+/[0-9]+ "
            r"redecodes=[0-9]+ sampledBytes=[0-9]+)$", log, re.M)
    return []


def run_suite(suite):
    with tempfile.TemporaryDirectory(prefix="folio-weekly-") as folder:
        start = time.monotonic()
        result = subprocess.run(
            ["swift", "test", "--disable-automatic-resolution", "-c", "release", "-Xswiftc",
             "-enable-testing", "--filter", suite], cwd=ROOT, env=environment(Path(folder), suite),
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        elapsed = time.monotonic() - start
    metrics = measurements(suite, result.stdout)
    passed = result.returncode == 0 and f"Suite {suite} passed" in result.stdout
    if suite == "ScaleTests":
        passed = passed and len(metrics) == 6
    if suite == "CacheProfileTests":
        passed = passed and len(metrics) == 5
    print(f"### {suite} — {'passed' if passed else 'FAILED'} ({elapsed:.1f} s including build)")
    for metric in metrics:
        print(f"- {metric}")
    print(flush=True)
    if not passed:
        print(f"{suite} failed or incomplete. Run swift test -c release -Xswiftc -enable-testing "
              f"--filter {suite} with the settings from the Test Manual.", file=sys.stderr)
    return passed


def main():
    commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    print(f"## Folio Release · 100,000 generated photos · {commit}\n", flush=True)
    results = [run_suite(suite) for suite in SUITES]
    return 0 if all(results) else 1


if __name__ == "__main__":
    sys.exit(main())
