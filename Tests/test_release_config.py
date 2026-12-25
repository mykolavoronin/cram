#!/usr/bin/env python3
"""Cram updates from its own releases with its own key (docs/cram-releases.md), never from Cra's."""
import base64
import os
from pathlib import Path
import plistlib
import re
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
UPSTREAM_KEY = "/ZvLn/gEyw0MSGRKJif47YTqQPI1WhxGYbF/nOBHu7E="
# RFC 8032, section 7.1, test 1.
SEED = base64.b64encode(bytes.fromhex("9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60")).decode()
PUBLIC = base64.b64encode(bytes.fromhex("d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a")).decode()
OTHER = base64.b64encode(b"\1" * 32).decode()


def clean_env(**extra):
    env = {k: v for k, v in os.environ.items() if not k.startswith(("CRA_", "SPARKLE_"))}
    return dict(env, **extra)


def config(name):
    return subprocess.run(["bash", "-c", 'source scripts/release-config.sh; printf %s "${!1}"', "_", name], cwd=ROOT,
                          env=clean_env(), capture_output=True, text=True, check=True).stdout


class ReleaseConfigTests(unittest.TestCase):
    def stamp(self, arch="arm64", **env):
        with tempfile.TemporaryDirectory() as folder:
            plist = Path(folder) / "Info.plist"
            plist.write_bytes((ROOT / "resources/Info.plist").read_bytes())
            result = subprocess.run(["python3", "-I", str(ROOT / "scripts/stamp-update-feed.py"), str(plist), arch],
                                    env=clean_env(**env), capture_output=True, text=True)
            return result, plistlib.loads(plist.read_bytes())

    def test_a_release_updates_from_cram_with_crams_key(self):
        before = plistlib.loads((ROOT / "resources/Info.plist").read_bytes())
        for arch, feed in (("arm64", "appcast.xml"), ("x86_64", "appcast-intel.xml")):
            with self.subTest(arch=arch):
                result, info = self.stamp(arch, CRA_RELEASE="1", CRA_REPO=config("CRA_REPO"), CRA_UPDATE_PUBLIC_KEY=PUBLIC)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(info["SUFeedURL"],
                                 "https://github.com/mykolavoronin/cram/releases/latest/download/" + feed)
                self.assertEqual(info["SUPublicEDKey"], PUBLIC)
                self.assertEqual({k: v for k, v in info.items() if k not in ("SUFeedURL", "SUPublicEDKey")},
                                 {k: v for k, v in before.items() if k not in ("SUFeedURL", "SUPublicEDKey")})

    def test_a_dev_build_has_no_feed(self):
        result, info = self.stamp()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("SUFeedURL", info)

    def test_a_release_stops_without_crams_key_or_repository(self):
        for repo, key in (("mykolavoronin/cram", ""), ("mykolavoronin/cram", UPSTREAM_KEY),
                          ("mykolavoronin/cram", "bm90IGEga2V5"), ("crabrowser/cra", PUBLIC), ("", PUBLIC)):
            with self.subTest(repo=repo, key=key):
                result, _ = self.stamp(CRA_RELEASE="1", CRA_REPO=repo, CRA_UPDATE_PUBLIC_KEY=key)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("Release stopped", result.stderr)

    def test_the_configured_key_is_crams(self):
        key = config("CRA_UPDATE_PUBLIC_KEY")
        self.assertEqual(len(base64.b64decode(key, validate=True)), 32, "scripts/release-config.sh has no update key")
        self.assertNotEqual(key, UPSTREAM_KEY)

    def check_key(self, private, public):
        return subprocess.run([str(ROOT / "scripts/check-update-key.sh")], capture_output=True, text=True,
                              env=clean_env(SPARKLE_PRIVATE_KEY=private, CRA_UPDATE_PUBLIC_KEY=public))

    def test_the_signing_key_must_be_the_one_the_app_trusts(self):
        result = self.check_key(SEED, PUBLIC)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotEqual(self.check_key(SEED, OTHER).returncode, 0)
        bad = self.check_key("not a key", PUBLIC)
        self.assertNotEqual(bad.returncode, 0)
        self.assertNotIn("not a key", bad.stdout + bad.stderr, "the secret must not be printed")

    def test_the_app_and_the_scripts_name_one_repository(self):
        swift = (ROOT / "Packages/CraCore/Sources/CraCore/UpdateSource.swift").read_text()
        self.assertIn('repository = "%s"' % config("CRA_REPO"), swift)
        for name in ("scripts/install.sh", ".github/release-notes-unsigned.md"):
            self.assertIn(config("CRA_REPO"), (ROOT / name).read_text(), name)

    def test_nothing_that_ships_an_update_names_cras_releases(self):
        # Merging a newer Cra can bring one back. fetch-engine.sh isn't here: the engine does come from Cra.
        for name in ("build", "release", "appcast", "delta-bases", "promote", "feed-counts", "install"):
            text = (ROOT / ("scripts/%s.sh" % name)).read_text()
            self.assertIsNone(re.search(r"crabrowser/cra\b", text), "scripts/%s.sh names Cra's repository" % name)
        for name in ("Sources/Cra/Services/SoftwareUpdater.swift",
                     "Packages/CraCore/Sources/CraCore/UpdateChangelog.swift"):
            self.assertNotIn("crabrowser/cra/", (ROOT / name).read_text(), name)


if __name__ == "__main__":
    unittest.main()
