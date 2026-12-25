"""Build the static Folio site from the project manuals and branding."""

import argparse
import json
import re
import shutil
import subprocess
from html.parser import HTMLParser
from pathlib import Path
from string import Template
from urllib.parse import unquote, urlsplit

SITE = Path(__file__).resolve().parent
REPO = "https://github.com/HendrikReh/Folio"
BASE = "https://hendrikreh.github.io/Folio"
# German first, as in FolioCore.L10n and text.json.
MANUALS = {
    "manual": ("Handbuch", "Manual"),
    "developer": ("Entwicklerhandbuch", "DeveloperGuide"),
    "test": ("Testhandbuch", "TestManual"),
}


def read(path):
    return path.read_text(encoding="utf-8")


def sized(root, html):
    """Link each screenshot to its full size and reserve its space while the page loads."""
    def add(match):
        head = (root / "docs" / match[1]).read_bytes()[:30]
        if head[12:16] != b"VP8X":
            raise ValueError(f"{match[1]} is no extended WebP file")
        width, height = (int.from_bytes(head[i:i + 3], "little") + 1 for i in (24, 27))
        return f'<a href="{match[1]}"><img width="{width}" height="{height}" loading="lazy" src="{match[1]}"{match[2]}></a>'
    return re.sub(r'<img src="(assets/screens/[^"]+\.webp)"([^>]*?) ?/?>', add, html)


def manual(root, name, alternate):
    """Keep the original table of contents and GitHub-style heading IDs."""
    html = subprocess.run(
        ["pandoc", "-f", "gfm", "-t", "html5", "--wrap=none", "--syntax-highlighting=none",
         str(root / "docs" / f"{name}.md")],
        check=True, capture_output=True, encoding="utf-8",
    ).stdout
    for pair in MANUALS.values():
        for other in pair:
            html = html.replace(f'href="{other}.md', f'href="{other}.html')
    html = html.replace('href="../', f'href="{REPO}/blob/main/')
    html = html.replace('href="assets/', f'href="{REPO}/blob/main/docs/assets/')
    html = sized(root, html)

    # Each chapter links directly to the translated manual's own fragment.
    other_text = read(root / "docs" / f"{alternate}.md")
    translations = dict(re.findall(r"\]\(#((\d+)-[^)]+)\)", other_text))
    for fragment, number in translations.items():
        html = html.replace(f'<h2 id="{number}-', f'<h2 data-alternate="{alternate}.html#{fragment}" id="{number}-')

    # The site header provides the language link above each manual.
    html = re.sub(r"<p><em>(English|Deutsch): .*?</em></p>", "", html, count=1)
    intro, contents, chapters = html.split("<h2 ", 2)
    label, links = contents.split("</h2>", 1)
    summary = label.split(">", 1)[1]
    return f"""
    <div class="wrap reader">
      <details class="contents" open>
        <summary>{summary}</summary>
        <nav aria-label="{summary}">{links}</nav>
      </details>
      <article>{intro}<h2 {chapters}</article>
    </div>""".strip()


class References(HTMLParser):
    """Check links in the final HTML including translated chapter fragments."""

    def __init__(self):
        super().__init__()
        self.ids = set()
        self.urls = []

    def handle_starttag(self, tag, attrs):
        for key, value in attrs:
            if key == "id":
                self.ids.add(value)
            if key in ("href", "src", "data-alternate"):
                self.urls.append(value)


def check_links(output):
    pages = {}
    for path in output.iterdir():
        if path.suffix in (".html", ".svg"):
            page = References()
            page.feed(read(path))
            pages[path.name] = page
    for name, page in pages.items():
        for url in page.urls:
            link = urlsplit(url)
            if link.scheme or link.netloc:
                continue
            target = link.path or name
            if (not (output / target).is_file()
                    or link.fragment and unquote(link.fragment) not in pages[target].ids):
                raise ValueError(f"{name} has a broken link to {url}")


