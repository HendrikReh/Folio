"""Rehearse release checks locally or verify an existing release. Never publish."""

import argparse
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import platform
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
REPORT = ROOT / ".build/release-report.json"
DISTRIBUTION = "published ZIP, Developer ID, notarization, Gatekeeper and checksum"
MARKERS = {
    "BAK-7 migration": 'Test "BAK-7 · Backup precedes migration"',
    "BAK-6 restore": 'Test "BAK-6 · Restore archives the latest committed change"',
    "EXP-20 privacy": 'Test "EXP-20 · Private exports omit identifying metadata"',
    "IMP-12 originals": 'Test "IMP-12 · Copying leaves the originals intact"',
    "VOR-4 offline": 'Test "VOR-4 · Offline export uses a smart preview"',
    "render reference": "Test processOneChart()",
    "documentation": "Suite DocumentationTests",
}


def evidence(log):
    # check-local.sh traces the commands. A pass in Debug cannot cover a skipped Release test.
    debug, separator, release = log.partition("+ swift test --disable-automatic-resolution -c release")
    results = {}
    for mode, section in (("debug", debug), ("release", release if separator else "")):
        for name, marker in MARKERS.items():
            results[f"{mode} {name}"] = "passed" if marker + " passed after " in section else "missing"
    cli = "CLI-12 · Dry runs leave the catalog and photos intact" in debug and "CLI regression checks passed." in debug
    results["CLI-12 dry run"] = "passed" if cli else "missing"
    return results


def output(*args):
    return subprocess.check_output(args, cwd=ROOT, text=True).strip()


def save(path, report):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as file:
        json.dump(report, file, indent=2)
        file.write("\n")
    Path(file.name).replace(path)


def run(report, tag, env):
    checks = report["checks"]
    lines = []
    with subprocess.Popen(["./scripts/check-local.sh"], cwd=ROOT, env=env, text=True,
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT) as gate:
        for line in gate.stdout:
            print(line, end="", flush=True)
            lines.append(line)
    checks["local gate"] = "failed" if gate.returncode else "passed"
    checks.update(evidence("".join(lines)))
    failed = [name for name, result in checks.items() if result != "passed"]
    if failed:
        print("Failed or missing checks:", ", ".join(failed))
        return False

    command = [sys.executable, "scripts/release.py"]
    if tag:
        name = DISTRIBUTION
        command.extend(["verify", tag])
    else:
        name = "local ZIP and ad hoc signature"
        command.append("build")
    result = subprocess.run(command, cwd=ROOT, env=env)
    checks[name] = "failed" if result.returncode else "passed"
    return result.returncode == 0


def main(tag):
    report = {
        "started": datetime.now(timezone.utc).isoformat(),
        "mode": "verify" if tag else "rehearsal",
        "tag": tag,
        "system": f"macOS {platform.mac_ver()[0]} {platform.machine()}",
        "checks": {},
        "result": "failed",
        "untested": ["manual UI and hardware checks", "external apps and removable volumes",
                     "private RAW and PureRAW samples", "scale and interactive performance"],
    }
    if not tag:
        report["untested"].append(DISTRIBUTION)
    try:
        report["commit"] = output("git", "rev-parse", "HEAD")
        report["dirty"] = bool(output("git", "status", "--porcelain"))
        report["xcode"] = output("xcodebuild", "-version")
        report["swift"] = output("swift", "--version")
        with tempfile.TemporaryDirectory(prefix="folio-release-", dir=os.getenv("FOLIO_TEST_TMPDIR")) as directory:
            env = {k: v for k, v in os.environ.items() if not k.startswith("FOLIO_")}
            env.update(FOLIO_ASSETS=directory, FOLIO_TEST_TMPDIR=directory)
            if run(report, tag, env) and report["commit"] == output("git", "rev-parse", "HEAD"):
                report["result"] = "passed"
    finally:
        if tag and DISTRIBUTION not in report["checks"]:
            report["untested"].append(DISTRIBUTION)
        save(REPORT, report)
        print(f"{REPORT} — {report['result']}")
    return int(report["result"] != "passed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--verify", metavar="TAG", help="Check an already published tagged release instead of building")
    sys.exit(main(parser.parse_args().verify))
