#!/bin/bash
# WindowShowWatch: a window shown without becoming main is still seen coming on screen. Real windows, no Chromium.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/cra-window-show-watch.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${CRA_TEST_SWIFTC_FLAGS:-} \
  Sources/Cra/UI/WindowShowWatch.swift Tests/WindowShowWatchTests.swift \
  -o "$TEST_DIR/window-show-watch-tests"
"$TEST_DIR/window-show-watch-tests"
[ -z "${CRA_TEST_KEEP:-}" ] || cp "$TEST_DIR/window-show-watch-tests" "$CRA_TEST_KEEP/"
