#!/usr/bin/env python3
"""scripts/release-tested.py: a result from another Mac counts for the tested code only."""
import importlib.util
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location("release_tested", ROOT / "scripts/release-tested.py")
tested = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tested)


class ReleaseTestedTests(unittest.TestCase):
    def setUp(self):
        place = tempfile.TemporaryDirectory()
        self.addCleanup(place.cleanup)
        self.root = Path(place.name)
        self.git("init", "-q")
        self.commit("Sources/App.swift", "one")
        self.tested = self.git("rev-parse", "HEAD")

    def git(self, *args):
        return subprocess.run(["git", "-C", str(self.root), "-c", "user.name=t", "-c", "user.email=t@example.com",
                               "-c", "commit.gpgsign=false", *args], check=True, capture_output=True, text=True).stdout.strip()

    def commit(self, name, text):
        file = self.root / name
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(text, encoding="utf-8")
        self.git("add", "-A")
        self.git("commit", "-q", "-m", name)

    def record(self, *checks, commit=None, day="2026-12-25"):
        self.commit("Tests/release-tested/1.0.0.txt", "\n".join([commit or self.tested, day, *checks]) + "\n")

    def result(self, *failed, count=None):
        file = self.root / "web-features.txt"
        file.write_text(f"web features on 1.0.0\npassed 9, failed {len(failed) if count is None else count}\n"
                        f"failed: {' '.join(failed)}\nresult: failed\n", encoding="utf-8")
        return file

    def counts(self, *args, version="1.0.0"):
        try:
            return tested.accepted(self.root, version, *(args or ("snapshots",)))
        except ValueError:
            return None

    def test_counts_while_only_texts_changed(self):
        self.record("snapshots: no Retina screen")
        self.commit("CHANGELOG.md", "the date")
        self.commit("docs/release.md", "a note")
        self.assertEqual(self.counts(), f"passed on another Mac on 2026-12-25, on commit {self.tested[:8]} (no Retina screen)")

    def test_any_other_change_ends_it(self):
        self.record("snapshots: no Retina screen")
        self.commit("Sources/App.swift", "two")
        self.assertIsNone(self.counts())

    def test_a_file_moved_into_the_docs_is_a_change(self):
        self.record("snapshots: no Retina screen")
        (self.root / "docs").mkdir()
        self.git("mv", "Sources/App.swift", "docs/App.swift")
        self.git("commit", "-q", "-m", "moved")
        self.assertIsNone(self.counts())

    def test_only_the_named_failures_are_accepted(self):
        self.record("page-colours: no graphics card", "page-notes: no permission")
        self.assertIsNotNone(self.counts("web-features", self.result("page-colours")))
        self.assertIsNotNone(self.counts("web-features", self.result("page-notes", "page-colours")))
        self.assertIsNone(self.counts("web-features", self.result("page-colours", "upload-picker")))
        self.assertIsNone(self.counts(), "the snapshots aren't named")

    def test_a_run_that_names_no_failure_is_not_accepted(self):
        self.record("page-colours: no graphics card")
        self.assertIsNone(self.counts("web-features", self.result()))
        self.assertIsNone(self.counts("web-features", self.result("page-colours", count=2)))
        self.assertIsNone(self.counts("web-features", self.root / "missing.txt"))

    def test_the_record_needs_a_commit_a_day_and_a_reason_for_each(self):
        self.assertIsNone(self.counts())
        for bad in [dict(commit="main"), dict(commit="0" * 40), dict(day="today")]:
            self.record("snapshots: no Retina screen", **bad)
            self.assertIsNone(self.counts(), bad)
        self.record("snapshots:")
        self.assertIsNone(self.counts())
        self.record("snapshots: no Retina screen")
        self.assertIsNone(self.counts(version="1.0.1"))
        self.assertIsNotNone(self.counts())


if __name__ == "__main__":
    unittest.main()
