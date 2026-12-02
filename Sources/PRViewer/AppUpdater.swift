import SwiftUI
import AppKit

@MainActor enum AppUpdateSafety {
    static weak var store: ReviewStore?
    static var editorOpen = false
    static func hasDrafts(defaults: UserDefaults = .standard) -> Bool {
        if let data = defaults.data(forKey: "localComments.v2") {
            guard let comments = try? JSONDecoder().decode([ReviewComment].self, from: data) else { return true }
            if comments.contains(where: { !$0.posted }) { return true }
        }
        return defaults.dictionaryRepresentation().contains { key, value in
            key.hasPrefix("reviewSummary.") && !(value as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }
    static var busy: Bool { editorOpen || store?.posting == true || store?.busy == true || (store?.replyEditorCount ?? 0) > 0 }
    static func allowRestart() -> Bool {
        if busy {
            let alert = NSAlert(); alert.messageText = "Finish your current task first"
            alert.informativeText = "Close the comment or review editor and wait for ongoing work to finish, then try the update again."
            alert.addButton(withTitle: "OK"); alert.runModal(); return false
        }
        guard hasDrafts() else { return true }
        let alert = NSAlert(); alert.messageText = "Unfinished review drafts"
        alert.informativeText = "Updating restarts PR Viewer. Your session-only drafts and reviewed-file progress will be cleared. Cancel to finish your reviews first."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Discard drafts and update")
        return alert.runModal() == .alertSecondButtonReturn
    }
}

#if canImport(Sparkle) && !VERIFY
import Sparkle
import Combine

@MainActor final class AppUpdater: NSObject, ObservableObject, SPUUpdaterDelegate {
    @Published var canCheckForUpdates = false
    private var controller: SPUStandardUpdaterController!
    override init() {
        super.init()
        // Command-line/Xcode runs aren't installable app bundles.
        guard Bundle.main.bundleURL.pathExtension == "app", Bundle.main.bundleIdentifier != "local.prviewer.preview" else { return }
        controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil)
        // App policy: check at every launch, then let Sparkle manage the four-hour
        // schedule, overlapping checks, and sleep/wake behavior. Installation stays manual.
        controller.updater.automaticallyChecksForUpdates = true
        controller.updater.updateCheckInterval = 4 * 60 * 60
        controller.updater.publisher(for: \.canCheckForUpdates).assign(to: &$canCheckForUpdates)
        controller.startUpdater()
        if controller.updater.canCheckForUpdates { controller.updater.checkForUpdatesInBackground() }
    }
    func checkForUpdates() { controller?.checkForUpdates(nil) }
    func updaterShouldRelaunchApplication(_ updater: SPUUpdater) -> Bool { AppUpdateSafety.allowRestart() }
    func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
        let code = (error as NSError).code
        // No-update and user cancellation are normal outcomes, not application errors.
        Diagnostics.shared.record("Update check: " + error.localizedDescription, level: [1001, 4007, 4008].contains(code) ? "INFO" : "ERROR")
    }
}
#endif
