import AppKit

@MainActor final class RouterDelegate: NSObject, NSApplicationDelegate {
    private var pending = 0
    func applicationDidFinishLaunching(_ notification: Notification) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            if self?.pending == 0 { NSApp.terminate(nil) }
        }
    }
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            guard ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { continue }
            pending += 1
            Task {
                defer { pending -= 1; if pending == 0 { NSApp.terminate(nil) } }
                do {
                    let destination: URL
                    let address: URL
                    if PRLink.isAllowed(url, repositories: PRLinkScope.repositories), let link = PRLink.appURL(url) {
                        destination = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                        address = link
                    } else {
                        let defaults = UserDefaults(suiteName: "local.reviewdesk.linkrouter")!
                        guard let browser = defaults.url(forKey: "fallback." + (url.scheme?.lowercased() ?? "https")),
                              let identifier = Bundle(url: browser)?.bundleIdentifier,
                              !["local.reviewdesk.linkrouter", "local.reviewdesk.prototype"].contains(identifier) else {
                            throw NSError(domain: "PRViewerLinkRouter", code: 1, userInfo: [NSLocalizedDescriptionKey: "No forwarding browser is configured. Disable link routing in PR Viewer settings and enable it again."])
                        }
                        destination = browser; address = url
                    }
                    _ = try await NSWorkspace.shared.open([address], withApplicationAt: destination, configuration: NSWorkspace.OpenConfiguration())
                } catch {
                    let alert = NSAlert(); alert.messageText = "Couldn’t open link"; alert.informativeText = error.localizedDescription
                    alert.runModal()
                }
            }
        }
    }
}
@main struct LinkRouterMain {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = RouterDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}
