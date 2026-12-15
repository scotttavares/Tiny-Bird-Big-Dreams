#!/usr/bin/env bash
# Launches the app built by scripts/ci.sh on a simulator and saves a picture of each main screen.
# Usage: scripts/screenshots.sh [phone] [spread]     (default: phone only; the iPad
# simulator takes about 20 minutes to boot on a hosted runner)
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$PWD"
APP="$ROOT/build/DerivedData/Build/Products/Debug-iphonesimulator/Poppie.app"
SHOTS="$ROOT/screenshots"
[ -d "$APP" ] || { echo "Build the app first: scripts/ci.sh" >&2; exit 1; }
mkdir -p "$SHOTS"

capture() { # simulator  file-prefix  shot-name  seconds-to-wait
  local udid="$1" tag="$2" shot="$3" wait="$4"
  xcrun simctl launch "$udid" com.tinybirdbigdreams.poppie -shot "$shot" >/dev/null
  sleep "$wait"
  xcrun simctl io "$udid" screenshot "$SHOTS/$tag-$shot.png" >/dev/null 2>&1
  sips -Z 1400 "$SHOTS/$tag-$shot.png" >/dev/null   # keep the repository small
  xcrun simctl terminate "$udid" com.tinybirdbigdreams.poppie || true
  echo "saved $tag-$shot.png"
}

[ "$#" -gt 0 ] || set -- phone
for KIND in "$@"; do
  UDID="$("$ROOT/scripts/pick-simulator.sh" "$KIND")"
  echo "$KIND: $(xcrun simctl list devices | grep "$UDID" | sed 's/^ *//')"
  xcrun simctl bootstatus "$UDID" -b >/dev/null
  xcrun simctl install "$UDID" "$APP"
  if [ "$KIND" = phone ]; then
    capture "$UDID" phone splash 6
    capture "$UDID" phone menu 6
    capture "$UDID" phone play 12
    capture "$UDID" phone result 14
    capture "$UDID" phone story 7
    capture "$UDID" phone tutorial 6
    capture "$UDID" phone modes 7
    capture "$UDID" phone settings 7
    capture "$UDID" phone vault 7
    capture "$UDID" phone share 16
    capture "$UDID" phone fold 11
    for THEME in cyber christmas sunset matrix synthwave solar inferno; do
      capture "$UDID" phone "scene-$THEME" 9
    done
  else
    capture "$UDID" tablet menu 6
    capture "$UDID" tablet play 12
  fi
done
