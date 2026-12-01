# Release PR Viewer

## Preview packaging

Requirements: the README's Swift/macOS build prerequisites, Python 3, GitHub CLI for publishing, and the existing Sparkle signing key in Keychain (account `pr-viewer-updates`). The public key is in `Packaging/Info.plist`. Never commit or upload the private key. Keep a secure backup of that signing key; replacing it prevents existing clients from verifying future updates.

For a new fork only, run `.build/artifacts/sparkle/Sparkle/bin/generate_keys --account pr-viewer-updates` after `swift package resolve`, and set your own `SUPublicEDKey` and `SUFeedURL`. Existing releases must keep their signing key; a newly generated replacement will not update them.

1. Update `CFBundleShortVersionString` and `CFBundleVersion` in `Packaging/Info.plist`.
2. Run `./verify.sh` and the integration tests.
3. Run `./release.sh` on the architecture you want to publish. It builds from source, verifies signatures, and creates a DMG, app ZIP, integrations ZIP, installation guide, **signed `appcast.xml`**, and checksums under `.build/releases/<version>/`. It does not publish anything. The signing tool refuses a key that differs from the app's public key.
4. Commit and tag the exact source revision used for the build.
5. Create a draft GitHub release and attach those artifacts. Inspect its files and notes before publishing it as a **prerelease** while signing/notarization is unavailable.
6. **Only after the release assets are published and their URLs verified**, copy its `appcast.xml` to `updates/appcast.xml`, commit, and push it to `main`. That is the live feed embedded in the app. Never publish a feed pointing at a draft or missing asset. The single-item feed points to the versioned GitHub asset URL even though the ZIP filename stays short. Keep an older signed feed to roll back the feed if needed; Sparkle refuses downgrades by default.

Add `RELEASE-NOTES.md` to the release directory and rerun `python3 Tools/Updates/make-feed.py .build/releases/<version>` to embed notes; regenerate checksums afterward. Run `python3 Tools/Updates/check-feed.py .build/releases/<version>` to verify the feed, archive, and rejection of corrupted copies (also run by `release.sh`). Never edit signed XML or archives after signing. The tools sign the archive and the feed; the app requires both signatures and verifies archives before extraction. Keychain access prompts may require the maintainer's approval.

The app's **Check for Updates…** menu uses Sparkle's native download, verification, install, and relaunch UI. Background checking runs at startup and every four hours while the app is running. Downloading and installation remain user-initiated. An active editor or ongoing operation blocks restart; saved unfinished drafts require explicit discard confirmation. Session-only reviewed states still clear on restart. Updating the app at the same path preserves browser native-host registration. Sparkle has its own third-party license inside the app bundle.

Before shipping the first updater-enabled build, test an actual update between two local test app versions using a private local HTTPS feed, with valid and tampered archives, canceled installation, open editors, and drafts. Do not point real users at test releases. The first updater-enabled release must still be installed manually.

The downloadable binary currently targets the build Mac's architecture. Do not label an arm64 build as universal. Never package an existing installed app or user preferences, Keychain contents, diagnostics, repository fixtures, or browser profiles. Only include Mozilla-signed Firefox `.xpi` files; do not modify them after signing. The integrations ZIP deliberately includes source and instructions, not an unsigned persistent-install claim.

## Developer ID distribution

Before promoting a release for general distribution:

1. Enroll in the Apple Developer Program and install a **Developer ID Application** certificate with its private key in Keychain.
2. Sign Sparkle’s nested services/Updater app/framework per [Sparkle’s signing guide](https://sparkle-project.org/documentation/), then the native browser host executable, router app, and main app in that order using that identity, hardened runtime, and a secure timestamp. Verify with `codesign --verify --deep --strict`.
3. Create an application ZIP from the signed bundle and submit it with `xcrun notarytool submit … --keychain-profile <profile> --wait`. Store credentials in Keychain, not in this repository.
4. After acceptance, staple and validate the ticket on the app with `xcrun stapler staple` / `validate`.
5. Recreate the DMG from the stapled app, sign/notarize/staple the DMG, regenerate the ZIP/checksums, and assess the final app with `spctl --assess --type execute --verbose`.
6. Test the downloaded artifact on a separate clean Mac, including both bundled helpers, repository connection, and optional Firefox bridge registration. Update the install guide and release notes with the actual signing status.

`release.sh` currently produces **ad-hoc preview artifacts**; it does not pretend to perform Developer ID signing or notarization. [Apple's notarization documentation](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) describes the production process.
