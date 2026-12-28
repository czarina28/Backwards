# BACKWARDS for iPhone

An original reverse-speech game, built with SwiftUI, AVFoundation and StoreKit 2. iOS 17 or newer. No server, third-party SDK, remote audio processing, advertising, or sign-in required.

## Run

1. On a Mac with current Xcode and the iOS SDK, open `Backwards.xcodeproj`.
2. Select the **Backwards** scheme. For a real iPhone, select your Apple developer team under Signing & Capabilities; change the bundle ID if needed.
3. For local subscription testing, in Product → Scheme → Edit Scheme → Run → Options select `Backwards/Backwards.storekit`. The shared scheme already references it. Confirm the configuration appears in Xcode.
4. Run on a physical iPhone (recommended for microphone) or iPhone simulator. Purchase the local test subscription (no real charge).
5. To test Apple's actual sandbox products, set the scheme's StoreKit Configuration to **None** and create the matching product in App Store Connect. TestFlight uses sandbox billing.

The app is subscription-gated. The requested German storefront price is €19.99 each week, but production purchase terms and localized price come from Apple, not an embedded price string.

## Play

- **Solo:** record a short phrase; play it backwards (normal or slow); mimic the reverse; listen to the result flipped back and compare it with the original. Repeat without a round limit.
- **Party:** pass a single iPhone around among 2–6 people. Assign a score from 1–5 after comparing, then the next player takes a turn. Ratings are human judgments, not speech recognition or AI scores.
- **Weekly:** a deterministic, original phrase changes each Monday UTC. The bundled 104-prompt rotation works offline. Future content releases should expand the challenge pack; the app currently does not fetch remote content.
- **History:** opt in to local date/mode/rating history, delete individual rounds or clear everything. Audio is not stored in history.
- **Privacy:** voice data is processed locally and temporary clips are removed on reset or relaunch. Settings offers immediate deletion. Audio clips are limited to 15 seconds per recording (not a limit on game rounds).

## Subscription

- Bundle ID: `com.czarina28.backwards` (provisional; register it in your developer account).
- Product ID: `com.czarina28.backwards.unlimited.weekly`.
- Auto-renewable: weekly (one week); target German price €19.99.
- StoreKit 2 verified current entitlements and transaction updates; restore purchases, subscription management, pending/cancelled/error states; no local bypass.
- No trial or promotional offer configured.
- The final price must be selected in App Store Connect and confirmed on device; the StoreKit file only sets a local testing price.

See [deployment checklist](docs/DEPLOYMENT.md), [privacy policy draft](docs/PRIVACY.md), and [test checklist](docs/TESTING.md).

## Tests

Run Product → Test in Xcode or:

```sh
xcodebuild -project Backwards.xcodeproj -scheme Backwards \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  CODE_SIGNING_ALLOWED=NO test
```

Choose an installed simulator name if that name is unavailable. The included GitHub Actions workflow discovers an available iPhone simulator and runs build & XCTest on macOS.

Verified on GitHub Actions with Xcode 16.4: simulator build succeeded and all five XCTest cases passed (run [#1](https://github.com/czarina28/Backwards/actions/runs/52379503155)). Physical-device microphone testing, interactive StoreKit testing, signing, TestFlight, and App Store review remain outstanding. This is not a signed App Store binary.