def build(root, output):
    if not shutil.which("pandoc"):
        raise SystemExit("Install Pandoc 3.8 or later to render the Markdown manuals.")
    version = re.search(r'let version = "([\d.]+)"', read(root / "Sources/FolioCore/AppInfo.swift"))[1]
    assets = f"{REPO}/releases/download/v{version}"
    download = f"{assets}/Folio-{version}-macOS-arm64.zip"
    checksum = f"{assets}/SHA256SUMS"
    layout = Template(read(SITE / "layout.html"))
    homepage = Template(read(SITE / "home.html"))
    text = json.loads(read(SITE / "text.json"))
    (output / "assets").mkdir(parents=True, exist_ok=True)
    shutil.copytree(SITE / "cover", output / "assets" / "cover", dirs_exist_ok=True)
    for asset in ("folio-mark.svg", "favicon.svg", "favicon.ico"):
        shutil.copyfile(root / "Branding" / asset, output / "assets" / asset)
    for asset in ("folio-banner.png", "github-social-preview-camera.png"):
        shutil.copyfile(root / "docs" / "assets" / asset, output / "assets" / asset)
    shutil.copytree(root / "docs" / "assets" / "screens", output / "assets" / "screens",
                    ignore=shutil.ignore_patterns("*.md"), dirs_exist_ok=True)
    for file in ("icons.svg", "style.css", "site.js"):
        shutil.copyfile(SITE / file, output / file)
    shutil.copyfile(root / "LICENSE", output / "LICENSE.txt")
    (output / ".nojekyll").touch()

    for i, lang in enumerate(("de", "en")):
        words = {key: pair[i] for key, pair in text.items()}
        words.update(lang=lang, base=BASE, repo=REPO, version=version,
                     download_url=download, checksum_url=checksum)
        words.update({key: pair[i] + ".html" for key, pair in MANUALS.items()})
        words["home"] = ("de.html", "index.html")[i]
        words["description"] = words["summary"]
        # Link to chapters by number so the localized titles stay in the manual.
        chapters = read(root / "docs" / (MANUALS["manual"][i] + ".md"))
        for key, number in (("first", 2), ("organize", 6), ("develop", 8), ("export", 11), ("offline", 12)):
            words[key + "_id"] = re.search(rf"\]\(#({number}-[^)]+)\)", chapters)[1]

        for key, (de, en) in {"home": ("de", "index"), **MANUALS}.items():
            page = words.copy()
            page.update(german=de + ".html", english=en + ".html", canonical=words[key])
            page.update(home_style="", brand_src="folio-mark.svg", brand_width=40, brand_label="Folio", brand_alt="")
            if key == "home":
                page.update(brand_src="cover/folio-logo-transparent.png", brand_width=110,
                            brand_label="", brand_alt="Folio")
                page["home_style"] = (
                    '\n  <link rel="stylesheet" href="assets/cover/front.css">'
                    '\n  <link rel="apple-touch-icon" href="assets/cover/icon_256x256.png">'
                    '\n  <meta name="theme-color" content="#f8f7ff">'
                )
                page["body"] = homepage.substitute(words)
                if lang == "en":
                    page["canonical"] = ""
            else:
                page["body"] = manual(root, MANUALS[key][i], MANUALS[key][1 - i])
                title = re.search(r"<h1 [^>]+>(.*?)</h1>", page["body"])[1]
                page.update(title=title, description=f"{title} · {version}")
            html = layout.substitute(page).replace(f'<a lang="{lang}"', f'<a aria-current="page" lang="{lang}"')
            (output / words[key]).write_text(html, encoding="utf-8")
    for name in ("de", "index", *MANUALS["manual"]):
        links = References()
        links.feed(read(output / f"{name}.html"))
        if download not in links.urls or checksum not in links.urls:
            raise ValueError(f"{name}.html needs the Mac ZIP and checksum for {version}")
    check_links(output)
    print(f"Built Folio {version} and verified local links in {output}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("project", type=Path, nargs="?", default=SITE.parent,
                        help="Checkout containing Folio's Swift sources, manuals and branding")
    parser.add_argument("--output", type=Path, default=SITE.parent / ".build" / "pages")
    args = parser.parse_args()
    build(args.project.resolve(), args.output.resolve())
