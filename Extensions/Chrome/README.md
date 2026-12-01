# Chrome integration

Install from **PR Viewer → Browser Extensions… → Set up Chrome…**. The app registers the bridge, copies the extension to a stable folder, and opens Chrome. Chrome still requires Developer mode → Load unpacked. No extension ID or Terminal command is needed.

For source development, load this directory unpacked and use `install-host.py --extension-id <ID> --app <app-path>` as an optional fallback. The manifest's public key gives the packaged extension a stable ID. It is not a Chrome Web Store listing.

It uses the same URL policy and native host as Firefox: only repositories opened in PR Viewer are routed, successful handoffs close the matching tab, failed handoffs leave it open, and the app’s GitHub button bypasses routing. The popup can pause automatic opening or open a PR explicitly. Explicit app-opening links work while paused.

The existing app bundles the compatible host under its legacy filename `PR Viewer Firefox Host`; Chrome registers it separately using `allowed_origins`. No default-browser change or new app build is required. The in-app installer derives the ID from the manifest public key. Re-register after moving the app or if the extension ID changes.

Tests: run `node Extensions/Chrome/policy.test.js`, `node Extensions/Chrome/routing.test.js`, and `node Extensions/Chrome/handoff.test.js`.

Native messaging reference: https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging
