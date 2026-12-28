# Release test checklist

Automated XCTest coverage: PCM reversal and channel order, weekly calendar boundary, history persistence/deletion, party reset. GitHub Actions run #1 built the app on Xcode 16.4 and passed all five automated tests with zero failures. Manual checks below remain outstanding.

Physical iPhone:
- Clean install and microphone denied, then enabled in Settings; no crash or stuck UI.
- Record <0.5 seconds (rejected), ordinary speech, automatic 15-second stop, and manual stop.
- Listen to reversed audio, slow mode, imitate, compare raw and original and result. Retry, discard, complete and repeat.
- Test headphones, silent mode, Bluetooth route changes, incoming phone call, background while recording, background while listening, rapid button presses, and permission interruption.
- Confirm round cleanup on reset/new round, delete-all control, and relaunch.
- History off by default; opt in; round appears; swipe delete; relaunch; clear.
- Party: 2 and 6 players, ratings, turn cycling, retry doesn't increment points, scores reset.
- Weekly challenge stability throughout week, Monday UTC rollover; no network needed for audio or prompts.
- VoiceOver, larger text, dark appearance, small iPhone screen.
- StoreKit local: verified purchase unlock; cancel does not unlock; pending doesn't unlock; restore; expiry, refund/revoke; transaction update; price localization and subscription management. Use Xcode's Manage StoreKit Transactions and subscription testing controls.
- Sandbox/TestFlight: set Run scheme StoreKit config to None; confirm real App Store Connect product; new purchase, expiration, interrupted network, restore on second device. No actual charge in TestFlight.
- App Store archive: verify privacy manifest, app icon, signing, production storefront price and support/privacy URLs.
