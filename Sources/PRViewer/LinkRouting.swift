import SwiftUI
import AppKit
import CoreServices

@MainActor @Observable final class IncomingPRLink {
    static let shared = IncomingPRLink()
    var pending: URL?
    func receive(_ url: URL) {
        guard let canonical = PRLink.githubURL(url) else { return }
        pending = canonical
        NSApp.activate(ignoringOtherApps: true)
    }
}

@MainActor @Observable final class LinkRoutingPreferences {
    static let helperID = "local.reviewdesk.linkrouter"
    static let preferences = UserDefaults(suiteName: helperID)!
    var enabled = false
    var partial = false
    var busy = false
    var error = ""
    var browser = "your browser"
    private let schemes = ["http", "https"]
    private var helper: URL { Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/PR Viewer Link Router.app") }
    private func current(_ scheme: String) -> URL? { NSWorkspace.shared.urlForApplication(toOpen: URL(string: scheme + "://example.com")!) }
    private func isRouter(_ url: URL?) -> Bool { url.flatMap { Bundle(url: $0)?.bundleIdentifier } == Self.helperID }
    func update() {
        let count = schemes.filter { isRouter(current($0)) }.count
        enabled = count == schemes.count; partial = count == 1
        let fallback = Self.preferences.url(forKey: "fallback.https") ?? current("https")
        if let fallback, !isRouter(fallback) { browser = fallback.deletingPathExtension().lastPathComponent }
    }
    func setEnabled(_ value: Bool) async {
        guard !busy else { return }
        busy = true; error = ""; defer { busy = false; update() }
        var changed: [(String, URL)] = []
        do {
            if value {
                guard FileManager.default.fileExists(atPath: helper.path) else { throw GitHubFailure(message: "The link router is missing. Rebuild PR Viewer with build-app.sh.") }
                LSRegisterURL(helper as CFURL, true)
                for scheme in schemes {
                    if let previous = current(scheme), !isRouter(previous) {
                        Self.preferences.set(previous, forKey: "fallback." + scheme)
                    }
                    guard let fallback = Self.preferences.url(forKey: "fallback." + scheme), !isRouter(fallback),
                          Bundle(url: fallback)?.bundleIdentifier != Bundle.main.bundleIdentifier else {
                        throw GitHubFailure(message: "Choose a web browser as your macOS default first, then enable routing.")
                    }
                }
                for scheme in schemes where !isRouter(current(scheme)) {
                    let previous = current(scheme) ?? Self.preferences.url(forKey: "fallback." + scheme)!
                    try await NSWorkspace.shared.setDefaultApplication(at: helper, toOpenURLsWithScheme: scheme)
                    changed.append((scheme, previous))
                }
            } else {
                for scheme in schemes where isRouter(current(scheme)) {
                    guard let previous = Self.preferences.url(forKey: "fallback." + scheme), !isRouter(previous) else {
                        throw GitHubFailure(message: "Choose your preferred default web browser in macOS System Settings to disable routing.")
                    }
                    try await NSWorkspace.shared.setDefaultApplication(at: previous, toOpenURLsWithScheme: scheme)
                }
            }
        } catch {
            for (scheme, previous) in changed.reversed() { try? await NSWorkspace.shared.setDefaultApplication(at: previous, toOpenURLsWithScheme: scheme) }
            self.error = error.localizedDescription
            Diagnostics.shared.record("Link routing: " + error.localizedDescription)
        }
    }
}

struct LinkRoutingSettings: View {
    @State private var preferences = LinkRoutingPreferences()
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Link routing").font(AppTheme.font(21, weight: .semibold))
            Text("Open PR links for repositories you have opened in PR Viewer. Other links open in \(preferences.browser).")
                .foregroundStyle(AppTheme.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Text(preferences.enabled ? "Routing enabled" : preferences.partial ? "Routing partially enabled" : "Routing disabled")
                Spacer()
                if preferences.busy { ProgressView().controlSize(.small) }
                Button(preferences.enabled || preferences.partial ? "Disable routing" : "Enable routing") {
                    Task { await preferences.setEnabled(!(preferences.enabled || preferences.partial)) }
                }.buttonStyle(AppButtonStyle(primary: !preferences.enabled)).disabled(preferences.busy)
            }
            Text("Repositories: " + (PRLinkScope.repositories.isEmpty ? "None yet" : PRLinkScope.repositories.joined(separator: ", ")))
                .font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary).textSelection(.enabled)
            if !preferences.error.isEmpty { Text(preferences.error).foregroundStyle(.red).textSelection(.enabled) }
            Text("macOS may ask to change your default browser to PR Viewer Link Router. Disabling restores the previous browser. Apps with their own browser setting must use the system default.")
                .font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary).fixedSize(horizontal: false, vertical: true)
        }.padding(24).frame(width: 460).appAppearance().task { preferences.update() }
    }
}

// Explicit “GitHub”/external links inside PR Viewer should stay browser actions.
@MainActor enum BrowserLinks {
    static func open(_ url: URL) -> OpenURLAction.Result {
        guard let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme) else { return .systemAction }
        let current = NSWorkspace.shared.urlForApplication(toOpen: url)
        let browser = current.flatMap { Bundle(url: $0)?.bundleIdentifier } == LinkRoutingPreferences.helperID
            ? LinkRoutingPreferences.preferences.url(forKey: "fallback." + scheme) : current
        guard let browser, let identifier = Bundle(url: browser)?.bundleIdentifier,
              ![LinkRoutingPreferences.helperID, Bundle.main.bundleIdentifier ?? ""].contains(identifier) else {
            let alert = NSAlert(); alert.messageText = "Choose a browser"; alert.informativeText = "Disable link routing or choose your browser in macOS System Settings."; alert.runModal()
            return .discarded
        }
        // Firefox also honors this marker, so its extension cannot capture this action.
        let address = PRLink.browserURL(url)
        Task {
            do { _ = try await NSWorkspace.shared.open([address], withApplicationAt: browser, configuration: NSWorkspace.OpenConfiguration()) }
            catch {
                Diagnostics.shared.record("Open in browser: " + error.localizedDescription)
                let alert = NSAlert(); alert.messageText = "Couldn’t open browser"; alert.informativeText = error.localizedDescription; alert.runModal()
            }
        }
        return .handled
    }
}
