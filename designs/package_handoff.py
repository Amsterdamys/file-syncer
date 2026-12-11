#!/usr/bin/env python3
"""Build the approved offline design handoff, or verify it with --check."""

import argparse
import hashlib
import os
import posixpath
import re
import tempfile
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import unquote, urlsplit
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

DESIGNS = Path(__file__).resolve().parent
ARCHIVE = DESIGNS / "file-syncer-design-handoff.zip"

# Include only the design sources and exports the reviewer publishes. Local
# review downloads, historical ZIPs and private project files stay outside it.
SOURCES = {
    "": """
        index.html README.md FEATURES.md features.html handoff.css
        build_handoff.cjs package_handoff.py
    """,
    "review": "index.html review.js review.css catalog.js catalog.json features.json",
    "mobile": """
        GUIDE.md guide.html index.html atlas.html screens.json overview.png export.cjs
        assets/app-icon.svg mobile.css preview.js reviewer.css send.css send.js
        settings.css settings.js symbols.js transfers.css transfers.js
    """,
    "desktop": """
        GUIDE.md guide.html index.html atlas.html screens.json overview.png export.cjs
        atlas.css desktop.css desktop.js home.css home.js preferences.css preferences.js
    """,
    "redesign/assets": "app-icon-ios.svg status-symbol.svg app-icon-1024.png",
    "screenshots": "README.md",
}

SCREEN_NAMES = {
    "mobile": re.compile(r"screens/(?:android|iphone|ipad)-[a-z0-9-]+\.png"),
    "desktop": re.compile(r"screens/(?:mac|windows)-[a-z0-9-]+\.png"),
    "screenshots": re.compile(r"(?:mobile/phone|desktop/mac)-[0-9]{2}-[a-z0-9-]+\.png"),
}


class PageLinks(HTMLParser):
    def __init__(self, content):
        super().__init__()
        self.images = []
        self.links = []
        self.feed(content)
        self.close()

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == "img" and attrs.get("src"):
            self.images.append(attrs["src"])
        for key in ("href", "src"):
            if attrs.get(key):
                self.links.append(attrs[key])


def published_files():
    names = {
        posixpath.join(folder, filename)
        for folder, filenames in SOURCES.items()
        for filename in filenames.split()
    }
    for area, pattern in SCREEN_NAMES.items():
        page = "README.md" if area == "screenshots" else "atlas.html"
        index = DESIGNS / area / page
        images = PageLinks(index.read_text(encoding="utf-8")).images
        exported = [image for image in images if pattern.fullmatch(image)]
        if not exported or len(set(exported)) != len(exported):
            raise ValueError(f"Expected unique published images in {area}/{page}")
        names.update(posixpath.join(area, image) for image in exported)

    for name in names:
        source = DESIGNS / name
        if source.resolve() != source or not source.is_file():
            raise ValueError(f"Expected design file {name}")
    return sorted(names)


def check_links(names):
    """Product prototypes and their resources must resolve without a checkout."""
    members = set(names)
    for name in names:
        source = DESIGNS / name
        if source.suffix not in {".html", ".md", ".css"}:
            continue
        content = source.read_text(encoding="utf-8")
        links = PageLinks(content).links if source.suffix != ".css" else []
        if source.suffix == ".md":
            links += re.findall(r"\]\(([^\s)]+)\)", content)
        if source.suffix == ".css":
            links += re.findall(r"""url\(\s*['"]?([^'"\s)]+)['"]?\s*\)""", content)
        for link in links:
            url = urlsplit(link)
            if url.scheme or not url.path:
                continue
            target = posixpath.normpath(posixpath.join(posixpath.dirname(name), unquote(url.path)))
            # Native source and engineering notes resolve when unpacked into the
            # Flutter checkout. A standalone copy still contains all design UI.
            if target.startswith("../") and not target.startswith("../../"):
                if (DESIGNS.parent / "app").is_dir() and not (DESIGNS / target).exists():
                    raise ValueError(f"Missing repository reference in {name}: {link}")
                continue
            if target == ARCHIVE.name:
                continue  # The download is present next to the handoff in the project.
            if target not in members and not any(item.startswith(target + "/") for item in members):
                raise ValueError(f"Missing offline link in {name}: {link}")


def verify(path, files):
    with ZipFile(path) as bundle:
        if bundle.namelist() != ["designs/" + file for file in files]:
            raise ValueError("Archive members differ from the published design inventory")
        for file in files:
            source = (DESIGNS / file).read_bytes()
            extracted = bundle.read("designs/" + file)
            if hashlib.sha256(source).digest() != hashlib.sha256(extracted).digest():
                raise ValueError(f"Archived bytes differ from {file}")


def publish(files):
    with tempfile.TemporaryDirectory(dir=DESIGNS, prefix=".handoff-build-") as staging:
        candidate = Path(staging) / ARCHIVE.name
        with ZipFile(candidate, "w") as bundle:
            for file in files:
                member = ZipInfo("designs/" + file, date_time=(1980, 1, 1, 0, 0, 0))
                member.create_system = 3
                member.external_attr = 0o100644 << 16
                bundle.writestr(member, (DESIGNS / file).read_bytes(),
                                compress_type=ZIP_DEFLATED, compresslevel=9)
        verify(candidate, files)
        os.replace(candidate, ARCHIVE)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="verify the existing ZIP against the design directory")
    args = parser.parse_args()
    files = published_files()
    check_links(files)
    if args.check:
        verify(ARCHIVE, files)
    else:
        publish(files)
    print(f"Verified {ARCHIVE.name}: {len(files)} files, {ARCHIVE.stat().st_size:,} bytes")


if __name__ == "__main__":
    main()
