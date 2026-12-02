import SwiftUI
import AppKit
import CryptoKit

enum BrowserExtensionInstaller {
    enum Browser: String, CaseIterable, Identifiable {
        case firefox, chrome
        var id: String { rawValue }
        var title: String { self == .firefox ? "Firefox" : "Chrome" }
        var bundleID: String { self == .firefox ? "org.mozilla.firefox" : "com.google.Chrome" }
        var registrationFolder: String { self == .firefox ? "Mozilla" : "Google/Chrome" }
    }
    static let runtimeFiles = ["manifest.json", "policy.js", "background.js", "content.js", "popup.html", "popup.js"]
    static func chromeID(manifest: Data) throws -> String {
        guard let object = try JSONSerialization.jsonObject(with: manifest) as? [String: Any], let key = object["key"] as? String,
              let bytes = Data(base64Encoded: key), !bytes.isEmpty else { throw GitHubFailure(message: "The bundled Chrome extension is missing its stable identity. Rebuild PR Viewer.") }
        let alphabet = Array("abcdefghijklmnop")
        return SHA256.hash(data: bytes).prefix(16).map { String(alphabet[Int($0 >> 4)]) + String(alphabet[Int($0 & 15)]) }.joined()
    }
    static func registration(_ browser: Browser, home: URL) -> URL {
        home.appendingPathComponent("Library/Application Support/\(browser.registrationFolder)/NativeMessagingHosts/local.prviewer.json")
    }
    static func prepare(_ browser: Browser, app: URL = Bundle.main.bundleURL, resources: URL? = Bundle.main.resourceURL?.appendingPathComponent("BrowserExtensions"), home: URL = FileManager.default.homeDirectoryForCurrentUser) throws -> URL {
        let app = app.resolvingSymlinksInPath()
        let host = app.appendingPathComponent("Contents/Helpers/PR Viewer Firefox Host")
        guard app.pathExtension == "app", FileManager.default.isExecutableFile(atPath: host.path) else { throw GitHubFailure(message: "The browser bridge is missing. Install the packaged PR Viewer app first.") }
        guard let resources else { throw GitHubFailure(message: "Browser extension files are missing. Rebuild or reinstall PR Viewer.") }
        let source = resources.appendingPathComponent(browser.title)
        var payloads: [String: Data] = [:]
        let names = browser == .chrome ? runtimeFiles : ["PR-Viewer-Firefox-0.1.1.xpi"]
        for name in names { payloads[name] = try Data(contentsOf: source.appendingPathComponent(name)) }
        var manifest: [String: Any] = ["name": "local.prviewer", "description": "Open eligible PRs in PR Viewer", "type": "stdio", "path": host.path]
        if browser == .chrome { manifest["allowed_origins"] = ["chrome-extension://\(try chromeID(manifest: payloads["manifest.json"]!))/"] }
        else { manifest["allowed_extensions"] = ["prviewer@local.reviewdesk"] }
        let folder = home.appendingPathComponent("Library/Application Support/PR Viewer/Browser Extensions/\(browser.title)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, data) in payloads { try data.write(to: folder.appendingPathComponent(name), options: .atomic) }
        let registration = registration(browser, home: home)
        try FileManager.default.createDirectory(at: registration.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys]).write(to: registration, options: .atomic)
        return browser == .chrome ? folder : folder.appendingPathComponent(names[0])
    }
    static func bridgeReady(_ browser: Browser, app: URL = Bundle.main.bundleURL, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        guard let data = try? Data(contentsOf: registration(browser, home: home)), let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
        return json["path"] as? String == app.resolvingSymlinksInPath().appendingPathComponent("Contents/Helpers/PR Viewer Firefox Host").path
    }
    static func removeBridge(_ browser: Browser) throws {
        guard bridgeReady(browser) else { throw GitHubFailure(message: "This bridge belongs to another app location. Set up this copy first.") }
        try FileManager.default.removeItem(at: registration(browser, home: FileManager.default.homeDirectoryForCurrentUser))
    }
}

@MainActor enum BrowserExtensionSetup {
    static func show() {
        if let window, window.isVisible { window.makeKeyAndOrderFront(nil); return }
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 590, height: 450), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.title = "Browser extensions"; panel.isReleasedWhenClosed = false
        panel.contentView = NSHostingView(rootView: BrowserExtensionSetupView())
        panel.center(); panel.makeKeyAndOrderFront(nil); window = panel
    }
    static func close() { window?.close() }
    private static var window: NSPanel?
}

