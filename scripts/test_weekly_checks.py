import io
import os
from pathlib import Path
import unittest
from unittest.mock import patch

import weekly_checks as checks


class WeeklyTests(unittest.TestCase):
    def test_isolate_each_run(self):
        with patch.dict(os.environ, {"FOLIO_SCALE_CATALOG": "/private", "FOLIO_RAW_REFERENCE": "secret",
                                     "FOLIO_ASSETS": "/photos", "FOLIO_CACHE_PROFILE": "1"}):
            scale = checks.environment(Path("/one"), "ScaleTests")
            backup = checks.environment(Path("/two"), "BackupTests")
        self.assertEqual(scale["FOLIO_SCALE_CATALOG"], "/one/Scale.folio")
        self.assertEqual(scale["FOLIO_SCALE"], "100000")
        self.assertEqual(backup["FOLIO_ASSETS"], "/two/empty")
        for key in ["FOLIO_RAW_REFERENCE", "FOLIO_CACHE_PROFILE", "FOLIO_SCALE_CATALOG"]:
            self.assertNotIn(key, backup)

    def test_report_omits_paths_and_unrecognized_lines(self):
        log = "scale: /photos/name: 2 ms\nscale: timeline: 3 ms (every change)\ncache secret"
        self.assertEqual(checks.measurements("ScaleTests", log), ["timeline: 3 ms"])

    def test_empty_filter_and_missing_measurements_fail(self):
        with patch.object(checks.subprocess, "run") as run, patch("sys.stdout", io.StringIO()), \
                patch("sys.stderr", io.StringIO()):
            run.return_value.returncode = 0
            run.return_value.stdout = "Suite ScaleTests passed"
            self.assertFalse(checks.run_suite("BackupTests"))
            self.assertFalse(checks.run_suite("ScaleTests"))


if __name__ == "__main__":
    unittest.main()
