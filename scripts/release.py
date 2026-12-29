#!/usr/bin/env python3
"""Build a verified Mac ZIP, publish it with a release, or complete a web release."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import tempfile
import sys

sys.dont_write_bytecode = True
import macos_release as mac

ROOT = Path(__file__).resolve().parents[1]
REPO = "HendrikReh/Folio"
BUILD = ROOT / ".build/app"
ICON = ROOT / "Branding/Folio.icns"
ENTITLEMENTS = ROOT / "scripts/Folio.entitlements"
SKY = ROOT / "Sources/FolioRender/SkyModel"
# What macOS calls the file types in SupportedFormats.swift.
PHOTO_TYPES = {
    "arw": "com.sony.arw-raw-image", "cr2": "com.canon.cr2-raw-image", "cr3": "com.canon.cr3-raw-image",
    "dng": "com.adobe.raw-image", "nef": "com.nikon.raw-image", "orf": "com.olympus.raw-image",
    "raf": "com.fuji.raw-image", "rw2": "com.panasonic.rw2-raw-image",
    "heic": "public.heic", "jpeg": "public.jpeg", "jpg": "public.jpeg", "png": "public.png",
    "tif": "public.tiff", "tiff": "public.tiff",
}


def run(*args, **kwargs):
    subprocess.run(args, check=True, **kwargs)


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def app_version():
    text = (ROOT / "Sources/FolioCore/AppInfo.swift").read_text()
    match = re.search(r'let version = "(\d+\.\d+\.\d+)"', text)
    require(match, "Missing Folio version")
    return match[1]


def checksum(archive):
    return f"{hashlib.sha256(archive.read_bytes()).hexdigest()}  {archive.name}\n"


def bundle(product, destination, version, commit):
    app = destination / "Folio.app"
    contents = app / "Contents"
    resources = contents / "Resources"
    exe = contents / "MacOS/Folio"
    exe.parent.mkdir(parents=True)
    resources.mkdir()
    shutil.copyfile(product / "Folio", exe)
    exe.chmod(0o755)
    shutil.copyfile(ICON, resources / ICON.name)
    shutil.copyfile(ROOT / "LICENSE", resources / "LICENSE.txt")
    shutil.copyfile(BUILD / "checkouts/GRDB.swift/LICENSE", resources / "GRDB-LICENSE.txt")
    for path in product.glob("*.bundle"):
        shutil.copytree(path, resources / path.name, copy_function=shutil.copyfile)

    messages = {
        "NSRemovableVolumesUsageDescription": (
            "Folio liest Fotos und speichert Exporte auf ausgewählten externen Laufwerken.",
            "Folio reads photos and saves exports on external drives you select."),
        "NSNetworkVolumesUsageDescription": (
            "Folio liest Fotos und speichert Exporte auf ausgewählten Netzlaufwerken.",
            "Folio reads photos and saves exports on network drives you select."),
        # Without it macOS ends Folio when it asks for access, see ApplePhotos.isAvailable.
        "NSPhotoLibraryUsageDescription": (
            "Folio kopiert die Originale der Fotos, die du auswählst. An der Mediathek ändert es nichts.",
            "Folio copies the originals of the photos you choose. It changes nothing in the library."),
    }
    for i, lang in enumerate(("de", "en")):
        folder = resources / (lang + ".lproj")
        folder.mkdir()
        strings = {key: pair[i] for key, pair in messages.items()}
        (folder / "InfoPlist.strings").write_bytes(plistlib.dumps(strings, fmt=plistlib.FMT_BINARY))
    info = dict(
        CFBundleExecutable="Folio", CFBundleName="Folio", CFBundleDisplayName="Folio",
        CFBundleIdentifier="com.hendrikreh.folio", CFBundlePackageType="APPL",
        CFBundleIconFile="Folio", CFBundleInfoDictionaryVersion="6.0",
        CFBundleVersion=version, CFBundleShortVersionString=version, FolioCommit=commit[:12],
        CFBundleDevelopmentRegion="en", CFBundleLocalizations=["de", "en"],
        CFBundleSupportedPlatforms=["MacOSX"], LSApplicationCategoryType="public.app-category.photography",
        LSMinimumSystemVersion="15.0", NSHighResolutionCapable=True, NSPrincipalClass="NSApplication",
        UTExportedTypeDeclarations=[dict(
            UTTypeIdentifier="com.hendrikreh.folio.catalog", UTTypeDescription="Folio Catalog",
            UTTypeConformsTo=["com.apple.package"],
            UTTypeTagSpecification={"public.filename-extension": ["folio"]}),
            # What is dragged in the sidebar, see CollectionDrag.type. macOS drops a type it does not know.
            dict(UTTypeIdentifier="com.hendrikreh.folio.collection", UTTypeDescription="Folio Collection",
                 UTTypeConformsTo=["public.data"])],
        CFBundleDocumentTypes=document_types(),
        NSHumanReadableCopyright="© 2026 Hendrik Reh", **{key: pair[1] for key, pair in messages.items()},
    )
    (contents / "Info.plist").write_bytes(plistlib.dumps(info))

    # SwiftPM can embed search paths unique to the build machine.
    run("codesign", "--remove-signature", exe)
    run("strip", "-S", "-x", exe)
    for path in re.findall(r"^\s*path (.+) \(offset \d+\)", output("otool", "-l", exe), re.M):
        if path.startswith("/") and not path.startswith(("/usr/lib/", "/System/Library/")):
            run("install_name_tool", "-delete_rpath", path, exe)
    run("codesign", "--sign", "-", "--timestamp=none", "--options", "runtime",
        "--entitlements", ENTITLEMENTS, app)
    return app


def document_types():
    """What the Finder and other apps may open with Folio. Folio never becomes the default for photos."""
    return [
        dict(CFBundleTypeName="Folio Catalog", CFBundleTypeRole="Editor", LSHandlerRank="Owner",
             LSItemContentTypes=["com.hendrikreh.folio.catalog"], LSTypeIsPackage=True),
        dict(CFBundleTypeName="Photo", CFBundleTypeRole="Viewer", LSHandlerRank="Alternate",
             LSItemContentTypes=sorted(set(PHOTO_TYPES.values())))]


def resource_directory(bundle):
    # SwiftPM can use either a flat resource bundle or a macOS bundle layout.
    mac = bundle / "Contents/Resources"
    return mac if mac.is_dir() else bundle


def verify(archive, version, commit, team=None, *, distribution=True):
    """Check the archive as downloaded, including resources used only at runtime."""
    with tempfile.TemporaryDirectory() as folder:
        run("ditto", "-x", "-k", archive, folder)
        app = Path(folder) / "Folio.app"
        contents = app / "Contents"
        resources = contents / "Resources"
        exe = contents / "MacOS/Folio"
        info = plistlib.loads((contents / "Info.plist").read_bytes())
        require(info["CFBundleShortVersionString"] == version and info["CFBundleVersion"] == version
                and info["FolioCommit"] == commit[:12], "ZIP version or commit mismatch")
        require(os.access(exe, os.X_OK) and output("lipo", exe, "-archs") == "arm64", "Expected arm64 Folio")
        for line in output("otool", "-L", exe).splitlines()[1:]:
            require(line.strip().startswith(("/System/Library/", "/usr/lib/")), f"Non-system dependency: {line}")
        # Under the hardened runtime macOS denies access to Apple Photos without asking otherwise.
        granted = plistlib.loads(subprocess.check_output(
            ["codesign", "--display", "--entitlements", "-", "--xml", app], stderr=subprocess.DEVNULL))
        require(granted == plistlib.loads(ENTITLEMENTS.read_bytes()) and info.get("NSPhotoLibraryUsageDescription"),
                "Missing access to Apple Photos")
        if distribution:
            mac.verify(app, team)
        else:
            run("codesign", "--verify", "--deep", "--strict", app)
        sky = resource_directory(resources / "Folio_FolioRender.bundle") / "SkyModel"
        for source, packaged in [(ICON, resources / ICON.name), (ROOT / "LICENSE", resources / "LICENSE.txt"),
                                 (SKY / "Sky.mlmodel", sky / "Sky.mlmodel"),
                                 (SKY / "LICENSE.txt", sky / "LICENSE.txt")]:
            require(source.read_bytes() == packaged.read_bytes(), f"Incorrect resource: {packaged.name}")
        require((resource_directory(resources / "GRDB_GRDB.bundle") / "PrivacyInfo.xcprivacy").is_file()
                and (resources / "GRDB-LICENSE.txt").is_file(), "Missing GRDB resources")


def build(archive, version, commit, team=None):
    command = ["swift", "build", "--disable-automatic-resolution", "-c", "release",
               "--product", "Folio", "--scratch-path", str(BUILD)]
    # SwiftPM loads dependency manifests and may run plugins.
    env = {k: v for k, v in os.environ.items() if k not in ("GH_TOKEN", "GITHUB_TOKEN")}
    run(*command, env=env)
    product = Path(subprocess.check_output([*command, "--show-bin-path"], text=True, env=env).strip())
    with tempfile.TemporaryDirectory() as folder:
        app = bundle(product, Path(folder), version, commit)
        mac.app_zip(app, archive, team, entitlements=ENTITLEMENTS)
    verify(archive, version, commit, team, distribution=bool(team))


def check_tag(tag, version, commit):
    require(tag == f"v{version}", "Tag must match AppInfo.version")
    require(not output("git", "status", "--porcelain"), "Use a clean checkout for release uploads")
    remote = output("gh", "api", f"repos/{REPO}/commits/{tag}", "--jq", ".sha")
    require(remote == commit == output("git", "rev-parse", "HEAD"), "Remote tag must point to HEAD")


def release(mode, tag, notes):
    team = None if mode in ("build", "verify") else mac.team_id()
    if mode in ("publish", "ensure"):
        require(team and not os.environ.get("GITHUB_ACTIONS"),
                "Publish on the signing Mac after running python3 scripts/configure_macos.py")
    version = app_version()
    commit = output("git", "rev-parse", "HEAD")
    filename = f"Folio-{version}-macOS-arm64.zip"
    destination = ROOT / ".build/distribution"
    destination.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination) as folder:
        archive = Path(folder) / filename
        digest = archive.with_name("SHA256SUMS")
        if mode == "build":
            build(archive, version, commit, team)
            digest.write_text(checksum(archive))
            for path in (archive, digest):
                path.replace(destination / path.name)
            print(destination / filename)
            return

        check_tag(tag, version, commit)
        if mode == "publish":
            build(archive, version, commit, team)
            digest.write_text(checksum(archive))
            check_tag(tag, version, commit)
            base = f"https://github.com/{REPO}/releases/download/{tag}"
            intro = (f"**[Download Folio {version} for Mac]({base}/{filename})** · "
                     f"[SHA-256 checksum]({base}/SHA256SUMS)\n\n"
                     "Requires Apple Silicon and macOS 15 or later. Unzip the download and drag "
                     "`Folio.app` to Applications. Signed with Developer ID and notarized by Apple.\n\n")
            # gh stages both files on a draft before publishing it.
            run("gh", "release", "create", tag, "--repo", REPO, "--verify-tag",
                "--title", f"Folio {version}", "--notes-file", "-", archive, digest,
                input=(intro + notes.read_text()).encode())
            return

        # A release created in the GitHub UI may be missing either asset.
        assets = json.loads(output("gh", "release", "view", tag, "--repo", REPO, "--json", "assets"))
        names = {item["name"] for item in assets["assets"]}
        present = [path for path in (archive, digest) if path.name in names]
        if mode == "verify":
            require(len(present) == 2, f"Missing signed download. Run scripts/release.py ensure {tag} on the release Mac")
        for path in present:
            run("gh", "release", "download", tag, "--repo", REPO, "--pattern", path.name, "--dir", folder)
        if archive in present:
            verify(archive, version, commit, team)
        else:
            build(archive, version, commit, team)
        if digest in present:
            require(digest.read_text() == checksum(archive), "Existing SHA256SUMS disagrees with ZIP")
        else:
            digest.write_text(checksum(archive))
        missing = [path for path in (archive, digest) if path not in present]
        if missing:
            check_tag(tag, version, commit)
            run("gh", "release", "upload", tag, "--repo", REPO, *missing)
        print(f"Verified {tag} at {commit}: {checksum(archive).strip()}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="mode", required=True)
    commands.add_parser("build", help="Package locally without uploading")
    publish = commands.add_parser("publish", help="Create a release for an existing tag")
    publish.add_argument("tag")
    publish.add_argument("--notes", required=True, type=Path)
    commands.add_parser("ensure", help="Check and fill missing release assets").add_argument("tag")
    commands.add_parser("verify", help="Check signed assets without uploading").add_argument("tag")
    args = parser.parse_args()
    notes = args.notes.resolve(strict=True) if args.mode == "publish" else None
    os.chdir(ROOT)
    release(args.mode, getattr(args, "tag", None), notes)
