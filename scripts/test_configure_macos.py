import tempfile
from pathlib import Path
import unittest
from unittest.mock import patch

import configure_macos as setup


class SetupTests(unittest.TestCase):
    def test_interactive_retry_after_notarytool_failure(self):
        failed = setup.subprocess.CalledProcessError(1, ["notarytool"])
        with patch.object(setup.mac, "run", side_effect=[failed, None]) as run, \
                patch.object(setup.sys.stdin, "isatty", return_value=True), \
                patch("builtins.input", side_effect=["first@example.com", "y", " second@example.com "]):
            self.assertEqual(setup.store_local_login("AB12345678", None), "second@example.com")
        self.assertEqual(run.call_count, 2)
        for call in run.call_args_list:
            self.assertNotIn("--password", call.args)
            self.assertIn("--validate", call.args)

    def test_rejection_does_not_activate_local_signing(self):
        failed = setup.subprocess.CalledProcessError(1, ["notarytool"])
        with tempfile.TemporaryDirectory() as tmp, \
                patch.object(setup.mac, "TEAM_FILE", Path(tmp) / "config"), \
                patch.object(setup.mac, "identity"), patch.object(setup.mac, "run", side_effect=failed), \
                patch.dict(setup.os.environ, {}, clear=True), \
                patch.object(setup.sys, "argv", ["setup", "AB12345678", "--apple-id", "test@example.com"]):
            with self.assertRaises(SystemExit):
                setup.main()
            self.assertFalse(setup.mac.TEAM_FILE.exists())

    def test_detect_only_unambiguous_developer_id(self):
        line = '"Developer ID Application: Test (AB12345678)"'
        with patch.object(setup.subprocess, "check_output", return_value=line):
            self.assertEqual(setup.detect_team(), "AB12345678")
        with patch.object(setup.subprocess, "check_output", return_value=line * 2):
            with self.assertRaises(SystemExit):
                setup.detect_team()


if __name__ == "__main__":
    unittest.main()
