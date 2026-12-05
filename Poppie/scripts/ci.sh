#!/usr/bin/env bash
# Generates the Xcode project, builds the app and runs the unit tests on a simulator.
# Usage: scripts/ci.sh            (from anywhere; needs Xcode and xcodegen)
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$PWD"
OUT="$ROOT/build"
mkdir -p "$OUT"

command -v xcodegen >/dev/null || { echo "xcodegen not found: brew install xcodegen" >&2; exit 1; }
xcodegen generate --quiet

UDID="$("$ROOT/scripts/pick-simulator.sh" phone)"
echo "Simulator: $(xcrun simctl list devices | grep "$UDID" | sed 's/^ *//')"

set +e
xcodebuild \
  -project Poppie.xcodeproj \
  -scheme Poppie \
  -destination "id=$UDID" \
  -derivedDataPath "$OUT/DerivedData" \
  -resultBundlePath "$OUT/Poppie.xcresult" \
  CODE_SIGNING_ALLOWED=NO \
  clean build-for-testing test-without-building > "$OUT/xcodebuild.log" 2>&1
STATUS=$?
set -e

grep -E ": (error|warning): " "$OUT/xcodebuild.log" | sort -u > "$OUT/issues.txt" || true
echo "Errors: $(grep -c ': error: ' "$OUT/issues.txt" || true)  Warnings: $(grep -c ': warning: ' "$OUT/issues.txt" || true)"
cat "$OUT/issues.txt"
tail -n 40 "$OUT/xcodebuild.log"

if [ "$STATUS" -ne 0 ]; then
  echo "xcodebuild failed with status $STATUS" >&2
  exit "$STATUS"
fi
echo "Build and tests passed."
