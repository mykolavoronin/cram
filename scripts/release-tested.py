#!/usr/bin/env python3
"""The release checks GitHub's Mac can't pass, and that passed on a Mac with a screen.

GitHub's Macs have no graphics card, no Retina screen and no permission for notifications, so a few web features and
the snapshots can't pass there. Tests/release-tested/<version>.txt names each of them, tested elsewhere:

  <the tested commit's full id>
  <the day, 2026-12-25>
  <a web feature's scenario, or "snapshots">: <why it can't pass on GitHub's Mac>

It counts only while nothing but texts changed since that commit. Everything it doesn't name still stops the release.

  release-tested.py <version> snapshots               exits 0 and prints why when the snapshots passed elsewhere
  release-tested.py <version> web-features <result>   the same when every failure in web-features.txt is a named one
"""
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
# What may differ between the tested commit and the released one.
TEXTS = ("CHANGELOG.md", "README.md", "docs/", "Tests/release-tested/")


def git(root, *args):
    return subprocess.run(["git", "-C", str(root), *args], capture_output=True, text=True)


def read(root, version):
    """The checks that passed elsewhere with why each needed to, and the line about them. ValueError when none count."""
    record = Path(root) / "Tests/release-tested" / f"{version}.txt"
    if not record.is_file():
        raise ValueError(f"no record in Tests/release-tested for {version}")
    lines = [line.strip() for line in record.read_text(encoding="utf-8").splitlines() if line.strip()]
    commit, day = (lines + ["", ""])[:2]
    if not re.fullmatch(r"[0-9a-f]{40}", commit) or not re.fullmatch(r"\d{4}-\d\d-\d\d", day):
        raise ValueError(f"{record.name} needs a commit's full id on its first line and the day on its second")
    checks = {}
    for line in lines[2:]:
        name, colon, why = line.partition(":")
        if not colon or not why.strip() or not re.fullmatch(r"[a-z0-9-]+", name):
            raise ValueError(f"{record.name} needs a check's name, a colon and why: {line}")
        checks[name] = why.strip()
    if git(root, "cat-file", "-e", f"{commit}^{{commit}}").returncode:
        # The Release workflow checks out one commit only.
        git(root, "fetch", "--quiet", "--depth=1", "origin", commit)
    # Both names of a moved file, so one can't leave the app's code unseen.
    diff = git(root, "diff", "--name-only", "--no-renames", commit, "HEAD")
    if diff.returncode:
        raise ValueError(f"{record.name} names a commit that isn't here: {commit}")
    changed = [f for f in diff.stdout.splitlines() if not f.startswith(TEXTS)]
    if changed:
        raise ValueError(f"{len(changed)} files changed since the tested commit {commit[:8]}, such as {changed[0]}")
    return checks, f"passed on another Mac on {day}, on commit {commit[:8]}"


def failures(result):
    """The failed scenarios in web-features.txt. ValueError for a run that didn't get to its end."""
    text = Path(result).read_text(encoding="utf-8") if Path(result).is_file() else ""
    count, names = re.search(r"^passed \d+,.*\bfailed (\d+)", text, re.M), re.search(r"^failed:(.*)$", text, re.M)
    failed = names[1].split() if names else []
    if not count or not failed or int(count[1]) != len(failed) or "result: failed" not in text:
        raise ValueError(f"{result} doesn't name what failed")
    return failed


def accepted(root, version, what, result=None):
    """What to print when the release may go on; ValueError with the reason when not."""
    if what == "web-features":
        failed = failures(result)
        checks, about = read(root, version)
        unknown = [name for name in failed if name not in checks]
        if unknown:
            raise ValueError(f"failed, and not {about}: {' '.join(unknown)}")
        return "\n".join(f"{name}: {about} ({checks[name]})" for name in failed)
    checks, about = read(root, version)
    if "snapshots" not in checks:
        raise ValueError("the snapshots aren't in the record")
    return f"{about} ({checks['snapshots']})"


if __name__ == "__main__":
    args = sys.argv[1:]
    if [len(args), *args[1:2]] not in ([2, "snapshots"], [3, "web-features"]):
        sys.exit(__doc__)
    try:
        print(accepted(ROOT, *args))
    except ValueError as error:
        sys.exit(str(error))
