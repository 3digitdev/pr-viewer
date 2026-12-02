# Development workflow

- Use optimized builds when investigating runtime performance; debug timings are not release performance.
- Routine UI edits: use `./dev-app.sh` (incremental SwiftPM debug build) and manually check the affected UI in `.build/PR Viewer Preview.app`.
- Do not compile copied app sources with raw `swiftc` for previews, or run production builds after every small UI change. Keep the installed app untouched.
- Quit the preview before reopening a rebuilt version. The preview uses separate preferences, Keychain service, link scope and diagnostics; browser setup and the updater are disabled.
- Run `./verify.sh` for meaningful behavior/API/persistence changes, failures needing investigation, and before publishing. It reuses its executable when sources and toolchain are unchanged.
- `./release.sh` automatically runs verification, then builds and packages the optimized app and checks signed update artifacts. Publishing still requires the user's request.
- Never manually submit comments, reviews, resolutions or CI reruns during tests. Use read-only live checks or stubbed API tests.

- After architectural changes, run `./regression.sh` (Swift plus browser/script checks) and manually exercise both views in the isolated preview. Node.js is required for extension tests.
