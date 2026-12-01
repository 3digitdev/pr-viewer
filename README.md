# PR Viewer

A native macOS app for reviewing GitHub.com pull requests, built with SwiftUI and AppKit. Browse PRs, read highlighted diffs and conversations, draft inline comments, and submit reviews using your existing GitHub CLI access.

![PR Viewer showing a sample pull request](docs/images/review-workspace.png)

*Screenshots use the built-in sample workspace; no employer source code is included.*

## Install

Requires **Apple Silicon and macOS 14+**.

1. [Download the pre-built app](https://github.com/3digitdev/pr-viewer/releases/download/v0.16.1/PR-Viewer-0.16.1-macOS-arm64.zip), unzip it, and move **PR Viewer.app** to **Applications**.
2. Install and authenticate GitHub CLI (skip if already set up):

   ```sh
   brew install gh
   gh auth login
   ```

3. Open PR Viewer → **Open local repository…** → choose a GitHub.com checkout. Press **⌘K** to find a PR.

No build tools needed. This preview is ad-hoc signed, **not notarized**; if macOS blocks opening, see [Apple’s first-launch instructions](https://support.apple.com/en-us/102445). A [DMG](https://github.com/3digitdev/pr-viewer/releases) is also available.

### Firefox (optional)

1. [Download the Mozilla-signed extension](https://github.com/3digitdev/pr-viewer/releases/download/v0.16.1/PR-Viewer-Firefox-0.1.1.xpi). In Firefox, open `about:addons` → gear → **Install Add-on From File…** → select the XPI.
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

The [integrations ZIP](https://github.com/3digitdev/pr-viewer/releases/download/v0.16.1/PR-Viewer-integrations.zip) also bundles the signed XPI, bridge script, and optional Slack service. In that ZIP the script is `Firefox/install-host.py`.

## Connect a repository

Open any GitHub.com personal or organization checkout your own `gh` account can access. Organization SSO requirements still apply. GitHub Enterprise hosts are not supported.

The app remembers your selected repository and uses your existing CLI session without copying its token. **Account…** also supports an optional personal access token stored in Keychain. It reads local Git objects when available and otherwise falls back to GitHub; it does not fetch, check out branches, or modify your working tree.

## Browse and filter PRs

- PR lists show 50 results per page. The app preloads and caches open PR metadata; ordinary number/title/author searches and **⌘K** use local matching, including partial matches. Author rows show display names alongside usernames when available in the cached directory; either name is searchable. Initial cache population still requires GitHub access.
- Use the sidebar search, or press **⌘K** for a larger PR search picker. **Open PR URL…** opens a specific GitHub.com PR.
- Filters support multiple authors with **OR** matching, and multiple currently requested reviewers with **OR** matching. Reviewer selections can include both people and teams. Your own account appears in the same search results and selections as everyone else.
- Combine people filters with PR lifecycle, draft state, review decision, and CI status. These filter categories constrain one another. Advanced search qualifiers and status filters may require a GitHub request.
- The app preloads a user/team directory for autocomplete. Team availability depends on what the connected account can see.
- The last applied filters are restored separately for each repository.

### Saved filter sets

Open **Filters…**, adjust your selections, enter a name, and click **Save**. The saved-filter picker reloads a set into the editor; click **Apply filters** to use it for the PR list.

To edit a set, select it, change its filters and/or name, and click **Update**. The trash button deletes the selected set. Choose **New filter set** to save the current selections under another name. Duplicate names are rejected.

Saved sets persist locally across restarts, scoped to the GitHub account and repository. The active set name appears beside **Filters…** in the sidebar; its icon-only reset button clears structured filters and the active set selection. Saving/updating/deleting a set takes effect immediately, independently of applying the list filters. Sets contain people/team and status selections; the sidebar's free-text search is separate.

## Review code and conversations

The three columns contain PR navigation, a collapsible changed-file tree, and the selected file or PR detail. Folder guides show nesting. The eye beside a file marks it reviewed; the closed eye lets you undo that state. Reviewed progress is local, tied to the PR's head commit, and retained only for this app session. A comment badge counts comments for each file. The **Tests** button beside the reviewed count marks all `_test.ex`/`_test.exs` files reviewed, or unmarks them when all are already reviewed. A partial selection becomes fully reviewed.

**Unified** is the default diff mode; **Split** shows equal-width original and modified panes. The app preloads file data and syntax highlighting in the background. Full source at each revision supplies highlighting context, so strings spanning hunk boundaries retain their correct colors. Syntax uses bundled Code Gem light/dark themes; the app's dark appearance uses slate gray surfaces.

Click the comment button beside a line, or drag across lines in one hunk to comment on a range. Existing threads appear inline when an anchor is available. Historical/outdated threads retain their original context when needed. Open threads start expanded; resolved threads start collapsed. Previous/next comment buttons navigate between threads and align the comment's first highlighted line near the top.

Use **Reply** and **Resolve** at the bottom of a thread. Recognized agent comments offer **Copy for agent**. The **Conversations** tab provides another view of threads, with open/resolved and current-file filtering.

The **Description** tab renders the PR description. **CI** lists checks, expandable details where available, and links to GitHub Actions/check pages. Results cache per account/repository/commit across tab switches; pending checks refresh after 20 seconds and completed checks after five minutes. Refresh forces an update. The link button in the PR header copies the PR URL. Green/red addition/deletion counts appear in the PR header, search cards, file tree, and diff file header. PRs also show age in whole hours below a day (`13h`) and whole days afterward (`18d`); closed PRs use their closing date. A stack icon and base-to-top position (`2/7`) appear beside age in headers and search cards. Native stack positions preload and persist per repository. Search cards expose full titles on hover.

## Pull request stacks

PR Viewer detects native GitHub stacks using the [Stacks API](https://docs.github.com/en/rest/pulls/stacks). It also recognizes explicit ordered `Stack: #101, #102, …` lists in descriptions when the current PR is included. It does not infer stacks from arbitrary PR links or similar titles.

For a detected stack, **Stack** appears to the right of CI. It shows PRs from top to base with CI rollup, review decision, draft/published/merged/closed state, and counts of discussion comments and review threads. Expand the comments button to read discussion comments and review threads. Click a PR title to open it in the app.

**Up** beside the title moves toward the top (later PRs); **Down** moves toward the base (earlier PRs). End buttons are disabled. Membership/status summaries are cached for 60 seconds while viewing the current PR; use the Stack tab's Refresh to reload. Detection is read-only and never creates or changes a GitHub stack.

## Write and submit a review

![Review editor with formatting tools and review decisions](docs/images/review-editor.png)

The comment editor supports bold, italics, quotes, lists, links, code blocks, preview, and suggested changes where modified source is available. Code blocks have syntax highlighting in preview. Rendered comments support common Markdown, emoji shortcodes, and supported embedded image tags.

- **Add to review** keeps an inline comment as a local draft.
- **Post now** sends that comment immediately to GitHub.
- **Finish review** submits draft inline comments with **Comment**, **Approve**, or **Request changes** and an optional review summary. Request Changes requires review text.

Drafts are stored on this Mac for the current session, separated by account, PR, and commit; they are not GitHub pending reviews. Leaving a PR with drafts prompts Preserve, Clear, or Cancel. Approval, confirmed merge, and app shutdown clear preserved drafts and reviewed-file progress. If the PR head changes, refresh and recreate outdated drafts before submitting. The app checks the active account and PR revision before posting. If a network failure leaves submission uncertain, inspect GitHub before retrying to avoid duplicates.

## Keyboard shortcuts and appearance

| Action | Shortcut |
| --- | --- |
| Find a PR | ⌘K |
| Focus sidebar search | ⌘F |
| Open PR URL | ⌘O |
| Open local repository | ⇧⌘O |
| Refresh | ⌘R |
| Focus PR list / file tree | ⌘1 / ⌘2 |
| Show diff / conversations | ⌘3 / ⌘4 |
| Previous / next PR | ⌥⌘↑ / ⌥⌘↓ |
| Previous / next file | ⌃⌘↑ / ⌃⌘↓ |
| Previous / next page | ⌥⌘← / ⌥⌘→ |
| Finish review | ⇧⌘Return |
| Close modal | Escape |

Use **Appearance → Light / Dark / System** to choose a persistent theme. Controls follow a compact native design; TT Hoves Pro is used if installed, otherwise the system font is used.

## How it works

- **SwiftUI** owns navigation, filters, forms, comment cards, and review state. **AppKit** supplies a virtualized `NSTableView` diff renderer and native text editing. Small WebKit views handle supported embedded media.
- `PRViewer.swift` contains app/workspace state and review submission. `GitHub.swift` and `LocalRepository.swift` implement API transport and read-only local Git access.
- `VirtualDiffView.swift`, `DiffHighlight.swift`, and `FileTree.swift` handle code rendering, full-file lexical highlighting, selection, and file navigation. The highlighter is not a semantic language server.
- `PRFilters.swift`, `ReviewerAutocomplete.swift`, `PeopleDirectory.swift`, and `QuickPRSearch.swift` implement saved sets, filtering, directory completion, and cached browsing.
- `Conversations.swift`, `MarkdownComment.swift`, and the editor files implement threads and Markdown composition/rendering.
- Full PR detail caches (diffs, sources, highlighting, conversations, CI, and stack details) clear when switching away. Repository search metadata and the people directory remain cached for browsing. Leaving unfinished review drafts prompts Preserve / Clear / Cancel. Preserved drafts, review summaries, and reviewed-file states survive PR switches only within the current app session; successful approval, a confirmed merge on a network PR-list refresh, and app shutdown clear them. Startup also clears leftovers from an unclean shutdown. Saved filters remain permanent; PAT credentials use Keychain.
- `Diagnostics.swift` records activity/errors and exposes a copyable report through the bottom status bar. Reports may include local paths, repository names, and error details: review them before sharing. Abrupt termination can also require a macOS crash report.

See [RELEASING.md](RELEASING.md) for packaging/signing instructions.

See [Performance.md](Performance.md) for the native-renderer benchmark, measured alternatives, and limitations. Its historical timings describe the recorded fixture, not all PRs or network conditions.

### Scope and limitations

One connected account/local checkout at a time; GitHub.com only. GitHub permissions and API limits still apply. Search browsing is limited to GitHub's first 1,000 matches; mixed user/team searches can show an estimated count until both result branches are exhausted. Binary/oversized patches and unavailable revisions may have limited rendering or comment placement. General PR issue comments and overall review-summary conversations are not currently included in the thread view.

The signed-out sample workspace supports local exploration without posting to GitHub. Connected **Post now**, review submission, replies, and resolve actions are real GitHub writes.

## Open links from Slack and Firefox

Firefox can remain your default browser. The [Firefox extension](Extensions/Firefox/README.md) uses a small native bridge to open PRs only for repositories you have explicitly opened in PR Viewer. Its toolbar popup can pause automatic opening. The PR header’s **GitHub** button opens the browser directly and bypasses both the extension and the optional system router.

The [prepared Slack integration](Integrations/Slack/README.md) adds an **Open in PR Viewer** preview button for allowlisted PR links. It uses Socket Mode and needs no public launch-page server. Install the Firefox extension/bridge on participating Macs; without it the button falls back to GitHub. Slack installation and credentials must be supplied separately; nothing is installed automatically.

An optional system-wide router remains under **PR Viewer → Settings → Link routing**. It requires becoming the macOS default web-link handler, routes PRs only for repositories opened in PR Viewer, and forwards everything else to the previous browser. Leave it disabled when using Firefox integration. Disabling restores the previous browser. Keep the app bundle in place while it is enabled.

Direct links such as `prviewer://github.com/example/project/pull/123` also open a PR. Incoming links wait while a comment/review editor is open. File-specific paths and fragments currently resolve to the PR’s default diff rather than a particular file/comment. The build script compiles and signs both local helpers.

## Build from source

### Prerequisites

- A Mac running **macOS 14 or later**.
- A **Swift 6.2 or newer compatible toolchain**, available through Xcode or an installed Swift toolchain, plus the macOS SDK and command-line tools. Select the intended toolchain with `xcode-select`/`DEVELOPER_DIR` if more than one is installed.
- `git` for local repository integration; **GitHub CLI (`gh`)** for the recommended authentication flow. Both must be usable from Terminal. The app discovers `gh` in standard Homebrew/system locations.
- No third-party Swift package dependencies, Node.js runtime, paid Apple developer account, or custom font installation is required for a local build.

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

This compiles the app sources in verification mode and runs the custom assertion harness (currently 64 checks), covering API decoding/mutations, diff mapping, cache/filter behavior, persistence, and navigation. It does not post real reviews.

For the rendering benchmark, provide your own GitHub Contents API response JSON; no employer source fixture is checked into this repository:

```sh
./benchmark.sh /absolute/path/to/github-contents-response.json
```

See [Performance.md](Performance.md) for fixture requirements and how to interpret the results. Build/test outputs stay under `.build/` and are ignored by Git.
