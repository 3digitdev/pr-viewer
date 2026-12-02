# Diff rendering performance

Measured on this Mac on 2026-11-24 using a local JSON fixture (not distributed). The fixture has 1,861 source lines; the benchmark adds a hunk header and retains the trailing empty line, yielding 1,863 table rows. No repository content is sent to a rendering service.

## Results

Same optimized benchmark executable, three runs, median elapsed time:

| Approach | Mount and layout | Notes |
| --- | ---: | --- |
| Former SwiftUI renderer, both layouts retained | 2,393 ms | Full row hierarchy, gestures, empty annotation groups, geometry preferences |
| Eager SwiftUI text-only control | 197 ms | Omits review controls; lower-complexity comparison |
| Lazy SwiftUI text-only control | 5.2 ms | Omits review controls and split scrolling; demonstrates the benefit of virtualization |
| Native reusable table | 37.8 ms | Code drawing, gutters, row recycling, native scrolling, range selection support |

The native renderer mounted approximately 63 times faster than the former renderer in this fixture. It created **27 available native row views for 1,863 rows**. Twenty warm split/unified updates took a median 14.4 ms total (about 0.72 ms per update). This measures the synchronous model/layout update, not end-to-end display latency.

Cold syntax highlighting was approximately 247 ms before replacing repeated `IndexSet` intersections/unions with a UTF-16 ownership mask; afterward it measured a median **41.7 ms**. Cached highlighting lookup was approximately 0.26 ms per call. The mask preserves token precedence so strings/comments still protect their contents from keyword rules. Reusing color/font objects and a bridged source string alone did not materially improve the cold result.

These are **offscreen component measurements**, not GitHub request timings or a promise about every frame. The benchmark uses the same tokenizer with fallback theme colors under `VERIFY`. Conversation controls are exercised separately in the running application. A recorded cold seven-file PR load before the tokenizer change took 2,480 ms, including 869 ms of API metadata access. Diagnostics now records cold preparation and prepared-cache-hit timing separately.

## Implementation

- One `NSTableView` renders the selected file and recycles visible code rows. Code is drawn with cached attributed strings; it does not instantiate SwiftUI controls per source line.
- Only actual annotation rows host SwiftUI conversation and draft controls. Their measured heights update the native table. Original and modified code remain aligned around comments.
- Split/unified reuse the table and highlighted data. Each mode preserves its horizontal scroll positions. Both split panes remain equal width; gutters remain fixed while code scrolls.
- Mouse range selection uses patch row identities and existing side/hunk validation. Plain code clicks do not open a composer. The gutter and accessibility action can open single-line comments.
- Prepared files and highlighting are reused within the currently open PR. Leaving a PR clears these caches, including full source contents. Reopening it loads fresh metadata and files.
- All files still preload and highlight before the PR is published to the workspace. The shipped app is now a release build.
- The previous renderer is retained only under `VERIFY` to keep the benchmark reproducible; production uses the native table.

## Alternatives evaluated

[Diffs from Pierre](https://diffs.com/docs) provides web virtualization, Shiki highlighting, annotations, and line selection. It is a credible WebKit alternative. It was investigated, but not integrated or timed: a fair implementation would require packaging its web runtime and bridging theme, drafts, thread actions, clipboard, links, accessibility, and line selection. The measured native change already removes the dominant bottleneck while retaining the existing SwiftUI comment controls.

The text-only lazy SwiftUI experiment was faster than the native full-purpose component, but lacks the independent split scrolling and review interactions needed by this application. Its 5.2 ms result is an experimental lower-complexity control, not a production comparison with equivalent usability.

## Reproduce

Capture a GitHub Contents API response for the desired JSON source with your existing `gh` login, then run:

```sh
./benchmark.sh /absolute/path/to/github-contents-response.json
```

`benchmark.sh` builds an optimized local harness and performs no network calls. The input format is the GitHub Contents API object with base64 `content`. Use the same saved input when comparing revisions.

`./verify.sh` includes native row recycling, independent mode scroll positions, range-comment callbacks, plain-click suppression, the accessible comment action, and source eviction under simulated network failure, in addition to the existing review tests.

Live checks on the benchmark PR covered the large JSON, split/unified toggling, scrolling to historical CodeRabbit threads, the existing Reply/Resolve controls, single-line gutter comments, and a three-line drag selection. No comments or reviews were posted.


## Development build loop

Use `./dev-app.sh` for routine UI work. It uses SwiftPM's incremental debug build, creates a separate PR Viewer Preview app, skips browser helper compilation, and reuses unchanged resources/frameworks. Quit and reopen the preview to load rebuilt code. Use optimized builds for app performance measurements and release validation.

Measured locally on December 1, 2026:

| Operation | Time |
| --- | ---: |
| First SwiftPM debug compilation | 30.0 s |
| Warm preview build, packaging and signing | 2.5 s |
| One-file UI text edit, including relinking and packaging | 4.0 s |
| First full verification compilation and execution | 48.5 s |
| Verification with unchanged sources/toolchain | 1.1 s |

These are local development timings, not guarantees. Broader type/API changes can invalidate more files. Verification caches compilation, never the test result: the harness still executes on every invocation. Source hashes include new/deleted files and the compiler/SDK identity. Release packaging invokes verification automatically before building the optimized application and validating signed update artifacts.

## Architecture audit comparison — December 1, 2026

Same Mac, Swift `-O`, same synthetic JSON fixture (1,861 source lines plus one hunk header), three runs of each executable, median elapsed time. The baseline source snapshot was captured before the architecture refactor. No employer source is in the fixture.

| Measurement | Before | After |
| --- | ---: | ---: |
| Cold syntax highlighting, both sides | 102.00 ms | 103.98 ms |
| Warm syntax lookup ×100 | 23.48 ms | 0.03 ms |
| Native diff mount/layout | 52.15 ms | 51.87 ms |
| Native split/unified switch ×20 | 21.81 ms | 21.62 ms |

Cold highlighting, mounting and mode switching are effectively unchanged within ordinary local measurement noise. Warm lookup avoids hashing the full source/patch on each call. Both renderers retained 27 available native row views for 1,862 rows. These remain offscreen component measurements, not network timings or an end-to-end frame-rate guarantee.

The audit also replaces repeated whole-tree scans with one adjacency index, indexes author display names when directory data changes, and limits native annotation updates to visible rows. These algorithm changes are covered by regressions; no numerical speedup is claimed for them here. See `Architecture.md` for lifecycle and adversarial-review findings.
