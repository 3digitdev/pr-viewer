# Chrome integration

See the [main README](../../README.md#chrome-optional) for installation. This is an unpacked Manifest V3 extension, not a Chrome Web Store listing.

It uses the same URL policy and native host as Firefox: only repositories opened in PR Viewer are routed, successful handoffs close the matching tab, failed handoffs leave it open, and the app’s GitHub button bypasses routing. The popup can pause automatic opening or open a PR explicitly. Explicit app-opening links work while paused.

The existing app bundles the compatible host under its legacy filename `PR Viewer Firefox Host`; Chrome registers it separately using `allowed_origins`. No default-browser change or new app build is required. The installer accepts the ID shown on `chrome://extensions`, so it works regardless of unpacked folder location. Re-register after moving the app or if the extension ID changes.

Tests: run `node Extensions/Chrome/policy.test.js`, `node Extensions/Chrome/routing.test.js`, and `node Extensions/Chrome/handoff.test.js`.

Native messaging reference: https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging
