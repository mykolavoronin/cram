#!/usr/bin/env python3
"""Gives a built app Cram's name and identity (docs/cram-releases.md, "Name and identity"). The sources keep Cra's, so a
merge from Cra changes nothing here. Cram has a bundle ID, an executable and a data folder of its own: it runs beside an
installed Cra, never reads or writes Cra's data, and never answers for it.

  usage: stamp-identity.py app <Info.plist>          the app's own Info.plist
         stamp-identity.py part <Info.plist>...      a plug-in's or helper's: only the bundle ID and the shown name
         stamp-identity.py engine <framework>        the engine's helpers, and the engine's own text (its locale.pak files)
         stamp-identity.py strings <Resources>       the translated permission prompts (InfoPlist.strings) and Cra.sdef
         stamp-identity.py print name|id|folder
"""
import plistlib
import re
import struct
import sys
from pathlib import Path

NAME = "Cram"
BUNDLE_ID = "io.github.mykolavoronin.cram"
FOLDER = "Cram"
UPSTREAM_ID = "dk.kildahl.cra"
# The word, as ProductName.swift finds it. The engine's files keep their names: "Cra Framework", "Cra Helper".
WORD = re.compile(r"(?<![A-Za-z0-9_])Cra(?![A-Za-z0-9_])(?! Framework| Helper)(?:([’'])(?:[yns](?=[aeıiuü])|y(?=[ls])))?")


def rename(text):
    """Cram for Cra. Turkish drops the letter that parted two vowels: "Cra’yı" is "Cram’ı"."""
    return WORD.sub(lambda m: NAME + (m[1] or ""), text)


def own_id(value):
    """Cram's ID for one of Cra's ("dk.kildahl.cra.docktile"), anything else unchanged."""
    return BUNDLE_ID + value[len(UPSTREAM_ID):] if value == UPSTREAM_ID or value.startswith(UPSTREAM_ID + ".") else value


def app(info):
    info["CFBundleName"] = info["CFBundleDisplayName"] = info["CFBundleExecutable"] = info["CraProductName"] = NAME
    info["CFBundleIdentifier"] = own_id(info["CFBundleIdentifier"])
    info["CraDataFolder"] = FOLDER
    for key, value in info.items():
        if key.endswith("UsageDescription"):
            info[key] = rename(value)
    for service in info.get("NSServices", []):
        service["NSMenuItem"]["default"] = rename(service["NSMenuItem"]["default"])
        service["NSPortName"] = NAME
    # cra:, cra-boost: and cra-easel: links stay an installed Cra's. Cram's own pages still open the last two itself.
    types = []
    for entry in info.get("CFBundleURLTypes", []):
        schemes = ["cram" if s == "cra" else s for s in entry["CFBundleURLSchemes"] if not s.startswith("cra-")]
        if schemes:
            types.append(dict(entry, CFBundleURLSchemes=schemes, CFBundleURLName=rename(entry["CFBundleURLName"])))
    info["CFBundleURLTypes"] = types
    for entry in info.get("UTExportedTypeDeclarations", []):
        entry["UTTypeDescription"] = rename(entry["UTTypeDescription"])


def part(info):
    info["CFBundleIdentifier"] = own_id(info["CFBundleIdentifier"])
    for key in ("CFBundleName", "CFBundleDisplayName"):
        if key in info:
            info[key] = re.sub(r"^Cra(?![A-Za-z0-9_])", NAME, info[key])


def edit(path, change):
    data = Path(path).read_bytes()
    info = plistlib.loads(data)
    change(info)
    fmt = plistlib.FMT_BINARY if data.startswith(b"bplist") else plistlib.FMT_XML
    Path(path).write_bytes(plistlib.dumps(info, fmt=fmt, sort_keys=False))


def rename_pak(data):
    """A Chromium data pack (ui/base/resource/data_pack.cc, versions 4 and 5) with its strings renamed, and how many were."""
    version, = struct.unpack_from("<I", data)
    if version == 5:
        encoding, count, aliases = struct.unpack_from("<BxxxHH", data, 4)
        head = 12
    elif version == 4:
        count, encoding = struct.unpack_from("<IB", data, 4)
        aliases, head = 0, 9
    else:
        raise ValueError("data pack version %d" % version)
    codec = {1: "utf-8", 2: "utf-16-le"}.get(encoding)
    if codec is None:
        raise ValueError("a data pack of files, not of text")
    rows = [struct.unpack_from("<HI", data, head + 6 * i) for i in range(count + 1)]
    tail = data[head + 6 * (count + 1):head + 6 * (count + 1) + 4 * aliases]
    start = head + 6 * (count + 1) + len(tail)
    if rows[0][1] != start or rows[-1][1] != len(data) or any(a[1] > b[1] for a, b in zip(rows, rows[1:])):
        raise ValueError("a data pack whose index doesn't fit it")
    index, body, changed = [], [], 0
    for (key, at), (_, end) in zip(rows, rows[1:]):
        text = data[at:end]
        try:
            new = rename(text.decode(codec)).encode(codec)
        except UnicodeDecodeError:
            new = text
        changed += new != text
        index.append(struct.pack("<HI", key, start))
        body.append(new)
        start += len(new)
    index.append(struct.pack("<HI", rows[-1][0], start))
    return data[:head] + b"".join(index) + tail + b"".join(body), changed


def engine(framework):
    current = Path(framework) / "Versions" / "Current"
    for helper in sorted((current / "Helpers").glob("*.app")):
        edit(helper / "Contents/Info.plist", part)
    changed = languages = 0
    for pak in sorted((current / "Resources").glob("*.lproj/*.pak")):
        data, n = rename_pak(pak.read_bytes())
        if n:
            # A new file: the engine is often a clone or hard link of vendor/engine's.
            new = pak.with_name(pak.name + ".new")
            new.write_bytes(data)
            new.replace(pak)
            changed += n
            languages += 1
    if not changed:
        sys.exit("The engine's text doesn't name Cra: its locale.pak files moved or changed (scripts/stamp-identity.py)")
    print("Engine text: %d strings in %d files name %s" % (changed, languages, NAME))


def strings(resources):
    for path in list(Path(resources).glob("*.lproj/InfoPlist.strings")) + list(Path(resources).glob("Cra.sdef")):
        path.write_text(rename(path.read_text(encoding="utf-8")), encoding="utf-8")


def main(argv):
    command, args = (argv[1], argv[2:]) if len(argv) > 2 else ("", [])
    if command == "app":
        edit(args[0], app)
    elif command == "part":
        for path in args:
            edit(path, part)
    elif command == "engine":
        engine(args[0])
    elif command == "strings":
        strings(args[0])
    elif command == "print":
        print({"name": NAME, "id": BUNDLE_ID, "folder": FOLDER}[args[0]])
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv)
