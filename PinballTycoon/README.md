# Pinball Arcade Tycoon

An 8-bit incremental (idle/clicker) game for iOS. Start with one beat-up
pinball machine in the corner, tap it for coins, and build a neon arcade
empire — then tear it all down in a **Rebirth** and do it again, faster.

## How to play

- **Tap** the big machine on the Arcade tab to earn coins.
- **Buy machines** — 10 of them, from the Rusty Rookie (15 coins) to the
  Chrome Champion (75B coins). Each one earns coins per second, forever,
  and each copy you own makes the next one cost 15% more.
- **Upgrade** on the Upgrades tab:
  - *Flipper Power* — tap value ×2 per tier (6 tiers).
  - *Machine Tune-Up* — ALL machine income ×2 per tier (6 tiers).
- **Rebirth** on the Rebirth tab: resets coins, machines and upgrades,
  but banks **Stars** — `floor(sqrt(coins earned this run / 1,000,000))`.
  Every banked Star gives a permanent **+10%** to all income and tap value.
- **Offline earnings**: while you're away your machines earn at half
  speed, up to 8 hours, paid out in a "While You Were Gone" sheet.

Progress auto-saves to the device (every ~5 seconds, on every purchase,
and when the app goes to the background).

## Tech

- SwiftUI, iOS 17+, Swift 5. No dependencies, no external assets.
- All artwork is generated in code: `PixelArt.swift` renders per-machine
  pixel designs (12×14, plus a 16×18 hero machine) as hard-edged
  rectangles on a `Canvas`. Chunky square corners, thick borders, hard
  offset shadows, monospaced uppercase type, dark navy + neon palette.
- `GameState.swift` holds the catalog, the tick engine (0.1s timer), the
  Codable save model, and offline-earnings math.

## Building

Open `PinballTycoon.xcodeproj` in Xcode and run, or use the GitHub
Actions workflow in the PanApps repo (`.github/workflows/build-pinballtycoon.yml`,
manual dispatch) which produces an unsigned IPA for sideloading.
Bundle ID: `com.panhead2016.pinballtycoon`.
