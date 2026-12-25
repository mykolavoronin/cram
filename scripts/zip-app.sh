#!/bin/bash
# Zips a built app under the name it ships with: build/Cra.app goes in as Cram.app (CFBundleName), which is what
# scripts/install.sh installs and what an update replaces. ditto keeps resource forks and symlinks, as codesign requires.
#   scripts/zip-app.sh <path/to/Cra.app> <out.zip>
#   scripts/zip-app.sh --stage <path/to/Cra.app> <folder>     only the copy, in <folder>; prints its path
set -euo pipefail
STAGE_ONLY=0
if [ "$1" = --stage ]; then STAGE_ONLY=1; shift; fi
APP="$1"
NAME="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleName' "$APP/Contents/Info.plist" 2>/dev/null || basename "$APP" .app)"
if [ "$STAGE_ONLY" = 1 ]; then
  FOLDER="$2"
else
  FOLDER="$(mktemp -d "$(dirname "$APP")/.zip-app.XXXXXX")"
  trap 'rm -rf "$FOLDER"' EXIT
fi
mkdir -p "$FOLDER"
SHIPPED="$FOLDER/$NAME.app"
rm -rf "$SHIPPED"
# An APFS clone where the volume allows, so ~450 MB isn't copied.
cp -cRp "$APP" "$SHIPPED" 2>/dev/null || { rm -rf "$SHIPPED"; ditto "$APP" "$SHIPPED"; }
if [ "$STAGE_ONLY" = 1 ]; then echo "$SHIPPED"; exit 0; fi
rm -f "$2"
ditto -c -k --keepParent "$SHIPPED" "$2"
