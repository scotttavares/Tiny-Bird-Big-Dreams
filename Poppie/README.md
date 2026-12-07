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
`result`, `story`, `vault` or `share`, `-shot fold` (a round on a stage with a fold) or
`-shot scene-<theme>` (a round in that theme). `screenshots/` holds the latest set from CI.

## iPhone Duo

On an open iPhone Duo the fold crosses the stage. `Core/Fold.swift` keeps orbs off it and
gives each Duel player one side; `StageView.swift` reads where it is. That API needs the
iOS 27.1 SDK, so it is compiled only when `POPPIE_DUO_SDK` is set (Codemagic sets it).
`-fold h` or `-fold v` at launch fakes a fold on any device.

## Game Center

Leaderboards are `poppie.board.<mode>` for Chill, Arcade, Insane, Survival and Daily;
achievements are `poppie.badge.<badge id>`, one per badge. They must exist in App Store
Connect under the same ids. `GameCenter/setup.py` creates them from `GameCenter/catalog.json`
and the pictures in `GameCenter/badges/` (drawn by `make_badges.py`); run it with the
`poppie-gamecenter` Codemagic workflow.

To open it in Xcode: `xcodegen generate && open Poppie.xcodeproj`.

GitHub Actions (`.github/workflows/poppie-ios.yml`) runs `scripts/ci.sh` on every push
that touches this folder. Codemagic (`poppie-testflight` in the root `codemagic.yaml`)
signs the app and uploads it to TestFlight.
