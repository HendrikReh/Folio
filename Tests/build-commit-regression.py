#!/usr/bin/env python3
"""Run the script that writes the build's commit in disposable Git repositories."""

import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[1] / "scripts/write-build-commit.sh"


class BuildCommitTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="Folio commit ")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.repo = self.root / "Test repo"
        self.output = self.root / "Generated"
        (self.repo / "Sources").mkdir(parents=True)
        (self.repo / "Sources/a.swift").write_text("let a = 1\n")
        self.env = {key: value for key, value in os.environ.items() if not key.startswith("GIT_")}
        self.env.update(GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull,
                        GIT_CEILING_DIRECTORIES=str(self.root))

    def git(self, *args):
        return subprocess.run(["git", "-c", "user.name=Folio Tests", "-c", "user.email=folio@example.invalid", *args],
                              cwd=self.repo, env=self.env, check=True, capture_output=True, text=True).stdout.strip()

    def commit(self):
        self.git("add", "-A")
        self.git("commit", "-q", "--allow-empty", "-m", "Test")
        return self.git("rev-parse", "HEAD")

    def written(self, package=None, **env):
        """The commit and whether the build counts as modified."""
        subprocess.run([SCRIPT, package or self.repo, self.output], env={**self.env, **env}, check=True, timeout=15)
        text = (self.output / "BuildCommit.swift").read_text()
        return re.search(r'id = "(.*)"', text)[1], re.search(r"isModified = (\w+)", text)[1] == "true"

    def test_every_commit_is_named_at_once(self):
        self.git("init", "-q", "--template=")
        self.assertEqual(self.written(), ("", False))
        for _ in range(2):
            commit = self.commit()
            self.assertEqual(self.written(), (commit, False))

    def test_only_changes_to_the_app_count(self):
        self.git("init", "-q", "--template=")
        commit = self.commit()
        (self.repo / "README.md").write_text("x")
        self.assertEqual(self.written(), (commit, False))
        (self.repo / "Sources/b.swift").write_text("let b = 2\n")
        self.assertEqual(self.written(), (commit, True))
        (self.repo / "Sources/b.swift").unlink()
        self.assertEqual(self.written(), (commit, False))
        (self.repo / "Sources/a.swift").write_text("let a = 2\n")
        self.assertEqual(self.written(), (commit, True))

    def test_without_a_checkout_there_is_no_commit(self):
        self.assertEqual(self.written(), ("", False))

    def test_a_repository_around_the_sources_is_not_theirs(self):
        self.git("init", "-q", "--template=")
        self.commit()
        inner = self.repo / "Folio-1.2.3"
        inner.mkdir()
        self.assertEqual(self.written(inner), ("", False))

    def test_a_hook_of_another_repository_does_not_interfere(self):
        self.git("init", "-q", "--template=")
        commit = self.commit()
        self.assertEqual(self.written(GIT_DIR=str(self.root / "other")), (commit, False))

    def test_without_git_there_is_no_commit(self):
        self.git("init", "-q", "--template=")
        self.commit()
        tools = self.root / "bin"
        tools.mkdir()
        for name in ("cat", "mkdir", "mv"):
            (tools / name).symlink_to(f"/bin/{name}")
        self.assertEqual(self.written(PATH=str(tools)), ("", False))

    def test_an_unchanged_file_keeps_its_date_and_the_checkout_stays_clean(self):
        self.git("init", "-q", "--template=")
        self.commit()
        index = self.repo / ".git/index"
        self.written()
        file = self.output / "BuildCommit.swift"
        os.utime(file, (1, 1))
        os.utime(self.repo / "Sources/a.swift", (1, 1))
        before = index.read_bytes()
        self.written()
        self.assertEqual(file.stat().st_mtime, 1)
        self.assertEqual(index.read_bytes(), before)
        self.assertEqual([path.name for path in self.output.iterdir()], [file.name])


if __name__ == "__main__":
    unittest.main()
