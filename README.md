# PR Viewer

A native macOS app for reviewing GitHub.com pull requests, built with SwiftUI and AppKit. Browse PRs, read highlighted diffs and conversations, draft inline comments, and submit reviews using your existing GitHub CLI access.

![PR Viewer showing a sample pull request](docs/images/review-workspace.png)

*Screenshots use the built-in sample workspace; no employer source code is included.*

## Install

Requires **Apple Silicon and macOS 14+**.

1. [Download the pre-built app](https://github.com/3digitdev/pr-viewer/releases/download/v0.16.3/PR.Viewer.zip), unzip it, and move **PR Viewer.app** to **Applications**.
2. Install and authenticate GitHub CLI (skip if already set up):

   ```sh
   brew install gh
   gh auth login
   ```

3. Open PR Viewer → **Open local repository…** → choose a GitHub.com checkout. Press **⌘K** to find a PR. **Account…** detects your existing GitHub CLI sign-in and lists permissions if you prefer a token.

Or install the pre-built app from Terminal (quit any running copy first):

```sh
gh release download v0.16.3 -R 3digitdev/pr-viewer -p 'PR.Viewer.zip' -O - | ditto -xk - /Applications
```

No build tools needed. This preview is ad-hoc signed, **not notarized**; if macOS blocks opening, see [Apple’s first-launch instructions](https://support.apple.com/en-us/102445). A [DMG](https://github.com/3digitdev/pr-viewer/releases) is also available.

### Firefox (optional)

1. [Download the Mozilla-signed extension](https://github.com/3digitdev/pr-viewer/releases/download/v0.16.3/PR-Viewer-Firefox-0.1.1.xpi). In Firefox, open `about:addons` → gear → **Install Add-on From File…** → select the XPI.
2. Create `~/Library/Application Support/Mozilla/NativeMessagingHosts/local.prviewer.json` (create the folders if needed):

   ```json
   {
     "name": "local.prviewer",
     "description": "Open eligible PRs in PR Viewer",
     "path": "/Applications/PR Viewer.app/Contents/Helpers/PR Viewer Firefox Host",
     "type": "stdio",
     "allowed_extensions": ["prviewer@local.reviewdesk"]
   }
   ```

   **Optional script instead:** from a clone of this repo, run:

   ```sh
   python3 Extensions/Firefox/install-host.py --app '/Applications/PR Viewer.app'
   ```

Open a repository in PR Viewer, then click one of its PR links in Firefox. Firefox stays your default browser; only repositories opened in the app are routed. The app’s **GitHub** button bypasses routing. If you move the app, update the bridge path or rerun the script. Firefox 140+ required; no Mozilla account or temporary-add-on setup needed.

The [integrations ZIP](https://github.com/3digitdev/pr-viewer/releases/download/v0.16.3/PR-Viewer-integrations.zip) also bundles the signed Firefox XPI, Chrome extension, and bridge scripts. In that ZIP the script is `Firefox/install-host.py`.

### Chrome (optional)

1. Download the [integrations ZIP](https://github.com/3digitdev/pr-viewer/releases/download/v0.16.3/PR-Viewer-integrations.zip), unzip it, and keep the folder somewhere permanent.
2. Open `chrome://extensions`, enable **Developer mode**, click **Load unpacked**, and select its **Chrome** folder. Copy the extension’s ID.
3. Create `~/Library/Application Support/Google/Chrome/NativeMessagingHosts/local.prviewer.json` using the Firefox JSON above, replacing `allowed_extensions` with:

   ```json
   "allowed_origins": ["chrome-extension://YOUR_EXTENSION_ID/"]
   ```

   **Optional script instead** (Python 3):

   ```sh
   python3 Chrome/install-host.py --app '/Applications/PR Viewer.app' --extension-id YOUR_EXTENSION_ID
   ```

Open a repository in PR Viewer, then click its PR links in Chrome. Routing, pause, and browser bypass work like Firefox. This version is loaded locally; it is not yet on the Chrome Web Store. From a repo clone, use `Extensions/Chrome` instead of `Chrome` in these steps.

## Features

- Fast PR search with **⌘K**, author/reviewer/team filters, and saved filter sets.
- Syntax-highlighted unified or split diffs, a file tree, and reviewed-file tracking.
- Inline conversations, replies, and resolving threads.
- Markdown comments, code suggestions, and **Approve / Request changes / Comment** reviews.
- PR descriptions, CI checks, and stack navigation.
- Light and dark themes, plus optional Firefox and Chrome extensions.

![Review editor](docs/images/review-editor.png)

Works with GitHub.com personal and organization repositories through your own GitHub CLI access. GitHub Enterprise is not supported. Drafts and reviewed-file progress last for the current app session and clear on approval, confirmed merge, or shutdown. Saved filters persist.

Use **Appearance → Use editor theme…** to copy the current Zed, VS Code, or Neovim syntax colors. Click **Use current theme** again after changing your editor theme, or **Use Code Gem** to reset. Imports stay local. Zed/VS Code read local settings and installed theme files; Neovim briefly runs your configuration headlessly. VS Code currently uses its default local profile; semantic-token rules and editor-specific syntax categories may differ.

If the app crashes, share the macOS crash report from `~/Library/Logs/DiagnosticReports/` and `~/Library/Application Support/PR Viewer/Diagnostics/events.log`. When the app opens, **Diagnostics → Include latest macOS crash report → Copy Report** collects both. Review reports for private repository names and paths before sharing.

Source builds now include **PR Viewer → Check for Updates…**. Updates are downloaded and verified by Sparkle, then installed on request. Automatic updates are off. Editors/ongoing work block restart, and unfinished drafts require confirmation. Existing releases need one manual upgrade to the first updater-enabled release when it is published.

## Build from source

### Prerequisites

- A Mac running **macOS 14 or later**.
- A **Swift 6.2 or newer compatible toolchain**, available through Xcode or an installed Swift toolchain, plus the macOS SDK and command-line tools. Select the intended toolchain with `xcode-select`/`DEVELOPER_DIR` if more than one is installed.
- `git` for local repository integration; **GitHub CLI (`gh`)** for the recommended authentication flow. Both must be usable from Terminal. The app discovers `gh` in standard Homebrew/system locations.
- SwiftPM downloads the pinned Sparkle updater dependency. No Node.js runtime, paid Apple developer account, or custom font installation is required for a local build.

Confirm the environment:

```sh
swift --version
xcrun --show-sdk-path
git --version
gh --version
```

### Build the application bundle

```sh
git clone https://github.com/3digitdev/pr-viewer.git
cd pr-viewer
./build-app.sh
open '.build/PR Viewer.app'
```

The script compiles a release executable, copies the icon and SwiftPM resource bundle, and applies an **ad-hoc signature**. Output is `.build/PR Viewer.app`, built for the current toolchain's host architecture. Quit any running copy before replacing it. You can copy the completed bundle to Applications manually.

The bundle identifier remains `local.reviewdesk.prototype` so the existing app's preferences and draft storage continue to be used. The Swift package/executable target is named `PRViewer`; the displayed app name is **PR Viewer**. `Packaging/Info.plist` defines the app metadata, and `Design/PRViewer.icns` is the current silver/green icon.

For development, open `Package.swift` in Xcode and run the `PRViewer` executable, or use:

```sh
swift run PRViewer
```

Use the packaged app when checking Finder/Dock icons and bundled resources. Ad-hoc signing is intended for local use; distribution to other Macs requires your own signing/notarization process.

### Verify and benchmark

```sh
./verify.sh
```

This compiles the app sources in verification mode and runs the custom assertion harness (currently 67 checks), covering API decoding/mutations, diff mapping, cache/filter behavior, persistence, and navigation. It does not post real reviews.

For the rendering benchmark, provide your own GitHub Contents API response JSON; no employer source fixture is checked into this repository:

```sh
./benchmark.sh /absolute/path/to/github-contents-response.json
```

See [Performance.md](Performance.md) for fixture requirements and how to interpret the results. Build/test outputs stay under `.build/` and are ignored by Git.
