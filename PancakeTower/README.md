# Pancake Tower

A cosy pancake stacking game: drop pancakes from the gliding spatula, keep the
tower balanced, feed the friends on the Breakfast Journey.

- `ios/`: native iOS app (SwiftUI + SpriteKit, XcodeGen). See `ios/README.md`.
- `android/`: Android app (Flutter). `flutter test` runs the rule tests;
  `python tool/make_sounds.py` rewrites the sound files.
- `art/`: the painted source art both apps copy from, and the 1024 px icon.

Both apps follow the same rules and numbers (landing tolerance, joint-by-joint
balance check, customers, shop prices), so a change to one should be made to
the other.

Builds run on Codemagic (`codemagic.yaml` at the repo root):
`pancaketower-testflight` and `pancaketower-android`.
