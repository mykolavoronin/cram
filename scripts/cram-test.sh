#!/bin/bash
# Makes "Cram Test.app" from build/Cra.app (scripts/build.sh first): the same app under a name, bundle ID, icon and data
# folder of its own, so it runs next to an installed Cra or Cram and never meets its data.
#   scripts/cram-test.sh            build/cram-test/Cram Test.app
#   scripts/cram-test.sh --check    also opens it on a made-up home folder and checks where it writes
# It has no update feed (scripts/build.sh leaves it out of anything but a release), leaves cra:// links and PDFs to Cra (web links
# and pages it claims, as macOS may offer its Passwords panel only to a browser), and is signed ad hoc, so its profile never uses the Cra Safe Storage Keychain item (SafeStorage).
set -euo pipefail
cd "$(dirname "$0")/.."
NAME="Cram Test"
EXE=CramTest
ID=dk.kildahl.cra.cramtest
FOLDER=CramTest
SRC=build/Cra.app
OUT=build/cram-test
APP="$OUT/$NAME.app"
PB=/usr/libexec/PlistBuddy
[ -d "$SRC" ] || { echo "No $SRC: run scripts/build.sh first" >&2; exit 1; }
if $PB -c "Print :SUFeedURL" "$SRC/Contents/Info.plist" >/dev/null 2>&1; then
  echo "$SRC has an update feed; build it without CRA_RELEASE" >&2; exit 1
fi
mkdir -p "$OUT"
rm -rf "$APP"
cp -cRp "$SRC" "$APP" 2>/dev/null || ditto "$SRC" "$APP"
PLIST="$APP/Contents/Info.plist"
mv "$APP/Contents/MacOS/Cra" "$APP/Contents/MacOS/$EXE"
$PB -c "Set :CFBundleExecutable $EXE" -c "Set :CFBundleIdentifier $ID" -c "Set :CFBundleName $NAME" \
    -c "Set :CFBundleDisplayName $NAME" -c "Add :CraDataFolder string $FOLDER" \
    -c "Delete :CFBundleURLTypes:4" -c "Delete :CFBundleURLTypes:3" -c "Delete :CFBundleURLTypes:2" -c "Delete :CFBundleURLTypes:1" -c "Delete :CFBundleDocumentTypes:2" -c "Delete :UTExportedTypeDeclarations" "$PLIST"
# A call of its own: PlistBuddy aborts on too many commands at once.
$PB -c "Set :NSServices:0:NSMenuItem:default Search with $NAME" -c "Set :NSServices:0:NSPortName $NAME" \
    -c "Set :NSServices:1:NSMenuItem:default Open in $NAME" -c "Set :NSServices:1:NSPortName $NAME" "$PLIST"
$PB -c "Set :CFBundleIdentifier $ID.docktile" "$APP/Contents/PlugIns/CraDockTile.docktileplugin/Contents/Info.plist"
$PB -c "Set :CFBundleIdentifier $ID.pinchhelper" "$APP/Contents/Helpers/CraPinchHelper.app/Contents/Info.plist"

# Another icon than Cra's, to tell the two apart in the Dock.
ICONSET="$OUT/AppIcon.iconset"
rm -rf "$ICONSET"; mkdir "$ICONSET"
for size in 16 32 128 256 512; do
  sips -z $size $size resources/app-icons/violet.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) resources/app-icons/violet.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET" "$APP/Contents/Resources/Assets.car"
$PB -c "Delete :CFBundleIconName" "$PLIST"

codesign --force --sign - "$APP/Contents/PlugIns/CraDockTile.docktileplugin"
codesign --force --sign - "$APP/Contents/Helpers/CraPinchHelper.app"
codesign --force --sign - "$APP"
codesign --verify --deep --strict "$APP"
echo "Built $APP"
[ "${1:-}" = --check ] || exit 0

# Opened as Finder would (no CRA_DATA_DIR), it must write to its own folder and leave Cra's alone.
SUPPORT="$HOME/Library/Application Support"
if [ -e "$SUPPORT/Cra" ]; then before="$(stat -f %m "$SUPPORT/Cra")"; else before=none; fi
"$APP/Contents/MacOS/$EXE" >"$OUT/launch.log" 2>&1 &
PID=$!
ok=0
for _ in $(seq 45); do
  sleep 1
  kill -0 $PID 2>/dev/null || break
  if [ -f "$SUPPORT/$FOLDER/cra.log" ] && [ -d "$SUPPORT/$FOLDER/Chromium" ]; then ok=1; fi
done
alive=0; kill -0 $PID 2>/dev/null && alive=1
screencapture -x "$OUT/launch.png" 2>/dev/null || true
cp "$SUPPORT/$FOLDER/cra.log" "$OUT/cra.log" 2>/dev/null || true
kill $PID 2>/dev/null || true
if [ -e "$SUPPORT/Cra" ]; then after="$(stat -f %m "$SUPPORT/Cra")"; else after=none; fi
[ "$ok" = 1 ] || { echo "$NAME made no data folder of its own" >&2; tail -40 "$OUT/launch.log" >&2; exit 1; }
[ "$alive" = 1 ] || { echo "$NAME quit within 45 s" >&2; tail -40 "$OUT/launch.log" >&2; exit 1; }
[ "$before" = "$after" ] || { echo "Cra's data folder changed while $NAME ran" >&2; exit 1; }
echo "$NAME ran for 45 s on its own data folder"
