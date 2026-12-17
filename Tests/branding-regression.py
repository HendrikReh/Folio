#!/usr/bin/env python3
"""Exercise the branding check and ZIP packager in disposable Git repositories."""

import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from zipfile import ZIP_DEFLATED, ZipFile


SCRIPTS = Path(__file__).resolve().parents[1] / "scripts"
SVG = b"<svg/>\n"
CRLF_SVG = b"<svg/>\r\n"
ASSETS = {"logo.svg": SVG, "Folio.icns": b"\x00\x01\xff"}
CHANGED_ICON = b"\x00\x01\xfe"


class BrandingRepository(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="Folio branding ")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.repo = self.root / "Test repo"
        self.branding = self.repo / "Branding"
        self.branding.mkdir(parents=True)
        (self.repo / "scripts").mkdir()

        # A caller's Git hooks, index, signing and conversion settings must stay outside the fixture.
        self.env = {key: value for key, value in os.environ.items() if not key.startswith("GIT_")}
        self.env.update(GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull,
                        GIT_ATTR_NOSYSTEM="1", TMPDIR=str(self.root))
        self.git("init", "-q", "--template=")
        self.git("config", "core.attributesFile", os.devnull)
        self.git("config", "user.name", "Folio Tests")
        self.git("config", "user.email", "folio@example.invalid")

    def git(self, *args):
        subprocess.run(["git", *args], cwd=self.repo, env=self.env, check=True, timeout=15)


class BrandingCheckTests(BrandingRepository):
    def setUp(self):
        super().setUp()
        self.check = shutil.copy2(SCRIPTS / "check-branding.sh", self.repo / "scripts")
        for name, data in ASSETS.items():
            (self.branding / name).write_bytes(data)
        self.write_generator(ASSETS)
        self.git("add", "Branding")
        self.git("commit", "-qm", "Testgrafiken anlegen")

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


class BrandingArchiveTests(BrandingRepository):
    def setUp(self):
        super().setUp()
        self.script = shutil.copy2(SCRIPTS / "package-branding.py", self.repo / "scripts")
        self.archive = self.repo / "Folio-Branding.zip"
        self.banner = self.repo / "docs" / "assets" / "folio-banner.png"
        self.banner.parent.mkdir(parents=True)
        self.banner.write_bytes(b"banner\x00")
        camera = self.banner.with_name("github-social-preview-camera.png")
        camera.write_bytes(b"camera\x00")
        self.expected = {
            f"Folio-Branding/Banners/{self.banner.name}": self.banner.read_bytes(),
            f"Folio-Branding/Social/{camera.name}": camera.read_bytes(),
        }
        for folder, names in [
            ("Banners", ["folio-logo-light.svg", "folio-logo-dark.svg", "folio-logo-transparent.svg"]),
            ("Icons", ["AppIcon.svg", "Folio.icns", "favicon.svg", "favicon.ico", "folio-mark.svg"]),
            ("Social", ["github-social-preview.png"]),
        ]:
            for name in names:
                data = name.encode() + (b"\n" if name.endswith(".svg") else b"\x00\xff")
                (self.branding / name).write_bytes(data)
                self.expected[f"Folio-Branding/{folder}/{name}"] = data
        (self.branding / "make-branding.swift").write_text("exit(1)\n")
        self.git("add", "Branding", "docs")
        self.git("commit", "-qm", "Grafiken und Banner anlegen")

    def package(self, *args, expected=0):
        result = subprocess.run([sys.executable, self.script, *args], cwd=self.root, env=self.env,
                                capture_output=True, text=True, timeout=30)
        self.assertEqual(result.returncode, expected, result.stdout + result.stderr)

    def assert_archive_contents(self):
        with ZipFile(self.archive) as archive:
            self.assertCountEqual(archive.namelist(), self.expected.keys())
            for name, data in self.expected.items():
                self.assertEqual(archive.read(name), data, name)

    def test_only_committed_bytes_and_reproducible_output(self):
        self.git("config", "core.autocrlf", "true")
        self.banner.write_bytes(b"staged banner")
        self.git("add", "docs")
        (self.branding / "AppIcon.svg").write_bytes(b"local\r\n")
        (self.branding / "Folio.icns").unlink()
        (self.branding / "extra.png").write_bytes(b"extra")
        self.package()
        self.assert_archive_contents()
        self.assertEqual(self.banner.read_bytes(), b"staged banner")
        self.assertFalse((self.branding / "Folio.icns").exists())
        self.package("Other folder")
        other = self.root / "Other folder" / self.archive.name
        self.assertEqual(other.read_bytes(), self.archive.read_bytes())

    def test_refreshes_managed_entries_and_keeps_local_exports(self):
        extra = "Folio-Branding/Social/github-social-preview-white@4x.png"
        self.expected[extra] = b"local\x00\xff"
        with ZipFile(self.archive, "w", compression=ZIP_DEFLATED) as archive:
            archive.writestr("Folio-Branding/Banners/folio-banner.png", b"old banner")
            archive.writestr("Folio-Branding/Icons/favicon.ico", b"old favicon")
            archive.writestr(extra, self.expected[extra])
        self.package()
        self.assert_archive_contents()
        first = self.archive.read_bytes()
        self.package()
        self.assertEqual(self.archive.read_bytes(), first)

    def test_missing_committed_banner_preserves_existing_zip(self):
        self.git("rm", "-q", "docs/assets/folio-banner.png")
        self.git("commit", "-qm", "Banner entfernen")
        with ZipFile(self.archive, "w") as archive:
            archive.writestr("local.svg", SVG)
        before = self.archive.read_bytes()
        self.package(expected=1)
        self.assertEqual(self.archive.read_bytes(), before)

    def test_unreadable_zip_is_not_overwritten(self):
        self.archive.write_bytes(b"incomplete archive")
        self.package(expected=1)
        self.assertEqual(self.archive.read_bytes(), b"incomplete archive")


if __name__ == "__main__":
    unittest.main()
