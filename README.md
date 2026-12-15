# PR Viewer

A native macOS app for reviewing GitHub.com pull requests, built with SwiftUI and AppKit. Browse PRs, read highlighted diffs and conversations, draft inline comments, and submit reviews using your existing GitHub CLI access.

![PR Viewer showing a sample pull request](docs/images/review-workspace.png)

*Screenshots use the built-in sample workspace; no employer source code is included.*

## Install

Requires **Apple Silicon and macOS 14+**.

1. [Download the pre-built app](https://github.com/3digitdev/pr-viewer/releases/download/v0.25.0/PR.Viewer.zip), unzip it, and move **PR Viewer.app** to **Applications**.
2. Install and authenticate GitHub CLI (skip if already set up):

   ```sh
   brew install gh
   gh auth login
   ```

3. Open PR Viewer → **Open local repository…** → choose a GitHub.com checkout. Press **⌘K** to find a PR by number, title, author, or a GitHub PR URL from the current repository. **Account…** detects your existing GitHub CLI sign-in and lists permissions if you prefer a token.

Or install the pre-built app from Terminal (quit any running copy first):

```sh
gh release download v0.25.0 -R 3digitdev/pr-viewer -p 'PR.Viewer.zip' -O - | ditto -xk - /Applications
```

No build tools needed. This preview is ad-hoc signed, **not notarized**; if macOS blocks opening, see [Apple’s first-launch instructions](https://support.apple.com/en-us/102445). A [DMG](https://github.com/3digitdev/pr-viewer/releases) is also available.

### Settings

Press **⌘,** for appearance, syntax colors, separate fonts and sizes for each view, review and comment defaults, and a default saved filter per account and repository. Code indentation defaults to two spaces, with optional detection from the selected file’s diff. Changes save automatically.

### Browser extensions (optional)

Choose **PR Viewer → Browser Extensions…**:

- **Firefox:** click **Install in Firefox…** and approve the browser prompt. The app includes the signed extension and registers its bridge.
- **Chrome:** click **Set up Chrome…**, enable **Developer mode → Load unpacked**, then paste the folder path the app copied. The bridge and extension ID are automatic.

No Terminal commands, separate downloads, or manifest editing. Your default browser stays unchanged; only repositories opened in PR Viewer are routed. The setup window shows bridge/connection status and can disable the bridge. Browser approval is still required. Firefox 140+ and Chrome 120+ supported. Older manually installed Chrome copies should be removed to avoid duplicates.

## Features

- Switch between **PR Review** and **My PRs** from the left navigation rail. My PRs manages your open PRs without leaving the view: CI pipelines/jobs and failure details, reruns, conversations and diff context, publish/draft, merge/auto-merge, labels, target branches, and stack creation/navigation. Merge the default branch into a PR without rebasing and see its behind count.
- Fast PR search with **⌘K**, author/reviewer/team filters, and saved filter sets.
- Syntax-highlighted unified or split diffs, a file tree, and reviewed-file tracking. Collapse the PR sidebar and file tree independently to give the diff more space.
- Inline conversations, replies, and resolving threads.
- Markdown comments, code suggestions, and **Approve / Request changes / Comment** reviews.
- PR descriptions with offline Mermaid diagrams, CI checks, and native GitHub, Graphite, and branch-linked stack navigation.
- Markdown files default to **Rendered**, with a **Raw** diff toggle and **Original / Modified** revision controls. Mermaid diagrams render inline; `.mmd` and `.mermaid` files also have diagram previews.
- Light and dark themes, plus optional Firefox and Chrome extensions.

![Review editor](docs/images/review-editor.png)

My PRs management needs the corresponding GitHub permissions: **Pull requests: write**, **Actions: write** for reruns, **Contents: write** for merges, and **Issues: write** for labels. GitHub branch protection and organization policies still apply. Merging the default branch into a PR currently supports same-repository branches; fork PRs can still be reviewed. Native stack creation uses compatible, unambiguous branch chains, ordered bottom to top.

Works with GitHub.com personal and organization repositories through your own GitHub CLI access. GitHub Enterprise is not supported. Drafts and reviewed-file progress last for the current app session and clear on approval, confirmed merge, or shutdown. Saved filters persist.

Use **Appearance → Diff syntax highlighting…** to copy the current Zed, VS Code, Neovim, or IntelliJ IDEA syntax colors for diffs and code blocks. This does not change the app’s light/dark appearance. Click **Import syntax colors** again after changing your editor theme, or **Use Code Gem** to reset. Imports stay local. Zed/VS Code read local settings and installed theme files; Neovim briefly runs your configuration headlessly. IntelliJ reads the most recently saved IDEA color-scheme settings, user `.icls` schemes, and installed IDE/plugin schemes with inheritance. VS Code currently uses its default local profile; semantic-token rules and editor-specific syntax categories may differ.

If the app crashes, share the macOS crash report from `~/Library/Logs/DiagnosticReports/` and `~/Library/Application Support/PR Viewer/Diagnostics/events.log`. When the app opens, **Diagnostics → Include latest macOS crash report → Copy Report** collects both. Review reports for private repository names and paths before sharing.

Choose **PR Viewer → Check for Updates…** to check for a newer release. The app also checks in the background at startup and every four hours while running. Sparkle offers available updates; downloading and installation require your action. Editors/ongoing work block restart, and unfinished drafts require confirmation. Versions before 0.16.4 need one manual upgrade to enable in-app updates.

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

For day-to-day development, quit any running preview, then use the incremental debug build:

```sh
./dev-app.sh
open '.build/PR Viewer Preview.app'
```

The preview has separate preferences, Keychain storage, repository-link scope, and diagnostics. It does not register browser links or enable browser setup/automatic updates. Your installed app stays untouched. The first debug build warms the compiler cache; subsequent builds reuse unchanged files and framework resources. Restart the preview to see rebuilt code.

For small UI edits, build the preview and check the affected UI. Run the full verification suite for behavior/API/persistence changes and before publishing. `./release.sh` runs verification automatically before building the optimized distribution; it does not publish anything. Xcode or `swift run PRViewer` also work, but use the packaged preview to check bundled resources and icons.

### Verify and benchmark

```sh
./verify.sh
```

This runs the custom assertion harness (currently 90 checks), recompiling verification sources only when their content or the Swift toolchain changes, covering API decoding/mutations, diff mapping, cache/filter behavior, persistence, and navigation. It does not post real reviews.

For all Swift, Firefox/Chrome, and script checks, run `./regression.sh` (also requires Node.js on PATH; `PR_VIEWER_NODE` can select another executable). The architecture and audit notes are in [Architecture.md](Architecture.md).

For the rendering benchmark, provide your own GitHub Contents API response JSON; no employer source fixture is checked into this repository:

```sh
./benchmark.sh /absolute/path/to/github-contents-response.json
```

See [Performance.md](Performance.md) for fixture requirements and how to interpret the results. Build/test outputs stay under `.build/` and are ignored by Git.
