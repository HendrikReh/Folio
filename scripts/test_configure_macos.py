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

    def test_refuse_branch_and_unrestricted_environments(self):
        for config in ({}, {"deployment_branch_policy": {"custom_branch_policies": True}}):
            results = [{"total_count": 1, "environments": [{"name": "macos-signing"}]}, config,
                       {"total_count": 1, "branch_policies": [{"type": "branch", "name": "v*"}]}]
            with patch.object(setup, "api", side_effect=results), self.assertRaises(SystemExit):
                setup.require_tag_environment("sample")

    def test_secrets_only_on_stdin_and_only_after_tag_checks(self):
        with tempfile.TemporaryDirectory() as folder:
            p12 = Path(folder) / "test.p12"
            p12.write_bytes(b"fixture")
            with patch.object(setup.getpass, "getpass", return_value="dummy-password"), \
                    patch.object(setup, "require_tag_environment") as check, \
                    patch.object(setup.subprocess, "run") as run:
                setup.provision("AB12345678", "test@example.com", p12)
        self.assertEqual(check.call_count, 2)
        self.assertEqual(run.call_count, 10)
        for call in run.call_args_list[:2]:
            self.assertEqual(call.args[0][:3], ("gh", "variable", "set"))
        for call in run.call_args_list[2:]:
            self.assertEqual(call.args[0][-2:], ["--env", "macos-signing"])
            self.assertNotIn("dummy-password", call.args[0])
            self.assertTrue(call.kwargs["input"])


if __name__ == "__main__":
    unittest.main()
