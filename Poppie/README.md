# Poppie (iOS)

A native Swift game for iPhone and iPad: pop the orbs before their rings run out.

- `Core/` — the game rules, data and save file. Foundation only, so it also builds and
  tests on Linux as a Swift package (`swift test`).
- `App/` — SwiftUI screens, the `Canvas` renderer, the audio synth and haptics.
- `Tests/` — unit tests for `Core`, including parity checks against the web game.
- `project.yml` — XcodeGen spec. The Xcode project is generated, not committed.

## Build

    brew install xcodegen
    scripts/ci.sh          # generate, build, test on a simulator

    scripts/screenshots.sh # launch the built app and save a picture of each screen

The app can drive itself for those pictures: launch it with `-shot menu`, `play`,
`result`, `story`, `vault` or `share`. `screenshots/` holds the latest set from CI.

To open it in Xcode: `xcodegen generate && open Poppie.xcodeproj`.

GitHub Actions (`.github/workflows/poppie-ios.yml`) runs `scripts/ci.sh` on every push
that touches this folder. Codemagic (`poppie-testflight` in the root `codemagic.yaml`)
signs the app and uploads it to TestFlight.
