import SwiftUI
import AppKit

// Import snapshots, never execute editor extensions or read workspace settings.
enum EditorThemeImport {
    struct Failure: LocalizedError { let message: String; var errorDescription: String? { message } }
    static func json(_ url: URL) throws -> [String: Any] {
        guard let root = try JSONSerialization.jsonObject(with: Data(contentsOf: url), options: [.json5Allowed]) as? [String: Any] else { throw Failure(message: "Invalid theme file: \(url.lastPathComponent)") }
        return root
    }
    static func files(_ roots: [URL], named: String? = nil) -> [URL] {
        roots.flatMap { root in
            (FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])?.allObjects as? [URL] ?? []).filter { named == nil ? $0.pathExtension == "json" : $0.lastPathComponent == named }
        }.sorted { $0.path < $1.path }
    }
    static func load(_ editor: String, dark: Bool, home: URL = FileManager.default.homeDirectoryForCurrentUser) throws -> Data {
        var style: [String: Any] = [:], name = ""
        if editor == "Zed" {
            let config = home.appendingPathComponent(".config/zed")
            let settings = try json(config.appendingPathComponent("settings.json"))
            if let selected = settings["theme"] as? String { name = selected }
            else if let selected = settings["theme"] as? [String: String] {
                let mode = selected["mode"] == "system" ? (dark ? "dark" : "light") : selected["mode"] ?? (dark ? "dark" : "light")
                name = selected[mode] ?? ""
            }
            guard !name.isEmpty else { throw Failure(message: "Zed has no explicit theme configured. Select a theme in Zed first.") }
            let roots = [config.appendingPathComponent("themes"), home.appendingPathComponent("Library/Application Support/Zed/extensions/installed"), URL(fileURLWithPath: "/Applications/Zed.app/Contents/Resources")]
            for file in files(roots) {
                guard let themes = (try? json(file))?["themes"] as? [[String: Any]], let theme = themes.first(where: { $0["name"] as? String == name }), let value = theme["style"] as? [String: Any] else { continue }
                style = value; break
            }
            guard !style.isEmpty else { throw Failure(message: "Couldn’t locate Zed’s \(name) theme locally. Built-in themes may not be exposed as JSON by this Zed version.") }
            if let overrides = settings["experimental.theme_overrides"] as? [String: Any] { style.merge(overrides) { _, new in new } }
        } else if editor == "VS Code" {
            let settings = try json(home.appendingPathComponent("Library/Application Support/Code/User/settings.json"))
            name = settings["workbench.colorTheme"] as? String ?? "Default Dark Modern"
            if settings["window.autoDetectColorScheme"] as? Bool == true { name = settings[dark ? "workbench.preferredDarkColorTheme" : "workbench.preferredLightColorTheme"] as? String ?? (dark ? "Default Dark Modern" : "Default Light Modern") }
            let roots = [home.appendingPathComponent(".vscode/extensions"), URL(fileURLWithPath: "/Applications/Visual Studio Code.app/Contents/Resources/app/extensions")]
            var themeURL: URL?
            for package in files(roots, named: "package.json").reversed() {
                guard let manifest = try? json(package), let contributions = manifest["contributes"] as? [String: Any], let themes = contributions["themes"] as? [[String: Any]], let theme = themes.first(where: { $0["id"] as? String == name || $0["label"] as? String == name }), let path = theme["path"] as? String else { continue }
                themeURL = package.deletingLastPathComponent().appendingPathComponent(path); break
            }
            guard let themeURL else { throw Failure(message: "Couldn’t find VS Code’s \(name) theme. Only the default local VS Code profile is currently supported.") }
            var theme = try vscodeTheme(themeURL, visited: [])
            var colors = theme["colors"] as? [String: Any] ?? [:]
            var rules = theme["tokenColors"] as? [[String: Any]] ?? []
            if let custom = settings["workbench.colorCustomizations"] as? [String: Any] {
                colors.merge(custom.filter { !$0.key.hasPrefix("[") }) { _, new in new }
                if let scoped = custom["[\(name)]"] as? [String: Any] { colors.merge(scoped) { _, new in new } }
            }
            if var custom = settings["editor.tokenColorCustomizations"] as? [String: Any] {
                if let scoped = custom["[\(name)]"] as? [String: Any] { custom.merge(scoped) { _, new in new } }
                rules += custom["textMateRules"] as? [[String: Any]] ?? []
                for (key, scope) in ["comments":"comment", "strings":"string", "keywords":"keyword", "numbers":"constant.numeric", "types":"entity.name.type", "functions":"entity.name.function"] {
                    if let color = custom[key] as? String { rules.append(["scope": scope, "settings": ["foreground": color]]) }
                }
            }
            theme["colors"] = colors
            style = ["editor.background": colors["editor.background"] ?? "#29333d", "editor.foreground": colors["editor.foreground"] ?? "#d4d4d4", "editor.line_number": colors["editorLineNumber.foreground"] ?? "#888888"]
            var syntax: [String: [String: Any]] = [:]
            let mapping = ["comment":"comment", "string":"string", "keyword":"keyword", "boolean":"constant.language", "number":"constant.numeric", "type":"entity.name.type", "function":"entity.name.function", "string.special.symbol":"constant.other.symbol"]
            for rule in rules {
                let scopes = (rule["scope"] as? [String]) ?? (rule["scope"] as? String)?.components(separatedBy: ",") ?? []
                guard let attributes = rule["settings"] as? [String: Any] else { continue }
                for (token, scope) in mapping where scopes.contains(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix(scope) }) {
                    var value = syntax[token] ?? [:]
                    if let foreground = attributes["foreground"] { value["color"] = foreground }
                    if let font = attributes["fontStyle"] as? String { value["font_style"] = font.contains("italic") ? "italic" : "normal" }
                    syntax[token] = value
                }
            }
            style["syntax"] = syntax
        } else if editor == "IntelliJ IDEA" {
            let imported = try IntelliJSyntaxTheme.load(home: home)
            name = imported.name; style = imported.style
        } else {
            let paths = (ProcessInfo.processInfo.environment["PATH"] ?? "").components(separatedBy: ":") + ["/opt/homebrew/bin", "/usr/local/bin"]
            guard let executable = paths.map({ URL(fileURLWithPath: $0).appendingPathComponent("nvim") }).first(where: { FileManager.default.isExecutableFile(atPath: $0.path) }) else { throw Failure(message: "Neovim wasn’t found on PATH or in Homebrew.") }
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            let output = folder.appendingPathComponent("theme.json")
            let lua = "vim.defer_fn(function() local r={name=vim.g.colors_name or 'default',groups={}}; for _,g in ipairs({'Normal','LineNr','Comment','String','Keyword','Boolean','Number','Type','Function','Constant'}) do r.groups[g]=vim.api.nvim_get_hl(0,{name=g,link=false}) end; vim.fn.writefile({vim.json.encode(r)},vim.env.PR_VIEWER_THEME_OUTPUT); vim.cmd('qa!') end,300)"
            let process = Process(); process.executableURL = executable
            process.arguments = ["--headless", "-i", "NONE", "-n", "-c", "lua " + lua]
            process.environment = ProcessInfo.processInfo.environment.merging(["PR_VIEWER_THEME_OUTPUT": output.path]) { _, new in new }
            process.currentDirectoryURL = folder; process.standardOutput = FileHandle.nullDevice; process.standardError = FileHandle.nullDevice
            try process.run()
            let deadline = Date().addingTimeInterval(8)
            while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
            if process.isRunning { process.terminate(); throw Failure(message: "Neovim theme detection timed out. Check that your config starts successfully in headless mode.") }
            guard process.terminationStatus == 0, FileManager.default.fileExists(atPath: output.path) else { throw Failure(message: "Neovim couldn’t export its theme. Check that your configuration loads in headless mode (Neovim 0.9+ required).") }
            let result = try json(output); name = result["name"] as? String ?? "Neovim"
            let groups = result["groups"] as? [String: [String: Any]] ?? [:]
            func hex(_ group: String, _ field: String) -> String? { (groups[group]?[field] as? NSNumber).map { String(format: "#%06x", $0.uint32Value) } }
            style = ["editor.background": hex("Normal", "bg") ?? (dark ? "#29333d" : "#ffffff"), "editor.foreground": hex("Normal", "fg") ?? (dark ? "#dddddd" : "#222222"), "editor.line_number": hex("LineNr", "fg") ?? "#888888"]
            var syntax: [String: [String: Any]] = [:]
            for (token, group) in ["comment":"Comment", "string":"String", "keyword":"Keyword", "boolean":"Boolean", "number":"Number", "type":"Type", "function":"Function", "string.special.symbol":"Constant"] {
                if let color = hex(group, "fg") { syntax[token] = ["color": color, "font_style": groups[group]?["italic"] as? Bool == true ? "italic" : "normal"] }
            }
            style["syntax"] = syntax
        }
        return try JSONSerialization.data(withJSONObject: ["name": "\(editor): \(name)", "style": style])
    }
    static func vscodeTheme(_ url: URL, visited: Set<URL>) throws -> [String: Any] {
        let url = url.standardizedFileURL
        guard !visited.contains(url), visited.count < 20 else { throw Failure(message: "Circular theme include.") }
        let current = try json(url)
        var result: [String: Any] = [:]
        if let include = current["include"] as? String { result = try vscodeTheme(url.deletingLastPathComponent().appendingPathComponent(include), visited: visited.union([url])) }
        var colors = result["colors"] as? [String: Any] ?? [:]; colors.merge(current["colors"] as? [String: Any] ?? [:]) { _, new in new }; result["colors"] = colors
        var tokens = current["tokenColors"] as? [[String: Any]] ?? []
        if let path = current["tokenColors"] as? String {
            let data = try Data(contentsOf: url.deletingLastPathComponent().appendingPathComponent(path))
            if let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] { tokens = plist["settings"] as? [[String: Any]] ?? [] }
        }
        result["tokenColors"] = (result["tokenColors"] as? [[String: Any]] ?? []) + tokens
        return result
    }
}

