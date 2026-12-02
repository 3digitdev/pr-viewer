# Architecture and audit

Audited December 1, 2026. This is an incremental refactor of the existing app, including PR Review and My PRs; it does not replace the native renderer or change the app’s feature set.

## Ownership

| Layer | Responsibility | Primary files |
| --- | --- | --- |
| Application | Window, menus, appearance, updates and shutdown | `PRViewerApp.swift`, `AppUpdater.swift`, `NavigationCommands.swift` |
| Navigation | One explicit location: PR Review, My PRs list, or My PRs detail | `AppViews.swift`, `ReviewWorkspace.swift` |
| Account/repository | Authentication, list metadata, selection and session boundaries | `ReviewStore.swift` |
| Shared PR detail | File tree, description, diff, conversations and stack navigation | `ReviewWorkspace.swift`, `PRDetails.swift`, `Conversations.swift`, `Stack.swift` |
| My PRs directory | Authored-PR metadata, search and scroll position retained across view recreation | `MyPRDirectory.swift` |
| Repository refresh | Shared registry of repository cache jobs, initial warm-up, hourly refresh and wake/foreground catch-up | `RepositoryRefresh.swift` |
| Repository branches | Account-scoped repository cache; background warm-up, five-minute freshness, foreground refresh, deduplicated loads and stale-data fallback | `RepositoryBranches.swift` |
| PR management | Current PR metadata, Actions runs/jobs, settings, guarded submissions | `PRManagement.swift`; UI in `PRManagementViews.swift` |
| Transport | HTTP/CLI requests, decoding and bounded pagination | `GitHub.swift`, `LocalRepository.swift` |
| Rendering | Virtual native diff, syntax, safe Markdown and offline Mermaid | `VirtualDiffView.swift`, `DiffHighlight.swift`, `MarkdownComment.swift`, `MermaidDiagram.swift` |
| Integrations | Browser bypass/routing, native bridge setup and signed updates | `PRLink.swift`, `LinkRouting.swift`, `BrowserExtensions.swift`, `Tools/`, `Extensions/` |

PR Review and My PRs share one detail renderer, not two hidden copies. The directory model retains list/search/scroll state when its SwiftUI view is unmounted. The tree remains alongside the diff in both views. Layout, lifecycle observers, async tasks, and sheets are separate SwiftUI expressions so the compiler does not have to infer one enormous expression.

`GitHubClient` is a value containing the selected credentials/transport. Tests inject URLSession/URLProtocol fixtures rather than substituting production write behavior. Check-run status and Actions pipeline management remain separate domains: third-party checks and GitHub Actions jobs have different APIs and controls. They share transport and pagination rather than being forced into one lossy model.

## Lifetime rules

- Connection changes advance a connection identity, clear account-derived directories and full PR data, and invalidate older requests.
- PR changes advance the detail epoch and clear full sources, syntax, threads, stack details and CI. Session-only drafts and reviewed-file progress keep their existing retention rules.
- Repeated refreshes of the same scope use request identities: an older response cannot overwrite a newer result.
- Actions jobs and annotations belong to the active CI request/attempt. A changed commit or refreshed attempt invalidates dependent data and late responses.
- Commands propagate cancellation to their subprocesses. Cancelled source loads do not fall back to another network request or continue warming syntax.
- Management submissions share the store’s exclusive posting gate and revalidate CLI account identity before writes. Draft and auto-merge changes require the returned PR ID and state to confirm success.

## Adversarial findings addressed

