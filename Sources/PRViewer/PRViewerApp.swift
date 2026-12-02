import SwiftUI

#if !VERIFY
@MainActor final class PRViewerApplicationDelegate: NSObject, NSApplicationDelegate {
    func applicationWillTerminate(_ notification: Notification) { LocalReviewSession.clearAll() }
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        if let url = Bundle.main.url(forResource: "PRViewer", withExtension: "icns"), let icon = NSImage(contentsOf: url) {
            NSApplication.shared.applicationIconImage = icon
        }
    }
}
@main struct PRViewerApp: App {
    @NSApplicationDelegateAdaptor(PRViewerApplicationDelegate.self) private var applicationDelegate
    @AppStorage("appAppearance") private var appearance = "dark"
    @State private var syntaxThemeRevision = 0
    @StateObject private var appUpdater = AppUpdater()
    private func applyAppearance() {
        NSApp.appearance = appearance == "system" ? nil : NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
        for window in NSApp.windows { window.backgroundColor = NSColor(AppTheme.surface) }
    }
    init() { LocalReviewSession.clearAll(); Diagnostics.shared.startSession() }
    var body: some Scene {
        WindowGroup(Bundle.main.bundleIdentifier == "local.prviewer.preview" ? "PR Viewer Preview" : "PR Viewer") { ReviewWorkspace().font(AppTheme.font(13)).foregroundStyle(AppTheme.text).tint(AppTheme.secondary).buttonStyle(AppButtonStyle()).textFieldStyle(AppTextFieldStyle()).frame(minWidth: 1100, minHeight: 650).background(AppTheme.surface)
            .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
            .onOpenURL { IncomingPRLink.shared.receive($0) }
            .environment(\.openURL, OpenURLAction { BrowserLinks.open($0) })
            .environment(\.syntaxThemeRevision, syntaxThemeRevision)
            .onReceive(NotificationCenter.default.publisher(for: .editorSyntaxThemeChanged)) { _ in syntaxThemeRevision = EditorSyntaxTheme.revision }
            .task { applyAppearance() }
            .onChange(of: appearance) { _, _ in applyAppearance() } }
            .handlesExternalEvents(matching: ["*"])
            .windowStyle(.hiddenTitleBar)
            .defaultSize(width: 1440, height: 900)
            .commands {
                CommandGroup(after: .appInfo) {
                    Button("Browser Extensions…") { BrowserExtensionSetup.show() }
                        .disabled(Bundle.main.bundleIdentifier == "local.prviewer.preview")
                    Button("Check for Updates…") { appUpdater.checkForUpdates() }
                        .disabled(!appUpdater.canCheckForUpdates)
                }
                ReviewMenuCommands()
                CommandMenu("Appearance") {
                    Button("Diff syntax highlighting…") { EditorSyntaxTheme.show() }
                    Divider()
                    ForEach(["light", "dark", "system"], id: \.self) { mode in
                        Toggle(mode.capitalized, isOn: Binding(get: { appearance == mode }, set: { selected in if selected { appearance = mode } }))
                    }
                }
            }
        Settings { LinkRoutingSettings() }
    }
}
#endif
