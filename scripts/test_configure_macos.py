import tempfile
from pathlib import Path
import unittest
from unittest.mock import patch

import configure_macos as setup


class SetupTests(unittest.TestCase):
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
