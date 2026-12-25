#!/usr/bin/env python3
"""CHANGELOG.md, the version history, and the GitHub release text made from it (scripts/changelog.py)."""
from pathlib import Path
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import changelog  # noqa: E402

TWO = """# History

## 1.1.0 (2027-01-02)

Second.

### New

- **Notes.** Write. <!-- note.text -->

## 1.0.0 (2026-12-25)

First.

### Good to know

- It is new.
"""


class Changelog(unittest.TestCase):
    def test_the_file_is_in_form(self):
        changelog.check(changelog.FILE.read_text(encoding="utf-8"))

    def test_the_history_begins_with_crams_first_release(self):
        self.assertEqual(changelog.versions(changelog.FILE.read_text(encoding="utf-8"))[-1][0], "1.0.0")

    def test_one_versions_notes(self):
        self.assertEqual(changelog.notes(TWO, "1.1.0"), "Second.\n\n### New\n\n- **Notes.** Write.")
        self.assertEqual(changelog.notes(TWO, "1.0.0"), "First.\n\n### Good to know\n\n- It is new.")
        self.assertIsNone(changelog.notes(TWO, "1.2.0"))

    def test_mistakes_are_found(self):
        for was, now in (("## 1.1.0 (", "## v1.1.0 ("), ("2027-01-02", "2027-13-02"), ("## 1.1.0", "## 0.9.0"),
                         ("### New", "### Features"), ("Second.\n", ""), ("- It is new.", ""), ("- It is new.", "It is new.")):
            with self.subTest(now=now), self.assertRaises(ValueError):
                changelog.check(TWO.replace(was, now))
        changelog.check(TWO)

    def test_the_update_window_of_older_versions_finds_only_the_items(self):
        # CraCore's UpdateChangelog takes "- " lines, and a line that starts bold with the line after it.
        for signed in (False, True):
            text = changelog.release(TWO, "1.1.0", signed)
            items = [line for line in text.splitlines() if line.startswith(("- ", "**"))]
            self.assertEqual(items, ["- **Notes.** Write."])
            self.assertIn("Cram.dmg", text)

    def test_the_release_workflow_publishes_these_notes(self):
        workflow = (ROOT / ".github/workflows/release.yml").read_text()
        self.assertIn('scripts/changelog.py release "$CRA_VERSION"', workflow)
        self.assertLess(workflow.index('scripts/changelog.py notes "$CRA_VERSION"'), workflow.index("scripts/release.sh\n"))

    def test_a_version_without_notes_stops(self):
        result = subprocess.run([sys.executable, str(ROOT / "scripts/changelog.py"), "release", "99.0.0"],
                                capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("99.0.0", result.stderr)


if __name__ == "__main__":
    unittest.main()
