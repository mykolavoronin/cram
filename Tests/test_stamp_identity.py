#!/usr/bin/env python3
"""Cram is an app of its own beside an installed Cra (docs/cram-releases.md, "Name and identity")."""
import importlib.util
from pathlib import Path
import plistlib
import re
import struct
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "scripts/stamp-identity.py"
spec = importlib.util.spec_from_file_location("stamp_identity", SCRIPT)
stamp = importlib.util.module_from_spec(spec)
spec.loader.exec_module(stamp)


def pak(texts, version=5, encoding=1, aliases=()):
    codec = {1: "utf-8", 2: "utf-16-le"}[encoding]
    bodies = [t if isinstance(t, bytes) else t.encode(codec) for t in texts]
    head = struct.pack("<IBxxxHH", 5, encoding, len(bodies), len(aliases)) if version == 5 \
        else struct.pack("<IIB", 4, len(bodies), encoding)
    start = len(head) + 6 * (len(bodies) + 1) + 4 * len(aliases)
    index = b""
    for i, body in enumerate(bodies):
        index += struct.pack("<HI", 100 + i, start)
        start += len(body)
    index += struct.pack("<HI", 0, start)
    return head + index + b"".join(struct.pack("<HH", *a) for a in aliases) + b"".join(bodies)


class StampIdentityTests(unittest.TestCase):
    def run_script(self, *args):
        return subprocess.run(["python3", "-I", str(SCRIPT), *map(str, args)], capture_output=True, text=True)

    def stamped(self):
        with tempfile.TemporaryDirectory() as folder:
            plist = Path(folder) / "Info.plist"
            plist.write_bytes((ROOT / "resources/Info.plist").read_bytes())
            result = self.run_script("app", plist)
            self.assertEqual(result.returncode, 0, result.stderr)
            return plistlib.loads(plist.read_bytes())

    def test_the_app_shares_no_identity_with_cra(self):
        before, info = plistlib.loads((ROOT / "resources/Info.plist").read_bytes()), self.stamped()
        self.assertEqual(before["CFBundleIdentifier"], "dk.kildahl.cra")
        self.assertEqual(info["CFBundleIdentifier"], "io.github.mykolavoronin.cram")
        for key in ("CFBundleName", "CFBundleDisplayName", "CFBundleExecutable", "CraProductName", "CraDataFolder"):
            self.assertEqual(info[key], "Cram", key)
        schemes = [s for entry in info["CFBundleURLTypes"] for s in entry["CFBundleURLSchemes"]]
        self.assertIn("cram", schemes)
        self.assertLessEqual({"http", "https"}, set(schemes), "macOS lists only an app with these as a browser")
        self.assertEqual([s for s in schemes if s == "cra" or s.startswith("cra-")], [], "Cra's links stay Cra's")
        shown = [v for k, v in info.items() if k.endswith("UsageDescription")]
        shown += [s["NSMenuItem"]["default"] for s in info["NSServices"]]
        self.assertTrue(shown)
        for text in shown:
            self.assertNotRegex(text, r"\bCra\b")

    def test_a_helper_gets_the_id_and_the_name_but_keeps_its_executable(self):
        info = {"CFBundleIdentifier": "dk.kildahl.cra.helper", "CFBundleName": "Cra Helper (GPU)",
                "CFBundleExecutable": "Cra Helper (GPU)"}
        stamp.part(info)
        self.assertEqual(info, {"CFBundleIdentifier": "io.github.mykolavoronin.cram.helper",
                                "CFBundleName": "Cram Helper (GPU)", "CFBundleExecutable": "Cra Helper (GPU)"})
        self.assertEqual(stamp.own_id("dk.kildahl.crab"), "dk.kildahl.crab")

    def test_words(self):
        for text, want in (("Quit Cra?", "Quit Cram?"), ("Craft, CraDev, CRA_DATA_DIR", "Craft, CraDev, CRA_DATA_DIR"),
                           ("Cra Framework and Cra Helper (GPU)", "Cra Framework and Cra Helper (GPU)"),
                           ("Cra’yı kapat", "Cram’ı kapat"), ("Cra’da", "Cram’da"), ("Cra’s", "Cram’s"), ("Cra's own", "Cram's own")):
            self.assertEqual(stamp.rename(text), want)

    def test_data_packs(self):
        for version, encoding in ((4, 1), (5, 1), (5, 2), (4, 2)):
            with self.subTest(version=version, encoding=encoding):
                aliases = ((200, 0),) if version == 5 else ()
                data = pak(["About Cra", "Größe", "", "Cra and Cra’s"], version, encoding, aliases)
                new, changed = stamp.rename_pak(data)
                self.assertEqual(changed, 2)
                self.assertEqual(new, pak(["About Cram", "Größe", "", "Cram and Cram’s"], version, encoding, aliases))
        compressed = b"\x1e\x9b\xff\xfe Cra"
        self.assertEqual(stamp.rename_pak(pak([compressed])), (pak([compressed]), 0))
        for bad in (struct.pack("<I", 6) + b"\0" * 40, pak(["Cra"], encoding=1)[:-1]):
            with self.assertRaises(ValueError):
                stamp.rename_pak(bad)

    def test_an_engine_whose_text_moved_stops_the_build(self):
        with tempfile.TemporaryDirectory() as folder:
            version = Path(folder) / "Cra Framework.framework/Versions/Current"
            locale = version / "Resources/en.lproj"
            locale.mkdir(parents=True)
            (version / "Helpers").mkdir()
            (locale / "locale.pak").write_bytes(pak(["Nothing here"]))
            self.assertNotEqual(self.run_script("engine", version.parents[1]).returncode, 0)
            (locale / "locale.pak").write_bytes(pak(["About Cra"]))
            result = self.run_script("engine", version.parents[1])
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual((locale / "locale.pak").read_bytes(), pak(["About Cram"]))

    def test_the_download_the_installer_and_the_feed_name_the_same_files(self):
        def text(name):
            return (ROOT / name).read_text()
        for name in ("scripts/install.sh", ".github/workflows/release.yml", "scripts/release.sh", "scripts/appcast.sh",
                     "scripts/package.sh", "scripts/delta-bases.sh", "scripts/promote.sh", ".github/release-notes-unsigned.md"):
            self.assertIsNone(re.search(r"\bCra(-Intel)?\.(zip|dmg)\b", text(name)), name)
        for name in ("scripts/install.sh", ".github/workflows/release.yml"):
            for asset in ("Cram.zip", "Cram-Intel.zip"):
                self.assertIn(asset, text(name), name)

    def test_the_installer_leaves_an_installed_cra_alone(self):
        text = (ROOT / "scripts/install.sh").read_text()
        code = "\n".join(line for line in text.split("\n") if not line.lstrip().startswith("#"))
        self.assertNotRegex(code, r"\bCra\b(?!\.zip)")
        self.assertIn('"$dir/Cram.app"', code)


if __name__ == "__main__":
    unittest.main()
