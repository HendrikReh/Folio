import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import release_report as report


def complete_log():
    swift = "\n".join(f"{marker} passed after 0.1 seconds." for marker in report.MARKERS.values())
    return (swift + "\nCLI-12 · Dry runs leave the catalog and photos intact\nCLI regression checks passed.\n"
            "+ swift test --disable-automatic-resolution -c release -Xswiftc -enable-testing\n" + swift)


class ReportTests(unittest.TestCase):
    def exercise(self, tag=None, log=None, gate=0, package=0):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "report.json"
            with patch.object(report, "REPORT", path), patch.object(report, "output", return_value="abc"), \
                    patch.object(report.subprocess, "Popen") as start, patch.object(report.subprocess, "run") as run, \
                    patch("builtins.print"):
                start.return_value.__enter__.return_value = subprocess.CompletedProcess(
                    [], gate, (log if log is not None else complete_log()).splitlines(True))
                run.return_value = subprocess.CompletedProcess([], package)
                status = report.main(tag)
            data = json.loads(path.read_text())
            self.assertEqual(status, int(data["result"] != "passed"))
            self.assertEqual(data["commit"], "abc")
            return data, [start.call_args.args[0]] + [call.args[0] for call in run.call_args_list]

    def test_rehearsal_builds_only(self):
        data, commands = self.exercise()
        self.assertEqual(data["result"], "passed")
        self.assertEqual(commands[0], ["./scripts/check-local.sh"])
        self.assertEqual(commands[1][1:], ["scripts/release.py", "build"])
        self.assertIn("notarization", " ".join(data["untested"]))

    def test_missing_pass_or_failed_gate_stops_before_packaging(self):
        for log, gate in [(complete_log().replace("Test processOneChart() passed", "Test processOneChart() skipped", 1), 0),
                          (complete_log().split("-c release")[0], 0), (complete_log(), 1),
                          (complete_log().replace("CLI regression checks passed.", ""), 0)]:
            data, commands = self.exercise(log=log, gate=gate)
            self.assertEqual(data["result"], "failed")
            self.assertEqual(len(commands), 1)

    def test_published_archive_failure_is_reported_without_repair(self):
        data, commands = self.exercise("v1.2.3", package=1)
        self.assertEqual(commands[1][1:], ["scripts/release.py", "verify", "v1.2.3"])
        self.assertEqual(data["result"], "failed")
        self.assertEqual(len(commands), 2)


if __name__ == "__main__":
    unittest.main()