| Severity | Finding | Change |
| --- | --- | --- |
| High | Account reconnect/disconnect reset only some caches; old detail work could survive | One connection reset clears all account/detail domains and advances the detail epoch |
| High | Management writes could overlap an existing reply/review submission | Shared exclusive posting gate and CLI identity validation |
| High | Empty GraphQL mutation acknowledgements did not prove the requested state changed | Validate returned PR identity and draft/auto-merge state |
| Medium | Older forced directory/detail refreshes could win | Request identity checks before publication |
| Medium | Jobs/annotations could repopulate CI after the commit or attempt changed | Separate CI request identity and dependent-cache invalidation |
| Medium | Actions pagination could silently return a truncated list | Shared bounded paginator rejects partial success |
| Medium | People/team pagination could follow cyclic cursors indefinitely | Track visited cursors and enforce a bound; review-thread cursors receive the same protection |
| Medium | Cancelling a Swift task left detached gh/git subprocesses running | Locked subprocess lifetime with cancellation propagation |
| Medium | A refreshed file with the same path/head could keep old native rendering | Include source revision in native renderer identity |
| Performance | File tree construction scanned every path for each folder | Build parent/child adjacency once |
| Performance | Every syntax cache lookup hashed the full patch and source | Revision-based, collision-safe cache key; source replacement invalidates it |
| Performance | Each displayed author recomputed the whole people index | Rebuild the display-name index only when directory entries change |
| Performance | Native diff updates scanned all rows to find visible annotation hosts | Visit only the visible native row range |
| Maintenance | A large source file mixed app entry, models, store, workspace and forms | Separate those responsibilities; separate management state/API from UI |
| Maintenance | Two hidden workspace trees remained mounted | Explicit navigation state and one mounted workspace |
| Accessibility | Segmented controls exposed identical labels for every button | Give each option its own label and retain the group label |

## Boundaries retained deliberately

- No additional rendering framework or generic repository abstraction: the existing native virtualization and injectable transport already provide useful boundaries.
- Full-file tokenization remains on the main actor because it produces AppKit attributed text. It is warmed before opening a PR and measured with optimized benchmarks; moving it off-actor would require a separate immutable tokenizer output and a careful theme handoff.
- Markdown is a constrained renderer, not a complete browser/GitHub implementation. Mermaid remains local, strict-mode, network-blocked, and navigation-blocked.
- IntelliJ/Zed/VS Code imports read theme data. Neovim import intentionally runs the user’s local configuration, as disclosed in the UI.
- The native host and browser URL policies retain repository allowlists and explicit browser bypass behavior. Signed Firefox artifacts are not modified by this refactor.
- GitHub mutation behavior is verified with stubs. Manual testing does not submit comments/reviews, rerun CI, merge, retarget, edit labels, or create stacks on real PRs.
- This audit is not a guarantee that every external GitHub policy, browser installation, macOS version, fork topology, or malformed document is supported. Server permissions and branch protection remain authoritative.

## Regression workflow

Use `./dev-app.sh` for routine UI edits. Use `./verify.sh` for Swift behavior changes. Use `./regression.sh` for the full Swift, Firefox/Chrome and script checks; it requires Node.js, with an optional `PR_VIEWER_NODE` executable override. Tests use synthetic data. The verification fingerprint includes every Swift test file.

An optimized app build and the synthetic renderer benchmark are additional audit checks. See `Performance.md` for measurements and their limits. Packaging remains local until a release is explicitly requested.

## Validation completed

- **86 Swift checks passed**, including explicit late-response, account-reset, same-commit refresh, CI-attempt, exclusive-submission, unconfirmed-mutation, pagination, process-cancellation, syntax-revision and renderer-replacement regressions.
- **7 Firefox/Chrome test files passed**: routing, repository scope, browser bypass, successful/failed handoff tab closing, and Chrome setup/startup behavior.
- Python integration scripts and browser manifests parse; shell scripts pass syntax checks.
- Both the debug preview and optimized application bundle build. Installed Applications copies are not replaced and no release is published.
- Optimized before/after renderer results are recorded in `Performance.md`; no meaningful mount/switch regression was observed.

Manual checks used the isolated preview and read-only GitHub data:

