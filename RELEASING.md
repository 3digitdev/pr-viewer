# Release PR Viewer

## Preview packaging

Requirements: the README's Swift/macOS build prerequisites, Python 3, and GitHub CLI for publishing.

1. Update `CFBundleShortVersionString` and `CFBundleVersion` in `Packaging/Info.plist`.
2. Run `./verify.sh` and the integration tests.
3. Run `./release.sh` on the architecture you want to publish. It builds from source, verifies the nested ad-hoc signatures, and creates a DMG, application ZIP, integration source ZIP, installation guide, and checksums under `.build/releases/<version>/`.
4. Commit and tag the exact source revision used for the build.
5. Create a draft GitHub release and attach those artifacts. Inspect its files and notes before publishing it as a **prerelease** while signing/notarization is unavailable.

The downloadable binary currently targets the build Mac's architecture. Do not label an arm64 build as universal. Never package an existing installed app or user preferences, Keychain contents, diagnostics, repository fixtures, or browser profiles. Only include Mozilla-signed Firefox `.xpi` files; do not modify them after signing. The integrations ZIP deliberately includes source and instructions, not an unsigned persistent-install claim.

## Developer ID distribution

Before promoting a release for general distribution:

1. Enroll in the Apple Developer Program and install a **Developer ID Application** certificate with its private key in Keychain.
2. Sign the native Firefox host executable, router app, and main app in that order using that identity, hardened runtime, and a secure timestamp. Verify with `codesign --verify --deep --strict`.
3. Create an application ZIP from the signed bundle and submit it with `xcrun notarytool submit … --keychain-profile <profile> --wait`. Store credentials in Keychain, not in this repository.
4. After acceptance, staple and validate the ticket on the app with `xcrun stapler staple` / `validate`.
5. Recreate the DMG from the stapled app, sign/notarize/staple the DMG, regenerate the ZIP/checksums, and assess the final app with `spctl --assess --type execute --verbose`.
6. Test the downloaded artifact on a separate clean Mac, including both bundled helpers, repository connection, and optional Firefox bridge registration. Update the install guide and release notes with the actual signing status.

`release.sh` currently produces **ad-hoc preview artifacts**; it does not pretend to perform Developer ID signing or notarization. [Apple's notarization documentation](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) describes the production process.
