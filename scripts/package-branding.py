#!/usr/bin/env python3
"""Refresh Folio-Branding.zip from HEAD and preserve other entries in the destination ZIP."""

import argparse
from pathlib import Path
import subprocess
import tempfile
from zipfile import BadZipFile, ZipFile, ZipInfo


ROOT = Path(__file__).resolve().parents[1]
ASSETS = {
    "Banners": (
        "docs/assets/folio-banner.png",
        "Branding/folio-logo-dark.svg",
        "Branding/folio-logo-light.svg",
        "Branding/folio-logo-transparent.svg",
    ),
    "Icons": (
        "Branding/AppIcon.svg",
        "Branding/Folio.icns",
        "Branding/favicon.ico",
        "Branding/favicon.svg",
        "Branding/folio-mark.svg",
    ),
    "Social": (
        "Branding/github-social-preview.png",
        "docs/assets/github-social-preview-camera.png",
    ),
}


def archive_version(path):
    try:
        info = path.stat()
    except FileNotFoundError:
        return None
    return info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns


def write_artwork(archive, commit):
    for folder, sources in ASSETS.items():
        for source in sources:
            data = subprocess.check_output(["git", "cat-file", "blob", f"{commit}:{source}"], cwd=ROOT)
            # ZipInfo uses a fixed timestamp. Keep permissions independent of the checkout.
            entry = ZipInfo(f"Folio-Branding/{folder}/{Path(source).name}")
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, data)


def keep_local_exports(target, archive):
    managed = set(archive.namelist())
    with ZipFile(target) as previous:
        archive.comment = previous.comment
        for entry in previous.infolist():
            if entry.filename not in managed:
                archive.writestr(entry, previous.read(entry))


def package(directory):
    # Pin one commit and read raw blobs so checkout filters cannot change the SVGs.
    commit = subprocess.check_output(["git", "rev-parse", "--verify", "HEAD"], cwd=ROOT, text=True).strip()
    target = directory / "Folio-Branding.zip"
    directory.mkdir(parents=True, exist_ok=True)
    original = archive_version(target)
    with tempfile.TemporaryDirectory(dir=directory) as scratch:
        temporary = Path(scratch) / target.name
        with ZipFile(temporary, "w") as archive:
            write_artwork(archive, commit)
            if original is not None:
                keep_local_exports(target, archive)
        # Replace the previous archive only after the new ZIP has closed successfully.
        if archive_version(target) != original:
            raise SystemExit(f"{target} changed during packaging. Run the command again.")
        temporary.replace(target)
    return target


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", nargs="?", type=Path, default=ROOT,
                        help="Output directory (defaults to the repository root).")
    try:
        print(package(parser.parse_args().directory))
    except subprocess.CalledProcessError:
        raise SystemExit(1)  # Git has already reported the missing object or repository.
    except (OSError, BadZipFile, RuntimeError) as error:
        raise SystemExit(str(error))
