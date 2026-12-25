#!/usr/bin/env python3
"""Points a built app's Info.plist at Cram's own updates (scripts/release-config.sh, docs/cram-releases.md):

  usage: stamp-update-feed.py <Info.plist> <arm64|x86_64>     with CRA_REPO, CRA_UPDATE_PUBLIC_KEY and CRA_RELEASE

A release (CRA_RELEASE=1) gets its CPU's feed and the key its updates must be signed with, and stops without a key or
with Cra's: such a copy would refuse every Cram update. Any other build gets no feed, so it never replaces itself.
"""
import base64
import binascii
import os
import plistlib
import re
import sys

UPSTREAM = "crabrowser/cra"
UPSTREAM_KEY = "/ZvLn/gEyw0MSGRKJif47YTqQPI1WhxGYbF/nOBHu7E="


def valid_key(key):
    try:
        return len(base64.b64decode(key, validate=True)) == 32
    except (binascii.Error, ValueError):
        return False


def stamp(info, arch, repo, key, release):
    if not release:
        info.pop("SUFeedURL", None)
        return info
    if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repo) or repo.lower() == UPSTREAM:
        sys.exit("Release stopped: CRA_REPO is %r, not Cram's repository (scripts/release-config.sh)" % repo)
    if not valid_key(key) or key == UPSTREAM_KEY:
        sys.exit("Release stopped: CRA_UPDATE_PUBLIC_KEY isn't Cram's update key (docs/cram-releases.md)")
    suffix = {"arm64": "", "x86_64": "-intel"}[arch]
    info["SUFeedURL"] = "https://github.com/%s/releases/latest/download/appcast%s.xml" % (repo, suffix)
    info["SUPublicEDKey"] = key
    return info


def main():
    path, arch = sys.argv[1:3]
    with open(path, "rb") as f:
        info = plistlib.load(f)
    stamp(info, arch, os.environ.get("CRA_REPO", ""), os.environ.get("CRA_UPDATE_PUBLIC_KEY", ""),
          os.environ.get("CRA_RELEASE") == "1")
    with open(path, "wb") as f:
        plistlib.dump(info, f, sort_keys=False)


if __name__ == "__main__":
    main()
