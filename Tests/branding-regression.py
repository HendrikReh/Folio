#!/usr/bin/env python3
"""Exercise the real branding check with a small Swift generator and disposable Git history."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


CHECK = Path(__file__).resolve().parents[1] / "scripts" / "check-branding.sh"
SVG = b"<svg/>\n"
CRLF_SVG = b"<svg/>\r\n"
ASSETS = {"logo.svg": SVG, "Folio.icns": b"\x00\x01\xff"}
CHANGED_ICON = b"\x00\x01\xfe"


class BrandingCheckTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="Folio branding ")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.repo = self.root / "Test repo"
        self.branding = self.repo / "Branding"
        self.branding.mkdir(parents=True)
        self.check = self.repo / "scripts" / CHECK.name
        self.check.parent.mkdir()
        shutil.copy2(CHECK, self.check)

        # A caller's Git hooks, index, signing and conversion settings must stay outside the fixture.
        self.env = {key: value for key, value in os.environ.items() if not key.startswith("GIT_")}
        self.env.update(GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull,
                        GIT_ATTR_NOSYSTEM="1", TMPDIR=str(self.root))
        self.git("init", "-q", "--template=")
        self.git("config", "core.attributesFile", os.devnull)
        self.git("config", "user.name", "Folio Tests")
        self.git("config", "user.email", "folio@example.invalid")
        for name, data in ASSETS.items():
            (self.branding / name).write_bytes(data)
        self.write_generator(ASSETS)
        self.git("add", "Branding")
        self.git("commit", "-qm", "Testgrafiken anlegen")

    def git(self, *args):
        subprocess.run(["git", *args], cwd=self.repo, env=self.env, check=True, timeout=15)

    def write_generator(self, outputs, *, exit_code=0):
        # Like Folio's generator, write beside the Swift source. Literal bytes preserve line endings.
        lines = ["import Foundation", "let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()"]
        for name, data in outputs.items():
            lines.append(f'try Data({list(data)}).write(to: folder.appendingPathComponent("{name}"))')
        lines.append(f"exit({exit_code})")
        (self.branding / "make-branding.swift").write_text("\n".join(lines) + "\n")

    def run_check(self, expected, filename=None):
        def snapshot():
            return {p.name: p.read_bytes() for p in self.branding.iterdir()}

        before = snapshot()
        result = subprocess.run([self.check], cwd=self.root, env=self.env, capture_output=True,
                                text=True, timeout=60)
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, expected, output)
        if filename:
            self.assertIn(filename, output)
        self.assertEqual(snapshot(), before)
        self.assertEqual(list(self.root.glob("folio-branding.*")), [])

    def checkout_crlf(self):
        self.git("config", "core.autocrlf", "true")
        logo = self.branding / "logo.svg"
        logo.unlink()
        self.git("checkout", "--", "Branding/logo.svg")
        self.assertEqual(logo.read_bytes(), CRLF_SVG)

    def test_clean_checkout(self):
        self.run_check(0)

    def test_lf_output_matches_commit_despite_crlf_checkout(self):
        self.checkout_crlf()
        self.run_check(0)

    def test_crlf_output_matches_checkout_but_differs_from_commit(self):
        self.checkout_crlf()
        self.write_generator({**ASSETS, "logo.svg": CRLF_SVG})
        self.run_check(1, "logo.svg")

    def test_local_and_staged_binary_edits(self):
        (self.branding / "Folio.icns").write_bytes(CHANGED_ICON)
        self.run_check(1, "Folio.icns")
        self.git("add", "Branding/Folio.icns")
        self.run_check(1, "Folio.icns")

    def test_one_bit_changed_in_committed_binary(self):
        (self.branding / "Folio.icns").write_bytes(CHANGED_ICON)
        self.git("commit", "-qam", "Ein Bit im Icon ändern")
        self.run_check(1, "Folio.icns")

    def test_deleted_local_asset(self):
        (self.branding / "logo.svg").unlink()
        self.run_check(1, "logo.svg")

    def test_missing_generated_file(self):
        self.write_generator({"logo.svg": SVG})
        self.run_check(1, "Folio.icns")

    def test_extra_generated_file(self):
        self.write_generator({**ASSETS, "extra.svg": SVG})
        self.run_check(1, "extra.svg")

    def test_generator_failure_even_when_outputs_match(self):
        self.write_generator(ASSETS, exit_code=7)
        self.run_check(7)


if __name__ == "__main__":
    unittest.main()
