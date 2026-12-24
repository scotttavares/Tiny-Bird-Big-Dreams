#!/usr/bin/env bash
# Generates the Xcode project, builds with a zero-warnings check, and runs the unit tests.
# Usage: scripts/ci.sh [phone|tv]  (from anywhere; needs Xcode 26+ and xcodegen; no argument = both)
set -euo pipefail

if [ $# -eq 0 ]; then "$0" phone; "$0" tv; exit 0; fi
case "$1" in
  phone) SCHEME=PaperWars; SDK=iphonesimulator ;;
  tv) SCHEME=PaperWarsTV; SDK=appletvsimulator ;;
  *) echo "usage: ci.sh [phone|tv]" >&2; exit 2 ;;
esac

cd "$(dirname "$0")/.."
ROOT="$PWD"
OUT="$ROOT/build/$1"
mkdir -p "$OUT"

command -v xcodegen >/dev/null || { echo "xcodegen not found: brew install xcodegen" >&2; exit 1; }
xcodegen generate --quiet

# Turn on the iPhone Duo code paths only when the SDK has them (iOS 27.1+).
SDK_VERSION="$(xcrun --sdk "$SDK" --show-sdk-version)"
CONDITIONS="DEBUG PAPERWARS_TV_TRIAL" # trial branch only: the phone build opens the TV test
if [ "$1" = phone ] && python3 -c "import sys; v=tuple(int(x) for x in sys.argv[1].split('.')); sys.exit(0 if v >= (27, 1) else 1)" "$SDK_VERSION"; then
  CONDITIONS="$CONDITIONS PAPERWARS_DUO_SDK"
fi
echo "$SDK SDK $SDK_VERSION → SWIFT_ACTIVE_COMPILATION_CONDITIONS='$CONDITIONS'"
echo "$CONDITIONS" > "$OUT/conditions.txt"

UDID="$("$ROOT/scripts/pick-simulator.sh" "$1")"
echo "Simulator: $UDID"
echo "$UDID" > "$OUT/udid.txt"

set +e
xcodebuild \
  -project PaperWars.xcodeproj \
  -scheme "$SCHEME" \
  -destination "id=$UDID" \
  -derivedDataPath "$OUT/DerivedData" \
  -resultBundlePath "$OUT/$SCHEME.xcresult" \
  SWIFT_ACTIVE_COMPILATION_CONDITIONS="$CONDITIONS" \
  CODE_SIGNING_ALLOWED=NO \
  clean build-for-testing test-without-building 2>&1 | tee "$OUT/xcodebuild.log"
STATUS=${PIPESTATUS[0]}
set -e

# Zero-warnings bar: any compiler/asset/linker warning in our sources fails the build.
grep -E ": warning: " "$OUT/xcodebuild.log" \
  | grep -v "Metadata extraction skipped" \
  | sort -u > "$OUT/warnings.txt" || true
WARNINGS=$(wc -l < "$OUT/warnings.txt" | tr -d ' ')
echo "Warnings: $WARNINGS"
cat "$OUT/warnings.txt"
echo "Summary: Xcode $(xcodebuild -version | sed -n '1s/^Xcode //p'), simulator SDK $SDK_VERSION, conditions '$CONDITIONS'"
echo "Simulator: $(xcrun simctl list devices | grep "$UDID" | sed 's/^ *//')"
xcrun simctl list devicetypes | grep -iE "duo|fold" || echo "No iPhone Duo simulator device type available"

if [ "$STATUS" -ne 0 ]; then
  echo "xcodebuild failed with status $STATUS" >&2
  exit "$STATUS"
fi
if [ "$WARNINGS" -ne 0 ]; then
  echo "Build produced warnings" >&2
  exit 1
fi
echo "Build and tests passed with zero warnings."
