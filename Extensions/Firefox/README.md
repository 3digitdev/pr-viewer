# Firefox integration

Firefox remains the default browser. The extension notices GitHub PR URLs and sends only the URL to a small local native host. That host accepts only PRs belonging to repositories explicitly opened in PR Viewer. It neither reads page text nor calls GitHub. A successfully routed PR tab closes after the app handoff; other tabs stay open.

For app, signed extension, and bridge installation, follow the [main README](../../README.md#browser-extensions-optional). The approved XPI is included under `signed/` and copied unchanged into release downloads.

For development only, load this directory’s `manifest.json` through `about:debugging#/runtime/this-firefox` → **Load Temporary Add-on**. It lasts until Firefox restarts. Changed runtime files require a new Mozilla-signed version for permanent installation.

The toolbar popup pauses automatic opening and can explicitly open the current PR. Explicit app-opening links use `prviewer_open=1` and still works while automatic opening is paused. PR Viewer’s GitHub buttons use `prviewer_browser=1`; the extension removes that marker and keeps the PR in Firefox, including reloads for that PR in the same tab.

Permissions: GitHub URLs via the content script, local preferences via storage, the active tab when clicking the toolbar button, and communication with the allowlisted local native host. No analytics, remote backend, page-content collection, or GitHub token. The browser’s permission prompt allows more access than the script actually uses; inspect the source before installation.

Remove the extension through Firefox Add-ons to disable it. To remove the native registration, delete `~/Library/Application Support/Mozilla/NativeMessagingHosts/local.prviewer.json`. If the app moves, rerun the installer. Documentation: https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/Native_messaging and https://extensionworkshop.com/documentation/develop/temporary-installation-in-firefox/.

Offline policy regression: `node Extensions/Firefox/policy.test.js`.

After a successful automatic handoff, the routed Firefox tab closes. Failed handoffs, unrelated repositories, and browser-bypass links stay open. If the tab navigates elsewhere while the handoff is pending, it stays open.
