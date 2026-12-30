#!/usr/bin/env python3
"""Exercise the built CLI in separate processes with a disposable catalog."""

from contextlib import closing
import fcntl
import os
from pathlib import Path
import sqlite3
import struct
import subprocess
import sys
import tempfile
import zlib


def png():
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    header = struct.pack(">IIBBBBB", 64, 64, 8, 2, 0, 0, 0)
    pixels = (b"\x00" + b"\x30\x60\x90" * 64) * 64
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
            + chunk(b"IDAT", zlib.compress(pixels)) + chunk(b"IEND", b""))


def tiff():
    """A picture of 64 × 64 grey pixels whose data stands at the end of the file."""
    pixels = bytes(range(64)) * 64
    entries = [(256, 4, 64), (257, 4, 64), (258, 3, 8), (259, 3, 1), (262, 3, 1), (273, 4, 122),
               (277, 3, 1), (278, 4, 64), (279, 4, len(pixels))]
    directory = b"".join(struct.pack("<HHII", tag, kind, 1, value) for tag, kind, value in entries)
    return b"II*\0" + struct.pack("<IH", 8, len(entries)) + directory + bytes(4) + pixels


def check(binary, root):
    catalog = root / "CLI test.folio"
    database = catalog / "catalog.sqlite"
    photos = root / "Photos"

    def run(*args, expected=0, language="en", catalog=catalog):
        result = subprocess.run(
            [binary, *args, "--catalog", catalog],
            env={**os.environ, "FOLIO_LANGUAGE": language, "CFFIXED_USER_HOME": str(root),
                 "FOLIO_TRUST_DIR": str(root / "Trust")},
            capture_output=True, text=True, timeout=60,
        )
        output = result.stdout + result.stderr
        if result.returncode != expected:
            raise AssertionError(f"{args} returned {result.returncode} instead of {expected}\n{output}")
        return output

    # Only import may create a catalog. Inspection and writes reject a typo.
    missing = root / "Missing.folio"
    for command in [("stats",), ("sidecars", "status"), ("people", "list"), ("external", "list"),
                    ("backup", "verify"), ("export", "--all", "--to", root / "Out"), ("sidecars", "off")]:
        assert "no Folio catalog" in run(*command, catalog=missing, expected=1)
        assert not missing.exists()
    assert "kein Folio-Katalog" in run("stats", catalog=missing, expected=1, language="de")

    for folder in ("First folder", "Second"):
        (photos / folder).mkdir(parents=True)
        (photos / folder / "same.png").write_bytes(png())
    (photos / "unique.png").write_bytes(png())
    (photos / "broken.png").write_bytes(b"not an image")
    assert "broken.png" in run("import", photos, "--keywords", "Places > Iceland, Trip", expected=1)
    with closing(sqlite3.connect(database)) as db:
        given = db.execute("""
            SELECT keyword.name, parent.name, COUNT(assetKeyword.assetId) FROM keyword
            LEFT JOIN keyword parent ON parent.id = keyword.parentId
            LEFT JOIN assetKeyword ON assetKeyword.keywordId = keyword.id
            GROUP BY keyword.id ORDER BY keyword.name
        """).fetchall()
    assert given == [("Iceland", "Places", 3), ("Places", None, 0), ("Trip", None, 3)], given
    # Closing the Python connection can remove an empty WAL. This must not
    # prevent read-only inspection or require new journals to be written.
    installed = {f.name: f.read_bytes() for f in catalog.iterdir() if f.is_file()}
    assert "Photos:   3" in run("stats")
    run("backup", "verify")
    assert {f.name: f.read_bytes() for f in catalog.iterdir() if f.is_file()} == installed

    # Copies go into the folder first, and the same photos are not copied twice.
    archive, copied = root / "Archive", root / "Copied.folio"
    source = root / "Card"
    (source / "DCIM").mkdir(parents=True)
    (source / "DCIM" / "IMG_1.png").write_bytes(png())
    copy = ("import", source, "--copy-to", archive, "--subfolders", "none")
    assert "not found" in run(*copy, expected=1, catalog=copied)
    archive.mkdir()
    assert "1 copied" in run(*copy, catalog=copied)
    assert (archive / "IMG_1.png").read_bytes() == png()
    (source / "DCIM" / "IMG_1.png").rename(source / "DCIM" / "other.png")
    assert "Copy verified (1)" in run(*copy, catalog=copied)
    assert [file.name for file in archive.iterdir()] == ["IMG_1.png"]
    # An entry whose file has disappeared must not suppress the only available copy.
    (archive / "IMG_1.png").rename(root / "moved.png")
    recovered = run(*copy, catalog=copied)
    assert "1 copied" in recovered and "Copy missing (1)" in recovered
    assert "Kopie bestätigt (1)" in run(*copy, catalog=copied, language="de")
    assert (archive / "other.png").read_bytes() == png()
    assert "--copy-to" in run("import", source, "--subfolders", "day", expected=64)
    # New names: the number goes on behind the highest in the folder.
    (source / "DCIM" / "third.png").write_bytes(png() + b"3")
    renamed = (*copy, "--rename", "Trip_{seq}", "--start", "7", "--digits", "2")
    assert "1 copied" in run(*renamed, catalog=copied)
    (source / "DCIM" / "fourth.png").write_bytes(png() + b"4")
    assert "1 copied" in run(*renamed[:-4], "--digits", "2", catalog=copied)
    assert sorted(file.name for file in archive.iterdir()) == ["Trip_07.png", "Trip_08.png", "other.png"]
    assert "{rating}" in run(*copy, "--rename", "{rating}", expected=64)
    assert "{seq}" in run(*copy, "--rename", "{name}", "--start", "7", expected=64)
    assert "--copy-to" in run("import", source, "--rename", "{name}", expected=64)
    run("caption", "unique.png", "--title", "Unique")

    # The pictures name no camera, and the word for that follows the language.
    for language, word in (("en", "unknown"), ("de", "unbekannt")):
        listed = run("stats", language=language)
        assert f"  {word}: 3\n" in listed, listed

    # Supply an unnamed face on each duplicate without running Vision. The FTS
    # trigger calls folio_fold, for which lower() suffices on this ASCII fixture.
    with closing(sqlite3.connect(database)) as db:
        db.create_function("folio_fold", 1, str.lower)
        with db:
            db.execute("""
                INSERT INTO face (assetId, x, y, w, h)
                SELECT asset.id, 0.1, 0.2, 0.3, 0.4 FROM asset
                JOIN file ON file.id = asset.fileId WHERE file.name = 'same.png'
            """)

        def duplicates():
            return db.execute("""
                SELECT asset.uuid, asset.title, person.name FROM asset
                JOIN file ON file.id = asset.fileId
                JOIN folder ON folder.id = file.folderId
                JOIN face ON face.assetId = asset.id
                LEFT JOIN person ON person.id = face.personId
                WHERE file.name = 'same.png' ORDER BY folder.path
            """).fetchall()

        before = duplicates()
        assert len(before) == 2, before
        first, second = (row[0] for row in before)
        for command in [
            ("caption", "same.png", "--title", "Wrong"),
            ("people", "name", "same.png", "1", "Wrong"),
            ("people", "faces", "same.png"),
            ("similar", "same.png"),
        ]:
            output = run(*command, expected=1)
            for value in (first, second, "First folder/same.png", "Second/same.png"):
                assert value in output, output
            assert duplicates() == before

        assert "Foto-UUID" in run("caption", "same.png", expected=1, language="de")
        run("caption", second.upper(), "--title", "Right")
        run("people", "name", second, "1", "Ada")
        assert "Ada" in run("people", "faces", second)
        run("similar", first)
        assert duplicates() == [(first, None, None), (second, "Right", "Ada")]
        listed = run("people", "list")
        assert listed == "Ada: 1\n2 faces, 1 of them without a name\n", listed
        listed = run("stats")
        assert "Faces: 2, people: 1\n" in listed and "With a place: 0\n" in listed, listed
        assert "Unique" in run("caption", "unique.png")

    broken = photos / "Second" / "same.png.xmp"
    broken.write_bytes(b"invalid XMP")
    for action in ("on", "write"):
        output = run("sidecars", action, expected=1)
        assert "same.png.xmp" in output and "Still to write: 1" in output, output
        assert broken.read_bytes() == b"invalid XMP"
    broken.unlink()
    with (catalog / ".sidecar-writer.lock").open("r+") as writer:
        fcntl.flock(writer, fcntl.LOCK_EX | fcntl.LOCK_NB)
        assert "already being written" in run("sidecars", "write", expected=1)
        assert not broken.exists()
    run("sidecars", "write")
    assert b"Right" in broken.read_bytes()
    assert "Still to write: 0" in run("sidecars", "status")

    for command in (("export",), ("external", "send")):
        help_text = " ".join(run(*command, "--help").split())
        assert "people, title and description" in help_text, help_text

    for language, phrase in (("en", "Number files"), ("de", "Dateien nummerieren")):
        help_text = " ".join(run("export", "--help", language=language).split())
        assert "--private" in help_text and phrase in help_text, help_text

    # Private sharing must override both filename and visible watermark, in either argument order.
    ordinary, private = root / "Ordinary", root / "Private"
    run("export", "--search", "unique.png", "--name", "{name}", "--to", ordinary)
    assert b"Unique" in (ordinary / "unique.jpg").read_bytes()
    run("export", "--search", "unique.png", "--no-metadata", "--name", "plain", "--to", ordinary)
    run("export", "--all", "--name", "{name}-{rating}", "--private", "--watermark", "Ada", "--to", private)
    assert sorted(p.name for p in private.iterdir()) == ["0001.jpg", "0002.jpg", "0003.jpg"]
    # All three fixtures have identical pixels, one has a title and another a named face.
    plain = (ordinary / "plain.jpg").read_bytes()
    for path in private.iterdir():
        data = path.read_bytes()
        assert b"Unique" not in data and b"PersonInImage" not in data and b"Right" not in data
        assert data == plain, path

    # The byte after width and height in a PNG's header is its bits per channel.
    for number, (arguments, depth) in enumerate([((), 8), (("--png-depth", "8"), 8), (("--png-depth", "16"), 16)]):
        folder = root / f"PNG {number}"
        run("export", "--search", "unique.png", "--format", "png", *arguments, "--to", folder)
        assert (folder / "unique.png").read_bytes()[24] == depth, arguments
    run("export", "--all", "--format", "png", "--png-depth", "12", "--to", root / "PNG 12", expected=64)

    # A dry run resolves the actual sources and hands nothing over.
    print("CLI-12 · Dry runs leave the catalog and photos intact", flush=True)

    def photo_files():
        return {p.relative_to(photos): p.read_bytes() for p in photos.rglob("*") if p.is_file()}

    originals = photo_files()
    with closing(sqlite3.connect(database)) as db, db:
        db.execute("""
            INSERT INTO externalDeveloper (name, appPath, outputKind, outputPath, resultTypes)
            VALUES ('Trial Developer', '/nowhere/Trial.app', 'subfolder', 'Trial', 'dng')
        """)
    selected = ("--search", "same.png")
    before = database.read_bytes()
    listed = run("external", "send", *selected, "--developer", "Trial", "--dry-run")
    assert listed.count("Original: ") == 2 and listed.count("/same.png") == 2, listed
    assert "2 photos would be handed to Trial Developer." in listed, listed
    assert database.read_bytes() == before and photo_files() == originals, "CLI-12 developer"
    with closing(sqlite3.connect(database)) as db:
        assert db.execute("SELECT COUNT(*) FROM externalHandoff").fetchone() == (0,)

    # An image editor gets TIFFs, and none is made if nothing could open it. It does not
    # make the name of the only RAW developer necessary.
    with closing(sqlite3.connect(database)) as db, db:
        db.execute("""
            INSERT INTO externalDeveloper (name, appPath, input, outputKind, outputPath, resultTypes)
            VALUES ('Trial Editor', '/nowhere/Editor.app', 'developed', 'beside', '', 'tiff')
        """)
    assert "handed to Trial Developer" in run("external", "send", *selected, "--dry-run")
    listed = run("external", "list")
    assert "Gets: the original" in listed and "Gets: the developed photo as a TIFF" in listed, listed
    before = database.read_bytes()
    dry = ("external", "send", *selected, "--developer", "Trial Editor", "--dry-run")
    assert run(*dry).count("Create TIFF from") == 2
    moved = photos / "Second" / "same.png"
    moved.rename(root / "away.png")
    assert "Nicht erreichbar: same.png" in run(*dry, language="de")
    (root / "away.png").rename(moved)
    assert database.read_bytes() == before and photo_files() == originals, "CLI-12 editor"
    assert "/nowhere/Editor.app" in run("external", "send", *selected, "--developer", "Trial Editor", expected=1)
    assert not list(photos.rglob("*-Edit*"))

    # A file that loses its end after the import is found, noted and acquitted once it is
    # whole again. A PNG cannot be checked, which is no error.
    whole = tiff()
    scan = root / "Scans" / "scan.tif"
    scan.parent.mkdir()
    scan.write_bytes(whole)
    assert "damaged" not in run("import", scan.parent)
    assert "1 original checked · no damage found · 3 cannot be checked" in run("check", "--all")
    scan.write_bytes(whole[:-1000])
    for depth in ((), ("--quick",)):
        listed = run("check", "--all", *depth, expected=1)
        assert "1 damaged" in listed and "scan.tif: File incomplete, at least 1 kB missing" in listed, listed
    assert "Damaged files: 1\n" in run("stats")
    assert "scan.tif: Datei unvollständig" in run("check", "--search", "scan", expected=1, language="de")
    scan.write_bytes(whole)
    assert "1 no longer damaged" in run("check", "--all")
    assert "Damaged files: 0\n" in run("stats")

    destination = root / "Shared"
    destination.mkdir()
    foreign = destination / "catalog-other.sqlite"
    with closing(sqlite3.connect(foreign)) as db:
        db.execute("CREATE TABLE unrelated(id INTEGER PRIMARY KEY)")
    other = foreign.read_bytes()
    for _ in range(2):
        run("backup", "create", "--folder", destination, "--keep", "1")
    assert foreign.read_bytes() == other
    listed = run("backup", "list", "--folder", destination)
    backup, = destination.glob("Folio-*/catalog-*.sqlite")
    assert str(backup) in listed and foreign.name not in listed, listed
    # The shell leaves the ~ of a quoted path for the program to expand.
    assert run("backup", "list", "--folder", "~/Shared") == listed
    run("backup", "verify", backup)
    run("backup", "verify")

    # Inspection must neither apply a pending restore nor create preview folders.
    inspection = root / "Inspection.folio"
    inspection.mkdir()
    (inspection / ".catalog.lock").touch()
    db_path = inspection / "catalog.sqlite"
    db_path.write_bytes(backup.read_bytes())
    staged = inspection / "catalog.restore.sqlite"
    staged.write_bytes(backup.read_bytes())
    before = {f.name: f.read_bytes() for f in inspection.iterdir()}
    for command in [("stats",), ("people", "list"), ("sidecars", "status"), ("caption", "unique.png"),
                    ("external", "list"), ("external", "send", "--search", "same.png", "--dry-run"),
                    ("backup", "verify")]:
        run(*command, catalog=inspection)
    assert {f.name: f.read_bytes() for f in inspection.iterdir()} == before

    # A missing migration must never be repaired by an inspection.
    staged.unlink()
    with closing(sqlite3.connect(db_path)) as db, db:
        db.execute("DELETE FROM grdb_migrations WHERE rowid = (SELECT max(rowid) FROM grdb_migrations)")
    old = db_path.read_bytes()
    assert "schema" in run("stats", catalog=inspection, expected=1)
    assert "Schema" in run("stats", catalog=inspection, expected=1, language="de")
    assert db_path.read_bytes() == old and not (inspection / "backups").exists()
    # A package cannot supply its own local approval. A one-command override
    # never turns into a permanent permission.
    foreign_catalog = root / "Foreign.folio"
    foreign_catalog.mkdir()
    (foreign_catalog / ".catalog.lock").touch()
    (foreign_catalog / "catalog.sqlite").write_bytes(backup.read_bytes())
    run("caption", "unique.png", "--title", "Local edit", catalog=foreign_catalog)
    for command in [("sidecars", "on"), ("external", "collect"),
                    ("export", "--all", "--to", root / "Blocked")]:
        assert "Restricted catalog" in run(*command, catalog=foreign_catalog, expected=1)
    assert not (root / "Blocked").exists()
    run("export", "--all", "--to", root / "Allowed", "--trust-catalog", catalog=foreign_catalog)
    assert "Eingeschränkter Katalog" in run("sidecars", "write", catalog=foreign_catalog, expected=1, language="de")
    run("caption", "unique.png", "--title", "Later")
    run("backup", "restore", backup)
    assert "Restricted catalog" in run("sidecars", "write", expected=1)
    assert "Unique" in run("caption", "unique.png")
    assert "Backups: 1" in run("stats")


if __name__ == "__main__":
    executable = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(".build/debug/folio-cli")
    with tempfile.TemporaryDirectory(prefix="folio-cli-") as directory:
        check(executable.resolve(), Path(directory))
    print("CLI regression checks passed.")
