#!/usr/bin/env python3
"""Render a release's change fragments as GitHub Release notes."""

import argparse
import re
import sys
from pathlib import Path


CATEGORIES = (
    ("added", "Added"),
    ("changed", "Changed"),
    ("fixed", "Fixed"),
    ("removed", "Removed"),
)
INSTALLATION = (
    "Universal macOS app for Apple Silicon (ARM64) and Intel (x86_64). "
    "Requires macOS 14 Sonoma or later. Signed with Developer ID and notarized "
    "by Apple. Unzip and drag Argentic.app to Applications. SHA256SUMS.txt "
    "contains the download checksum."
)


def render_notes(tag: str, changes_dir: Path) -> str:
    if not re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+", tag):
        raise ValueError("Release tag must be vMAJOR.MINOR.PATCH.")

    release_dir = changes_dir / tag
    if not release_dir.is_dir():
        raise ValueError(f"No change fragments found for {tag}: {release_dir}")
    files = sorted(release_dir.glob("*.md"))
    if not files:
        raise ValueError(f"No change fragments found for {tag}: {release_dir}")

    entries = {category: [] for category, _ in CATEGORIES}
    for path in files:
        category, separator, slug = path.stem.partition("-")
        if not separator or not slug or category not in entries:
            raise ValueError(f"Invalid change fragment name: {path.name}")
        text = path.read_text(encoding="utf-8").strip()
        if not text:
            raise ValueError(f"Empty change fragment: {path.name}")
        entries[category].append("- " + text.replace("\n", "\n  "))

    sections = [INSTALLATION]
    for category, title in CATEGORIES:
        if entries[category]:
            sections.append(f"## {title}\n\n" + "\n".join(entries[category]))
    return "\n\n".join(sections) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tag", help="release tag, e.g. v0.6.0")
    args = parser.parse_args()
    changes_dir = Path(__file__).resolve().parents[2] / "changes"
    try:
        print(render_notes(args.tag, changes_dir), end="")
    except (OSError, UnicodeError, ValueError) as error:
        print(f"Cannot generate release notes: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
