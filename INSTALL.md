# Install PR Viewer

## Requirements

- **macOS 14 or newer, Apple Silicon (M1 or newer)** for the downloadable app. Intel users can build from source with Swift 6.2 or newer.
- GitHub.com account with access to the repositories you review.
- Git and [GitHub CLI](https://cli.github.com/), installed and authenticated on your Mac.

## Install the preview

1. [Download the pre-built app ZIP](https://github.com/3digitdev/pr-viewer/releases/download/v0.16.1/PR-Viewer-0.16.1-macOS-arm64.zip). **No Xcode, Swift, or building is required.**
2. Double-click the ZIP to extract **PR Viewer.app**, then move it into **Applications**. Quit an older copy before replacing it.
3. Launch **/Applications/PR Viewer.app**.

**This preview is ad-hoc signed and is not Apple Developer ID signed or notarized.** macOS may block its first launch. Review [Apple's guidance](https://support.apple.com/en-us/102445) before deciding whether to allow it through System Settings → Privacy & Security. Managed company Macs may prevent installation. Building from source is an alternative; no installer disables security controls. Future notarized releases will remove this limitation.

The optional DMG asset contains the same pre-built app with a drag-to-Applications shortcut. There is no auto-updater yet. Download a later release and replace the app to update. SHA-256 checksums are provided in `SHA256SUMS.txt`.

## Connect GitHub

Install GitHub CLI from its official instructions (or `brew install gh` if you already use Homebrew), then run:

```sh
gh auth login --hostname github.com
gh auth status
```

Clone a repository you can access. In PR Viewer choose **Open local repository…**, select its checkout folder, and connect. Your own `gh` authorization is used; the app does not include anyone else's GitHub credentials. Organization SSO/approval requirements still apply. No branch checkout or Git fetch is performed automatically.

Choose a PR or press **⌘K** to search. The eye marks files reviewed; **Finish review** defaults to Approve. Submitting a review, posting a comment, replying, and resolving conversations modify GitHub.

Unfinished drafts prompt Preserve / Clear / Cancel when leaving a PR. Preserved drafts and reviewed-file progress last only for the current app session and clear on approval, confirmed merge, or app shutdown. Saved filters persist across launches.

## Optional Firefox integration

Firefox remains your default browser. Routing only applies to repositories you explicitly open in PR Viewer.

1. Install the **Mozilla-signed** PR Viewer Firefox extension if a signed `.xpi` is included with the release. An unsigned extension source ZIP is for development only; it is not a persistent Firefox installation.
2. Download and extract the integrations ZIP. With Python 3 installed, register the bridge:

   ```sh
   python3 Firefox/install-host.py --app '/Applications/PR Viewer.app'
   ```

3. Open a repository in PR Viewer, then visit one of its PR links in Firefox. A successful handoff opens PR Viewer and closes the routed tab. The app's **GitHub** button bypasses routing and opens Firefox.

If no signed `.xpi` is included, this optional integration requires signing the extension through Mozilla; see the Firefox README in the integrations ZIP. The macOS app works fully without the extension. Re-run bridge registration if you move the app. No default-browser change is needed.

The Slack integration in the ZIP is an optional service for workspace administrators. It is not installed automatically and requires separate Slack app approval/tokens. Never share those tokens with other users or commit them to Git.

## Troubleshooting

Use the status bar's diagnostics button to copy a report. Check it for private repository names, paths, and comments before posting it publicly. Report issues at [GitHub Issues](https://github.com/3digitdev/pr-viewer/issues).

For build instructions and feature details, see the [README](https://github.com/3digitdev/pr-viewer#build-from-source).
