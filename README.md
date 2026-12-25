# Folio on GitHub Pages

[English](https://hendrikreh.github.io/Folio/) · [Deutsch](https://hendrikreh.github.io/Folio/de.html) · [Folio source](https://github.com/HendrikReh/Folio/tree/main)

GitHub Pages publishes the `docs/` directory on the `gh-pages` branch.
The website source lives in `site/` on that branch. The app and the Markdown
manuals live on `main`. Updates to the app branch do not trigger a deployment.

## Update the site

Use Python 3 and Pandoc 3.8 or later. Run the following in a checkout of
`gh-pages`, replacing `../Folio` with the path to the Folio app checkout.
The builder reads the version from `AppInfo.swift`, renders the six manuals,
and checks internal links including translated chapter anchors. Each release
needs a fresh build from the matching app checkout. The builder checks that
both homepages and user manuals link to the matching Mac ZIP and SHA-256 file. It copies
the public branding, the screenshots and the license. It does not read the private photo library.

```sh
python3 site/build.py ../Folio --output docs
python3 -m http.server 8000 --bind 127.0.0.1 --directory docs
```

Open [the preview](http://127.0.0.1:8000/). Check both languages, the
release link, and the chapter links on narrow and wide screens. Stop the
server with Control-C. Review the changes to `site/` and `docs/` together.
Run Folio’s local checks from the app checkout before pushing. A push to
`gh-pages` publishes the updated site.

Edit the copy in `site/text.json` with German first and English second.
Keep changes to the manuals in the paired Markdown files on `main` and
regenerate the HTML. The camera comes from the right side of the README
banner. The site uses relative asset URLs to work under the project path.