| Area | Checks |
| --- | --- |
| Both views | Navigation rail, My PRs list/detail/back, retained list search, shared file tree, focus shortcut staying within My PRs |
| Search | Cmd+K, cached number/title results, mismatched-repository URL warning, immediate sheet dismissal |
| Tree/review progress | Folders, LOC/comment indicators, bulk test toggle and restoration, independent tree collapse |
| Diff | Large JSON file, native scrolling, split/unified layouts, comment cards and diff-context jumps |
| Description | Markdown paragraphs, bullets, tables, checkboxes and full-width layout |
| Conversations | Filters, fully centered empty state, jump-to-diff and next-comment controls |
| Editing | Accessible inline-comment action, drag-select lines 7–9, suggested-change source, Down Arrow leaving a code block, rich Markdown/code/Mermaid preview, cancel without saving |
| Review | Approved default decision and Escape dismissal; no submission |
| CI | Status list, Actions pipeline/job expansion, failed jobs first, inline failure annotation and cached detail data |
| Management | Repository labels, branch-prefix suggestions, blocked merge disabled, auto-merge option and Escape dismissal |
| Stack | Graphite stack structure, positions, CI/review statuses and navigation controls |
| Appearance | Light/dark list and diff, folder colors, selected tabs, then restore original appearance |
| Other dialogs | Author display-name filtering, GitHub CLI detection/permissions, diagnostics and cancellation |

No live comments, replies, reviews, CI reruns, label edits, retargets, merges or stack changes were submitted. Those paths use stubbed requests. Browser installation/default-browser changes and a Sparkle installation/relaunch were not performed during the sweep. A prior-session warning and the intentionally tested wrong-repository validation message were present in diagnostics; no new unexpected errors or crashes were observed.

Final bundle checks also passed: deep/strict code-signature verification, bundled syntax/emoji/Mermaid/icon resources, and preview bundle isolation. The final scroll-position retention adjustment passed the full automated suite and both builds. The rebuilt preview was then restarted successfully: account restoration, My PRs search, opening a PR with its file tree/diff, and returning to the preserved search all passed. Multi-row scroll-offset restoration is covered by state tests; the live account had only one open PR, so a long-list offset was not manually exercised.

Repository branch names are session-only repository metadata, shared across PR/detail switches. Opening a repository starts a background load. The central repository refresh coordinator checks due work once per minute, including while the app is in the background; branches refresh every five minutes, and PR metadata, people/teams and stack directories refresh hourly. Returning to the app or opening the picker also checks freshness. Refreshes keep a complete cached snapshot visible and publish deletions only after a successful full fetch. Failed requests retain cached data and retry no more than once per minute automatically. The picker offers an explicit refresh. Account changes clear and cancel every branch-cache entry.

The coordinator runs in the app process, not as an installed daemon. Wake and foreground events catch up overdue work once; missed intervals do not replay. Jobs run concurrently with one in-flight task per cache domain. Repo/account changes cancel old jobs and reset scheduling; credentials still use each cache’s existing account guards. Manual workspace refresh uses the same registry. New repository cache domains should add a named job in `configureRepositoryRefresh`, with the hourly default unless they need a different cadence. PR diffs, conversations, CI details and review/draft state are excluded.

Workspace history stores up to 100 lightweight destinations (view, repo/PR address, tab and selected author), never PR payloads. Back/Forward use Cmd+[ / Cmd+] in the Review menu, with Cmd+Left / Cmd+Right aliases scoped to the current window. Navigation shares the existing draft-preservation and submission guards; an account change clears history. A fresh navigation after going back truncates the forward path. Small text uses shared 12pt metadata and 11pt secondary metadata fonts.

Actions output is fetched on demand per job by `CIJobLogs`, shared by check cards and management pipelines. Failed steps open automatically; other steps and full-job output are available on demand, with group folding, search, copy and error highlighting. Log parsing runs away from the main actor. Raw log timestamps are matched to second-precision GitHub step boundaries, so adjacent steps can overlap; full-job output preserves context. Rendering is capped to the beginning/end of logs over 4 MiB, with an explicit notice. Logs stay in memory only for the current PR and clear on detail eviction, account changes and CI refresh. Expired/unavailable output has an explicit retry state.
