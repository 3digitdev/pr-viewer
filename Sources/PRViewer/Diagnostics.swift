import SwiftUI
import AppKit

/// Local, bounded diagnostic history. Never logs request bodies, headers, or tokens.
final class Diagnostics: @unchecked Sendable {
    static let shared = Diagnostics()
    private let lock = NSLock()
    private let url: URL
    private var lines: [String]
    private var terminationObserver: NSObjectProtocol?
    private init() {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(Bundle.main.bundleIdentifier == "local.prviewer.preview" ? "PR Viewer Preview/Diagnostics" : "PR Viewer/Diagnostics")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        url = directory.appendingPathComponent("events.log")
        lines = ((try? String(contentsOf: url, encoding: .utf8)) ?? "").components(separatedBy: "\n").filter { !$0.isEmpty }
    }
    func startSession() {
        let previous = UserDefaults.standard.bool(forKey: "diagnostics.sessionRunning")
        UserDefaults.standard.set(true, forKey: "diagnostics.sessionRunning")
        record(previous ? "Previous session ended unexpectedly (crash, force quit, or shutdown)." : "Application started", level: previous ? "WARNING" : "INFO")
        terminationObserver = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            UserDefaults.standard.set(false, forKey: "diagnostics.sessionRunning")
            Diagnostics.shared.record("Application closed normally", level: "INFO")
        }
    }
    static func redact(_ message: String) -> String {
        var value = message.replacingOccurrences(of: NSHomeDirectory(), with: "~")
        for pattern in [#"(?i)\b(?:gh[pousr]_[A-Za-z0-9_]+|github_pat_[A-Za-z0-9_]+)\b"#, #"(?i)(?:bearer|token)\s+[A-Za-z0-9._-]+"#, #"(?i)(?:access_token|client_secret|authorization)[=: ]+[^\s&,]+"#] {
            value = value.replacingOccurrences(of: pattern, with: "[REDACTED]", options: .regularExpression)
        }
        return value
    }
    func record(_ message: String, level: String = "ERROR") {
        #if VERIFY
        return
        #else
        let entry = "\(ISO8601DateFormatter().string(from: Date())) [\(level)] \(Self.redact(String(message.prefix(4000))))"
        lock.lock(); defer { lock.unlock() }
        if lines.last?.components(separatedBy: "] ").last == entry.components(separatedBy: "] ").last { return }
        lines.append(entry)
        lines = Array(lines.suffix(300))
        try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        #endif
    }
    func history() -> String { lock.lock(); defer { lock.unlock() }; return lines.joined(separator: "\n") }
    func errorCount() -> Int { lock.lock(); defer { lock.unlock() }; return lines.filter { $0.contains("[ERROR]") || $0.contains("[WARNING]") }.count }
    func crashReport() -> String? {
        let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/DiagnosticReports")
        guard let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey]) else { return nil }
        let report = files.filter { ($0.lastPathComponent.hasPrefix("PR Viewer") || $0.lastPathComponent.hasPrefix("ReviewDesk")) && ["ips", "crash"].contains($0.pathExtension) }
            .max { ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) < ((try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
        guard let report, let text = try? String(contentsOf: report, encoding: .utf8) else { return nil }
        return Self.redact("\(report.lastPathComponent)\n" + String(text.prefix(150_000)))
    }
    func report(includeCrash: Bool) -> String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "development"
        return "PR Viewer \(version)\nmacOS \(ProcessInfo.processInfo.operatingSystemVersionString)\nArchitecture: \(ProcessInfo.processInfo.machineArchitecture)\n\n" + history() + (includeCrash ? "\n\nLatest macOS crash report\n" + (crashReport() ?? "No crash report found.") : "")
    }
}
private extension ProcessInfo {
    var machineArchitecture: String {
        #if arch(arm64)
        return "arm64"
        #else
        return "x86_64"
        #endif
    }
}
struct DiagnosticStatusBar: View {
    let activity: String
    @State private var showing = false
    var body: some View {
        TimelineView(.periodic(from: .now, by: 2)) { _ in
            HStack {
                Text(activity.isEmpty ? "Ready" : activity).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 8)
                Button { showing = true } label: {
                    Label(Diagnostics.shared.errorCount() > 0 ? "Diagnostics (\(Diagnostics.shared.errorCount()))" : "Diagnostics", systemImage: "waveform.path.ecg")
                }.buttonStyle(.plain).help("View errors and copy a diagnostic report")
            }.font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary).padding(.horizontal, 12).padding(.vertical, 8)
        }.sheet(isPresented: $showing) { DiagnosticsPanel() }
    }
}
struct DiagnosticsPanel: View {
    @Environment(\.dismiss) private var dismiss
    @State private var includeCrash = false
    @State private var copied = false
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { Text("Diagnostics").font(AppTheme.font(21, weight: .semibold)); Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.cancelAction) }
            Text("Recent errors are saved on this Mac across restarts. Review the report before sharing; it may contain repository names and file paths.").font(AppTheme.metadataFont).foregroundStyle(AppTheme.secondary)
            Toggle("Include latest macOS crash report", isOn: $includeCrash).toggleStyle(.checkbox)
            TimelineView(.periodic(from: .now, by: 2)) { _ in
                ScrollView([.vertical, .horizontal]) {
                    Text(Diagnostics.shared.report(includeCrash: includeCrash)).font(.system(size: 11, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .topLeading).padding(12)
                }.background(AppTheme.subtle, in: RoundedRectangle(cornerRadius: 6))
            }
            HStack { Spacer(); Button(copied ? "Copied" : "Copy Report") {
                NSPasteboard.general.clearContents(); NSPasteboard.general.setString(Diagnostics.shared.report(includeCrash: includeCrash), forType: .string); copied = true
            }.buttonStyle(AppButtonStyle(primary: true)) }
        }.padding(24).frame(width: 760, height: 500).appAppearance()
    }
}
