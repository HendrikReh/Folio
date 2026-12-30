#!/usr/bin/env python3
"""Exercise the release commands without creating a tag or contacting GitHub."""

import hashlib
import json
from pathlib import Path
import re
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
import release


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.commit = "a" * 40
        self.remote = self.commit
        self.name = "Folio-1.2.3-macOS-arm64.zip"
        self.zip = b"test archive"
        self.sha = (hashlib.sha256(self.zip).hexdigest() + "  " + self.name + "\n").encode()
        config = patch.object(release.mac, "team_id", return_value="AB12345678")
        self.team = config.start()
        self.addCleanup(config.stop)
        # Simulate the signing Mac only inside these mocked release tests.
        local = patch.dict(release.os.environ, {"GITHUB_ACTIONS": ""})
        local.start()
        self.addCleanup(local.stop)
        self.assets = {}
        self.writes = []
        self.builds = 0
        self.notes = self.root / "notes.md"
        self.notes.write_text("Test release notes")
        for key, value in dict(ROOT=self.root, app_version=lambda: "1.2.3", output=self.output,
                               run=self.run_command, build=self.build, verify=self.verify).items():
            mock = patch.object(release, key, value)
            mock.start()
            self.addCleanup(mock.stop)

    def output(self, *args):
        if args[:2] == ("git", "rev-parse"):
            return self.commit
        if args[:2] == ("git", "status"):
            return ""
        if args[:2] == ("gh", "api"):
            return self.remote
        self.assertEqual(args[:3], ("gh", "release", "view"))
        return json.dumps({"assets": [{"name": name} for name in self.assets]})

    def run_command(self, *args, **kwargs):
        self.assertEqual(args[:2], ("gh", "release"))
        self.assertEqual(args[3], "v1.2.3")
        if args[2] == "download":
            name = args[args.index("--pattern") + 1]
            (Path(args[-1]) / name).write_bytes(self.assets[name])
            return
        if args[2] == "create":
            self.assertIn("--verify-tag", args)
            self.intro = kwargs["input"]
            self.assertIn(self.name.encode(), self.intro)
            self.assertIn(self.notes.read_bytes(), kwargs["input"])
        else:
            self.assertEqual(args[2], "upload")
        self.assertNotIn("--clobber", args)
        files = [a for a in args if isinstance(a, Path)]
        self.writes.append([file.name for file in files])
        for file in files:
            self.assertNotIn(file.name, self.assets)
            self.assets[file.name] = file.read_bytes()

    def build(self, path, version, commit, team):
        if team is not None:
            self.assertEqual(team, self.team.return_value)
        self.builds += 1
        path.write_bytes(self.zip)

    def verify(self, path, version, commit, team):
        self.assertEqual(team, self.team.return_value)
        self.assertEqual(path.read_bytes(), self.zip)

    def test_local_rehearsal_never_publishes(self):
        self.team.return_value = None
        release.release("build", None, None)
        self.assertEqual((self.root / ".build/distribution/SHA256SUMS").read_bytes(), self.sha)
        self.assertEqual(self.writes, [])

    def test_publish_includes_both_files_and_notes(self):
        release.release("publish", "v1.2.3", self.notes)
        self.assertEqual(self.assets, {self.name: self.zip, "SHA256SUMS": self.sha})
        self.assertEqual(len(self.writes), 1)
        self.assertNotIn(b"ad hoc", self.intro)

    def test_hosted_verification_cannot_build_or_publish(self):
        self.team.return_value = None
        for mode in ("publish", "ensure", "verify"):
            with self.assertRaises(SystemExit):
                release.release(mode, "v1.2.3", self.notes)
        self.assets = {self.name: self.zip, "SHA256SUMS": self.sha}
        release.release("verify", "v1.2.3", None)
        self.assertEqual(self.writes, [])
        self.assertEqual(self.builds, 0)

    @patch.dict(release.os.environ, {"GITHUB_ACTIONS": "true"})
    def test_actions_rejects_upload_even_with_a_team(self):
        for mode in ("publish", "ensure"):
            with self.subTest(mode=mode), self.assertRaisesRegex(SystemExit, "signing Mac"):
                release.release(mode, "v1.2.3", self.notes)
        self.assertEqual(self.writes, [])
        self.assertEqual(self.builds, 0)

    def test_signed_publish_and_recheck(self):
        self.team.return_value = "AB12345678"
        release.release("publish", "v1.2.3", self.notes)
        self.assertIn(b"notarized by Apple", self.intro)
        self.assertNotIn(b"ad hoc", self.intro)
        release.release("ensure", "v1.2.3", None)
        self.assertEqual(self.builds, 1)

    def test_signing_failure_prevents_upload(self):
        self.team.return_value = "AB12345678"
        with patch.object(release, "build", side_effect=SystemExit("Rejected")):
            with self.assertRaises(SystemExit):
                release.release("publish", "v1.2.3", self.notes)
        self.assertEqual(self.writes, [])

    def test_missing_and_complete_releases(self):
        release.release("ensure", "v1.2.3", None)
        release.release("ensure", "v1.2.3", None)
        self.assertEqual(self.writes, [[self.name, "SHA256SUMS"]])
        self.assertEqual(self.builds, 1)

    def test_existing_zip_gets_its_own_checksum(self):
        self.assets[self.name] = self.zip
        release.release("ensure", "v1.2.3", None)
        self.assertEqual(self.writes, [["SHA256SUMS"]])
        self.assertEqual(self.assets["SHA256SUMS"], self.sha)
        self.assertEqual(self.builds, 0)

    def test_conflicting_checksum_stops_upload(self):
        self.assets["SHA256SUMS"] = b"wrong"
        with self.assertRaisesRegex(SystemExit, "disagrees"):
            release.release("ensure", "v1.2.3", None)
        self.assertEqual(self.writes, [])

    def test_wrong_version_or_remote_commit_stops_before_build(self):
        with self.assertRaisesRegex(SystemExit, "AppInfo"):
            release.release("publish", "v1.2.2", self.notes)
        self.remote = "b" * 40
        with self.assertRaisesRegex(SystemExit, "HEAD"):
            release.release("ensure", "v1.2.3", None)
        self.assertEqual(self.builds, 0)
        self.assertEqual(self.writes, [])

    def test_other_apps_may_open_every_supported_photo_with_folio(self):
        source = Path(__file__).resolve().parents[1] / "Sources/FolioCore/SupportedFormats.swift"
        sets = re.findall(r"Set<String> = \[(.*?)\]", source.read_text(), re.S)
        extensions = set(re.findall(r'"(\w+)"', "".join(sets)))
        self.assertEqual(set(release.PHOTO_TYPES), extensions)
        catalog, photo = release.document_types()
        self.assertEqual(catalog["LSItemContentTypes"], ["com.hendrikreh.folio.catalog"])
        self.assertEqual(set(photo["LSItemContentTypes"]), set(release.PHOTO_TYPES.values()))
        # Folio must not take photos away from Preview.
        self.assertEqual(photo["LSHandlerRank"], "Alternate")


if __name__ == "__main__":
    unittest.main()