@MainActor enum EditorSyntaxTheme {
    static var revision = 0
    static var snapshot: [String: Any]? = UserDefaults.standard.data(forKey: "editorSyntaxTheme").flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    static var style: [String: Any]? { snapshot?["style"] as? [String: Any] }
    static func set(_ data: Data?) {
        UserDefaults.standard.set(data, forKey: "editorSyntaxTheme")
        snapshot = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        revision += 1; CodeGem.clearCache()
        NotificationCenter.default.post(name: .editorSyntaxThemeChanged, object: nil)
    }
    static func close() { window?.close() }
    static func show() {
        if let window, window.isVisible { window.makeKeyAndOrderFront(nil); return }
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 488, height: 340), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.title = "Diff syntax highlighting"; panel.isReleasedWhenClosed = false
        panel.contentView = NSHostingView(rootView: EditorSyntaxThemePicker())
        panel.center(); panel.makeKeyAndOrderFront(nil)
        window = panel
    }
    private static var window: NSPanel?
}
extension Notification.Name { static let editorSyntaxThemeChanged = Notification.Name("editorSyntaxThemeChanged") }
struct EditorSyntaxThemePicker: View {
    var embedded = false
    @State private var editor = "Zed"
    @State private var busy = false
    @State private var status = EditorSyntaxTheme.snapshot?["name"] as? String ?? "Code Gem (built-in)"
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Diff syntax highlighting").font(.headline)
            Text("Import your editor’s syntax colors for diffs and code blocks. This does not change the app’s light or dark appearance.").font(.callout).foregroundStyle(.secondary)
            Picker("Editor", selection: $editor) { ForEach(["Zed", "VS Code", "Neovim", "IntelliJ IDEA"], id: \.self) { Text($0) } }
            Text(editor == "Neovim" ? "Loads your Neovim configuration in a short-lived headless process to read its highlight colors." : "Reads syntax colors from your editor’s local settings and installed themes.").font(.callout).foregroundStyle(.secondary)
            Text(status).font(.callout).textSelection(.enabled)
            HStack {
                Button("Use Code Gem") { EditorSyntaxTheme.set(nil); status = "Code Gem (built-in)" }
                if !embedded { Button("Done") { EditorSyntaxTheme.close() }.keyboardShortcut(.cancelAction) }
                Spacer()
                if busy { ProgressView().controlSize(.small) }
                Button("Import syntax colors") {
                    busy = true; let selected = editor; let dark = CodeGem.isDark
                    Task {
                        do { let data = try await Task.detached { try EditorThemeImport.load(selected, dark: dark) }.value; EditorSyntaxTheme.set(data); status = EditorSyntaxTheme.snapshot?["name"] as? String ?? selected }
                        catch { status = error.localizedDescription }
                        busy = false
                    }
                }.disabled(busy)
            }
        }.padding(24).frame(width: 440).buttonStyle(AppButtonStyle()).tint(AppTheme.secondary).disabled(busy)
    }
}

private struct SyntaxThemeRevisionKey: EnvironmentKey { static let defaultValue = 0 }
extension EnvironmentValues {
    var syntaxThemeRevision: Int {
        get { self[SyntaxThemeRevisionKey.self] }
        set { self[SyntaxThemeRevisionKey.self] = newValue }
    }
}
