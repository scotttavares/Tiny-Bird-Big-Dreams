# Pancake Tower (iOS)

A native Swift game for iPhone: drop pancakes from a gliding spatula and build the
tallest, wobbliest stack you can for a line of hungry animal friends.

- `Core/` — the rules and the content: balance, landing, levels, orders, shop and the
  save file. No UIKit or SpriteKit, so it is covered by plain unit tests.
- `App/` — the SwiftUI screens (`PancakeTowerApp`, `HUD`, `Sheets`, `Theme`), the
  SpriteKit kitchen (`PancakeScene`, `PancakeNode`), `GameStore` (what the screens show
  and what is saved) and `Audio` (synthesised sound effects, music box and haptics).
- `Resources/Assets.xcassets` — the painted art, the app icon and the launch colour.
  The originals live in `../art`.
- `Tests/` — unit tests for `Core`.
- `project.yml` — XcodeGen spec. The Xcode project and `Resources/Info.plist` are
  generated, not committed.

## Build

    brew install xcodegen
    xcodegen generate
    xcodebuild test -project PancakeTower.xcodeproj -scheme PancakeTower \
      -destination 'platform=iOS Simulator,name=iPhone 16'

There is no Mac in the loop day to day: Codemagic generates the project, signs it and
uploads to TestFlight. Bundle id `com.tinybirdbigdreams.pancaketower`, iPhone only,
portrait, iOS 17 or later.

## How it plays

- The spatula glides side to side; tap anywhere (or DROP!) to let the pancake go.
- Landing within 15 pt of centre is PERFECT: the combo grows and a star is earned.
- Every pancake must hold up the centre of mass of everything above it
  (`Rules.stability`). The balance meter shows how close the stack is to going over.
- Every sixth pancake is a surprise: golden (+2 stars) or honey (steadies the stack).
- Modes: Story (six friends, then royal orders), Rush 45s, Precision, Zen.
- Stars buy flavours, kitchen decor and boosts in the Star Shop.

## Timing

The game's numbers are written per 1/60 s. `PancakeScene` scales each frame's step by
the time that really passed, so a 120 Hz screen plays at the same speed as a 60 Hz one.
