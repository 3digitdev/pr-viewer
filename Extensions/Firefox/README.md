# Firefox integration

Firefox remains the default browser. The extension notices GitHub PR URLs and sends only the URL to a small local native host. That host accepts only PRs belonging to repositories explicitly opened in PR Viewer. It neither reads page text nor calls GitHub. A successfully routed PR tab closes after the app handoff; other tabs stay open.

1. Build PR Viewer using `./build-app.sh` and keep its app bundle at a stable location.
2. Register the bridge: `python3 Extensions/Firefox/install-host.py --app '/full/path/PR Viewer.app'`.
3. For a local trial, open `about:debugging#/runtime/this-firefox`, choose **Load Temporary Add-on**, and select this directory’s `manifest.json`. This lasts until Firefox restarts.
4. For permanent installation in standard Firefox, obtain an **unlisted signed** XPI through Mozilla’s Add-on Developer Hub. Package this directory’s runtime files into a ZIP and upload for signing using the fixed extension ID `prviewer@local.reviewdesk`; install the returned signed XPI. Do not disable Firefox signature verification.
5. Open any repository you can access in PR Viewer, then follow one of its PR links in Firefox. Other repositories remain in Firefox unless you explicitly open them in PR Viewer first.

The toolbar popup pauses automatic opening and can explicitly open the current PR. Slack’s Open button uses `prviewer_open=1` and still works while automatic opening is paused. PR Viewer’s GitHub buttons use `prviewer_browser=1`; the extension removes that marker and keeps the PR in Firefox, including reloads for that PR in the same tab.

Permissions: GitHub URLs via the content script, local preferences via storage, the active tab when clicking the toolbar button, and communication with the allowlisted local native host. No analytics, remote backend, page-content collection, or GitHub token. The browser’s permission prompt allows more access than the script actually uses; inspect the source before installation.

Remove the extension through Firefox Add-ons to disable it. To remove the native registration, delete `~/Library/Application Support/Mozilla/NativeMessagingHosts/local.prviewer.json`. If the app moves, rerun the installer. Documentation: https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/Native_messaging and https://extensionworkshop.com/documentation/develop/temporary-installation-in-firefox/.

Offline policy regression: `node Extensions/Firefox/policy.test.js`.

After a successful automatic handoff, the routed Firefox tab closes. Failed handoffs, unrelated repositories, and browser-bypass links stay open. If the tab navigates elsewhere while the handoff is pending, it stays open.
