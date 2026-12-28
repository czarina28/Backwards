# TestFlight and App Store checklist

## Apple account and product configuration

1. Join the Apple Developer Program and accept agreements for paid apps in App Store Connect. Complete banking and tax forms.
2. Register the explicit iOS bundle ID `com.czarina28.backwards` (or choose an available reverse-domain ID and update the Xcode target). Check app name and trademark availability before committing to the public name.
3. Create a new iOS app in App Store Connect linked to that bundle ID. Select your developer team in Xcode, confirm signing, and use the registered bundle.
4. Create an auto-renewable subscription group named BACKWARDS Unlimited and one product with exact ID `com.czarina28.backwards.unlimited.weekly`. Choose one week. Set the intended German storefront price to €19.99 if the price point is offered; confirm equivalent prices in other territories. Update the product ID in code and the StoreKit configuration if you choose a different ID.
5. Supply translated product display name, description, review screenshot, and required tax/category information. Do not advertise a free trial unless one is configured.
6. Confirm the subscription details displayed by StoreKit on German and other storefronts. Test purchases, restore, pending, cancellation, renewal, expiration and revocation. Verify access on a second device using the same Apple account.

## Review and publishing

- Publish the reviewed privacy policy at a public HTTPS URL and enter it in App Store Connect. The draft must be adapted with the actual developer identity, contact and real data practices. Review Apple privacy labels and required-reason API declaration against the final binary.
- Add a support URL, contact details, screenshots from a real build, age rating and terms link. Confirm Apple standard EULA is appropriate.
- Apple's review guideline 3.1.2(a) requires ongoing value for auto-renewable subscriptions. The bundled weekly prompts rotate across 104 weeks but are not remotely refreshed; plan ongoing new challenge pack updates and obtain review approval. Approval at €19.99/week is not guaranteed. Keep the price explicit, no misleading claims or paywall pressure.
- First submission: include the subscription product with the app version for review. In review notes explain the game loop, StoreKit-only gate, no login, local recording and weekly content.
- Archive using Xcode (Any iOS Device), validate, then distribute to App Store Connect. Start with internal TestFlight, then external TestFlight after beta review if needed.
- Complete the manual checks in TESTING.md before public release.

## References

- https://developer.apple.com/app-store/review/guidelines/
- https://developer.apple.com/documentation/storekit/transaction/currententitlements
- https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-auto-renewable-subscriptions/
- https://developer.apple.com/help/app-store-connect/test-a-beta-version/overview-of-testflight/