struct BrowserExtensionSetupView: View {
    @State private var browser: BrowserExtensionInstaller.Browser = .firefox
    @State private var busy = false
    @State private var prepared: URL?
    @State private var failure = ""
    @State private var message = ""
    var browserApp: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: browser.bundleID) }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Open PR links in PR Viewer").font(AppTheme.font(21, weight: .semibold))
            Text("Your default browser stays unchanged. Only repositories opened in PR Viewer are routed.").font(.callout).foregroundStyle(AppTheme.secondary)
            AppSegments(title: "Browser", selection: $browser, options: BrowserExtensionInstaller.Browser.allCases.map { ($0.title, $0) })
                .frame(width: 260).disabled(busy)
            TimelineView(.periodic(from: .now, by: 2)) { _ in
                let _ = PRLinkScope.preferences.synchronize()
                let ready = BrowserExtensionInstaller.bridgeReady(browser)
                let contact = PRLinkScope.preferences.dictionary(forKey: "browserBridge." + browser.rawValue)
                let registration = BrowserExtensionInstaller.registration(browser, home: FileManager.default.homeDirectoryForCurrentUser)
                let attributes = try? FileManager.default.attributesOfItem(atPath: registration.path)
                let registered = (attributes?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? .greatestFiniteMagnitude
                let verified = ready && contact?["app"] as? String == Bundle.main.bundleURL.resolvingSymlinksInPath().path && (contact?["seen"] as? Double ?? 0) >= registered
                Label(verified ? "Connection verified" : ready ? "Local bridge ready • browser approval required" : "Not set up", systemImage: verified ? "checkmark.circle.fill" : "circle")
                    .font(.callout).foregroundStyle(verified ? AppTheme.success : AppTheme.secondary)
            }
            if browser == .firefox {
                Text("Click Install in Firefox, then approve Firefox’s extension prompt. The signed extension and local bridge are included—no downloads or Terminal commands.").fixedSize(horizontal: false, vertical: true)
                Text("If Firefox opens its add-ons page instead, drag the revealed XPI file onto it. A PR link verifies the connection after installation.").font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("1. Click Set up Chrome below.")
                    Text("2. In Chrome, turn on Developer mode → Load unpacked.")
                    Text("3. Press ⇧⌘G, paste the copied folder path, and select the folder.")
                }.font(.callout)
                Text("Chrome requires these approval steps until a Web Store version is available. The bridge and extension ID are configured automatically. Remove any older manually installed PR Viewer extension to avoid duplicates.").font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary)
            }
            if browserApp == nil { Text("Install \(browser.title) first, then reopen this window.").foregroundStyle(AppTheme.secondary) }
            if !message.isEmpty { Text(message).font(.callout).foregroundStyle(AppTheme.success) }
            if !failure.isEmpty { Text(failure).foregroundStyle(.red).textSelection(.enabled) }
            HStack {
                Button("Done") { BrowserExtensionSetup.close() }.keyboardShortcut(.cancelAction)
                if BrowserExtensionInstaller.bridgeReady(browser) {
                    Button("Disable bridge") {
                        do { try BrowserExtensionInstaller.removeBridge(browser); message = "Bridge disabled. You can also remove the extension in your browser." }
                        catch { failure = error.localizedDescription }
                    }.disabled(busy)
                }
                Spacer()
                if let prepared {
                    Button(browser == .chrome ? "Copy folder path" : "Show extension") {
                        if browser == .chrome { copyPath(prepared); message = "Folder path copied." }
                        else { NSWorkspace.shared.activateFileViewerSelecting([prepared]) }
                    }
                }
                if busy { ProgressView().controlSize(.small) }
                Button(browser == .firefox ? "Install in Firefox…" : "Set up Chrome…") { install() }
                    .buttonStyle(AppButtonStyle(primary: true)).disabled(busy || browserApp == nil)
            }
        }.padding(24).frame(width: 590).foregroundStyle(AppTheme.text).background(AppTheme.surface).buttonStyle(AppButtonStyle()).tint(AppTheme.secondary)
        .onChange(of: browser) { _, _ in prepared = nil; failure = ""; message = "" }
    }
    private func copyPath(_ url: URL) {
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(url.path, forType: .string)
    }
    private func install() {
        guard let browserApp else { return }
        let selected = browser
        busy = true; failure = ""; message = ""
        Task { @MainActor in
            defer { busy = false }
            do {
                let file = try await Task.detached { try BrowserExtensionInstaller.prepare(selected) }.value
                prepared = file
                if selected == .chrome {
                    copyPath(file)
                    _ = try await NSWorkspace.shared.open([URL(string: "chrome://extensions")!], withApplicationAt: browserApp, configuration: NSWorkspace.OpenConfiguration())
                    message = "Ready in Chrome. Folder path copied—approve the steps above."
                } else {
                    _ = try await NSWorkspace.shared.open([file], withApplicationAt: browserApp, configuration: NSWorkspace.OpenConfiguration())
                    message = "Approve installation in Firefox. If needed, drag the XPI onto Firefox’s add-ons page."
                }
            } catch { failure = error.localizedDescription; Diagnostics.shared.record("Browser extension setup: " + error.localizedDescription) }
        }
    }
}
