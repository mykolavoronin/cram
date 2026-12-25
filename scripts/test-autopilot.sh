#!/bin/bash
# Max ▸ Autopilot: the production service (runs, questions, schedules, autopilot.json) with a manual clock, a scripted browser
# and a scripted AI tool.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/cra-autopilot.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-cracore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${CRA_TEST_SWIFTC_FLAGS:-} \
  "${CRACORE[@]}" Sources/Cra/Perf/Perf.swift Sources/Cra/Services/Persistence.swift Sources/Cra/Services/CraLog.swift \
  Sources/Cra/Services/Scheduler.swift Sources/Cra/Services/AutopilotService.swift \
  Tests/Support/ManualScheduler.swift Tests/AutopilotServiceTests.swift -o "$TEST_DIR/autopilot-tests"
"$TEST_DIR/autopilot-tests"
[ -z "${CRA_TEST_KEEP:-}" ] || cp "$TEST_DIR/autopilot-tests" "$CRA_TEST_KEEP/"
