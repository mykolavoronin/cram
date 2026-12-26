#!/usr/bin/env python3
"""CHANGELOG.md, the version history GitHub and the app share (docs/cram-releases.md, "The version history").

  changelog.py check             the file's form: what the app's reader (CraCore VersionHistory) and GitHub expect
  changelog.py notes <version>   that version's notes; stops when it has none
  changelog.py release <version> [--signed]
                                 the text of its GitHub release: the notes, then how to install
"""
import datetime
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
FILE = ROOT / "CHANGELOG.md"
SIGNED = """## Install

Download `Cram.dmg` (Apple silicon) or `Cram-Intel.dmg` (Intel) below, open it and drag Cram to Applications.
"""
HEADING = re.compile(r"## (\d+\.\d+\.\d+) \((\d{4}-\d{2}-\d{2})\)")
SECTIONS = ("New", "Better", "Fixed", "Good to know")


def versions(text):
    """[(version, date, body)], in the file's order."""
    found, body = [], None
    for line in text.splitlines():
        if line.startswith("## "):
            match = HEADING.fullmatch(line)
            if not match:
                raise ValueError("not a version heading, as in '## 1.0.0 (2026-12-25)': " + line)
            body = []
            found.append((match[1], match[2], body))
        elif body is not None:
            body.append(line)
    return [(v, d, "\n".join(b).strip()) for v, d, b in found]


def check(text):
    entries = versions(text)
    if not entries:
        raise ValueError("no versions")
    numbers = [tuple(map(int, v.split("."))) for v, _, _ in entries]
    if any(a <= b for a, b in zip(numbers, numbers[1:])):
        raise ValueError("versions go newest first, each once")
    for version, date, body in entries:
        datetime.date.fromisoformat(date)
        section, intro, items = None, 0, 0
        for line in filter(None, map(str.strip, body.splitlines())):
            if line.startswith("### "):
                section = line[4:]
                if section not in SECTIONS:
                    raise ValueError("%s: a section is one of %s, not %r" % (version, ", ".join(SECTIONS), section))
            elif line.startswith("- "):
                items += 1
                if section is None:
                    raise ValueError("%s: an item before the first section: %s" % (version, line))
            elif section is None:
                intro += 1
            else:
                raise ValueError("%s: one line for each item, starting with '- ': %s" % (version, line))
        if intro != 1 or not items:
            raise ValueError("%s needs one line that sums it up, then sections with items" % version)


def notes(text, version):
    """The version's notes as GitHub shows them, without the symbols the app draws; None when it has none."""
    body = {v: b for v, _, b in versions(text)}.get(version)
    return body and re.sub(r" *<!--.*?-->", "", body)


def release(text, version, signed):
    body = notes(text, version)
    if body is None:
        return None
    install = SIGNED if signed else (ROOT / ".github/release-notes-unsigned.md").read_text(encoding="utf-8")
    return "%s\n\nFor macOS 14 and later, on Apple silicon and Intel.\n\n%s" % (body, install.strip())


def main():
    args = sys.argv[1:]
    signed = "--signed" in args
    args = [a for a in args if a != "--signed"]
    text = FILE.read_text(encoding="utf-8")
    try:
        check(text)
    except ValueError as error:
        sys.exit("CHANGELOG.md: %s" % error)
    if args == ["check"]:
        print("CHANGELOG.md: fine")
    elif len(args) == 2 and args[0] in ("notes", "release"):
        out = notes(text, args[1]) if args[0] == "notes" else release(text, args[1], signed)
        if out is None:
            sys.exit("CHANGELOG.md has no entry for %s: write it before the release (docs/cram-releases.md)" % args[1])
        print(out)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
