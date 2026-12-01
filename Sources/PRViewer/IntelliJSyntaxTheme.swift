import Foundation

/// Read editor schemes as data; never load or execute JetBrains plugins.
enum IntelliJSyntaxTheme {
    struct Scheme {
        let name: String
        let parent: String?
        let colors: [String: String]
        let attributes: [String: [String: String]]
        let aliases: [String: String]
    }
    static func document(_ data: Data) throws -> XMLDocument {
        // Reject DTDs altogether, including local external entities.
        guard !String(decoding: data, as: UTF8.self).uppercased().contains("<!DOCTYPE") else { throw EditorThemeImport.Failure(message: "Color scheme XML must not contain a document type.") }
        return try XMLDocument(data: data, options: [.nodeLoadExternalEntitiesNever])
    }
    static func scheme(_ data: Data) throws -> Scheme? {
        guard let root = try document(data).rootElement(), root.name == "scheme", let name = root.attribute(forName: "name")?.stringValue else { return nil }
        func options(_ node: XMLNode) -> [String: String] {
            var result: [String: String] = [:]
            for case let item as XMLElement in (try? node.nodes(forXPath: "./option")) ?? [] {
                if let key = item.attribute(forName: "name")?.stringValue, let value = item.attribute(forName: "value")?.stringValue { result[key] = value }
            }
            return result
        }
        var attributes: [String: [String: String]] = [:], aliases: [String: String] = [:]
        for case let item as XMLElement in (try? root.nodes(forXPath: "./attributes/option")) ?? [] {
            guard let key = item.attribute(forName: "name")?.stringValue else { continue }
            if let base = item.attribute(forName: "baseAttributes")?.stringValue { aliases[key] = base }
            if let value = (try? item.nodes(forXPath: "./value"))?.first { attributes[key] = options(value) }
        }
        let colors = (try? root.nodes(forXPath: "./colors"))?.first.map(options) ?? [:]
        return Scheme(name: name, parent: root.attribute(forName: "parent_scheme")?.stringValue, colors: colors, attributes: attributes, aliases: aliases)
    }
    static func normalized(_ name: String) -> String { name.hasPrefix("_@user_") ? String(name.dropFirst(7)) : name }
    static func descendants(_ root: URL) -> [URL] {
        (FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])?.allObjects as? [URL] ?? []).sorted { $0.path < $1.path }
    }
    // Read just the ZIP central directory. JARs stay closed except when extracting
    // small color-scheme resources; no Java runtime or third-party ZIP library needed.
    static func entries(_ archive: URL) -> [String] {
        guard let data = try? Data(contentsOf: archive, options: .mappedIfSafe), data.count >= 22 else { return [] }
        func u16(_ p: Int) -> Int { Int(data[p]) | Int(data[p + 1]) << 8 }
        func u32(_ p: Int) -> Int { u16(p) | u16(p + 2) << 16 }
        for end in stride(from: data.count - 22, through: max(0, data.count - 65557), by: -1) where u32(end) == 0x06054b50 {
            guard end + 22 + u16(end + 20) == data.count else { continue }
            var position = u32(end + 16), result: [String] = []
            for _ in 0..<u16(end + 10) {
                guard position >= 0, position + 46 <= data.count, u32(position) == 0x02014b50 else { return [] }
                let count = u16(position + 28), next = position + 46 + count + u16(position + 30) + u16(position + 32)
                guard next <= data.count else { return [] }
                if let name = String(data: data.subdata(in: position + 46..<position + 46 + count), encoding: .utf8) { result.append(name) }
                position = next
            }
            return result
        }
        return []
    }
    static func extract(_ archive: URL, entry: String) -> Data? {
        guard !entry.hasPrefix("-"), !entry.contains("*"), !entry.contains("?"), !entry.contains("[") else { return nil }
        let process = Process(), pipe = Pipe()
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip"); process.arguments = ["-p", archive.path, entry]
        process.standardOutput = pipe; process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        // Scheme files are small; cap decompressed output rather than trusting ZIP sizes.
        var output = Data()
        while true {
            let chunk = pipe.fileHandleForReading.readData(ofLength: 65536)
            if chunk.isEmpty { break }
            output.append(chunk)
            if output.count > 4 * 1024 * 1024 { process.terminate(); pipe.fileHandleForReading.closeFile(); finished.wait(); return nil }
        }
        finished.wait()
        return process.terminationStatus == 0 ? output : nil
    }
    static func load(home: URL, applicationRoots: [URL]? = nil) throws -> (name: String, style: [String: Any]) {
        let fm = FileManager.default
        let jetbrains = home.appendingPathComponent("Library/Application Support/JetBrains")
        let modern = (try? fm.contentsOfDirectory(at: jetbrains, includingPropertiesForKeys: nil)) ?? []
        let legacy = (try? fm.contentsOfDirectory(at: home.appendingPathComponent("Library/Preferences"), includingPropertiesForKeys: nil)) ?? []
        let configs = (modern + legacy).filter { $0.lastPathComponent.hasPrefix("IntelliJIdea") || $0.lastPathComponent.hasPrefix("IdeaIC") }
        let settings = configs.map { $0.appendingPathComponent("options/colors.scheme.xml") }.filter { fm.fileExists(atPath: $0.path) }.sorted {
            let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return a == b ? $0.path > $1.path : a > b
        }
        guard let settings = settings.first else { throw EditorThemeImport.Failure(message: "No IntelliJ IDEA color-scheme settings found. Choose a scheme in Settings → Editor → Color Scheme, apply it, and import again.") }
        let doc = try document(Data(contentsOf: settings))
        guard let selected = (try doc.nodes(forXPath: "//component[@name='EditorColorsManagerImpl']/global_color_scheme/@name")).first?.stringValue, !selected.isEmpty else { throw EditorThemeImport.Failure(message: "IntelliJ IDEA has no saved active color scheme. Apply a scheme in Editor → Color Scheme first.") }
        let config = settings.deletingLastPathComponent().deletingLastPathComponent()
        var schemes: [String: Scheme] = [:]
        func add(_ data: Data, replace: Bool) {
            guard let doc = try? document(data) else { return }
            let nodes = doc.rootElement()?.name == "scheme" ? [doc.rootElement()!] : ((try? doc.nodes(forXPath: "/*/scheme")) ?? []).compactMap { $0 as? XMLElement }
            for node in nodes {
                if let value = try? scheme(Data(node.xmlString.utf8)), replace || schemes[value.name] == nil { schemes[value.name] = value }
            }
        }
        let applications = applicationRoots ?? [URL(fileURLWithPath: "/Applications"), home.appendingPathComponent("Applications")].flatMap { root in
            ((try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "app" && $0.lastPathComponent.localizedCaseInsensitiveContains("IntelliJ") }
        }
        let roots = applications.map { $0.appendingPathComponent("Contents") } + [config.appendingPathComponent("plugins")]
        for root in roots {
            for file in descendants(root) {
                let ext = file.pathExtension.lowercased()
                if ["xml", "icls"].contains(ext), let data = try? Data(contentsOf: file), data.count < 4 * 1024 * 1024 { add(data, replace: false) }
                if ext == "jar" {
                    let names = entries(file)
                    var candidates = Set(names.filter { name in
                        let lower = name.lowercased()
                        return lower.hasSuffix(".icls") || (lower.hasSuffix(".xml") && (lower.contains("colorschemes/") || lower.contains("themes/") || lower == "defaultcolorschemesmanager.xml" || URL(fileURLWithPath: lower).deletingPathExtension().lastPathComponent == normalized(selected).lowercased()))
                    })
                    for name in names where name.hasSuffix(".theme.json") {
                        if let data = extract(file, entry: name), let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let path = json["editorScheme"] as? String {
                            let path = path.hasPrefix("/") ? String(path.dropFirst()) : path
                            if names.contains(path) { candidates.insert(path) }
                        }
                    }
                    for name in candidates.sorted() { if let data = extract(file, entry: name) { add(data, replace: false) } }
                }
            }
        }
        // User copies override bundled schemes, including _@user_ variants.
        for file in descendants(config.appendingPathComponent("colors")) where ["xml", "icls"].contains(file.pathExtension.lowercased()) {
            if let data = try? Data(contentsOf: file) { add(data, replace: true) }
        }
        // IDEA's Default scheme leaves these implicit in its XML.
        if let base = schemes["Default"] {
            var attributes = base.attributes
            attributes["TEXT"] = ["FOREGROUND": "000000", "BACKGROUND": "FFFFFF"].merging(attributes["TEXT"] ?? [:]) { _, new in new }
            schemes["Default"] = Scheme(name: base.name, parent: base.parent, colors: base.colors, attributes: attributes, aliases: base.aliases)
        }
        if schemes[selected] == nil, selected.hasPrefix("_@user_"), let base = schemes[normalized(selected)] { schemes[selected] = base }
        guard schemes[selected] != nil else { throw EditorThemeImport.Failure(message: "Couldn’t locate IntelliJ IDEA’s \(normalized(selected)) editor scheme. Keep its theme plugin installed, or export the scheme as .icls into \(config.appendingPathComponent("colors").path).") }
        var visited: Set<String> = []
        func resolved(_ name: String) throws -> Scheme {
            guard !visited.contains(name), visited.count < 20 else { throw EditorThemeImport.Failure(message: "Circular IntelliJ color-scheme inheritance.") }
            guard let value = schemes[name] else { throw EditorThemeImport.Failure(message: "Missing IntelliJ parent scheme: \(name). Install the matching IntelliJ IDEA app or theme plugin, then retry.") }
            visited.insert(name)
            guard let parent = value.parent, !parent.isEmpty else { return value }
            let base = try resolved(parent)
            var attributes = base.attributes
            for key in value.aliases.keys { attributes.removeValue(forKey: key) }
            attributes.merge(value.attributes) { old, new in old.merging(new) { _, new in new } }
            return Scheme(name: value.name, parent: nil, colors: base.colors.merging(value.colors) { _, new in new }, attributes: attributes, aliases: base.aliases.merging(value.aliases) { _, new in new })
        }
        let value = try resolved(selected)
        func attribute(_ key: String, seen: Set<String> = []) -> [String: String] {
            guard !seen.contains(key) else { return [:] }
            let inherited = value.aliases[key].map { attribute($0, seen: seen.union([key])) } ?? [:]
            return inherited.merging(value.attributes[key] ?? [:]) { _, new in new }
        }
        func hex(_ text: String?) -> String? {
            guard let text else { return nil }; let clean = text.hasPrefix("#") ? String(text.dropFirst()) : text
            guard clean.range(of: "^[0-9a-fA-F]{1,6}$", options: .regularExpression) != nil else { return nil }
            return "#" + String(repeating: "0", count: 6 - clean.count) + clean
        }
        let text = attribute("TEXT")
        guard let foreground = hex(text["FOREGROUND"]), let background = hex(text["BACKGROUND"]) else { throw EditorThemeImport.Failure(message: "The IntelliJ editor scheme is missing its text colors. Ensure its parent scheme is available in the installed IDE.") }
        var syntax: [String: [String: Any]] = [:]
        for (token, keys) in ["comment": ["DEFAULT_LINE_COMMENT", "DEFAULT_BLOCK_COMMENT", "LINE_COMMENT"], "string": ["DEFAULT_STRING", "STRING"], "keyword": ["DEFAULT_KEYWORD", "JAVA_KEYWORD", "KEYWORD"], "number": ["DEFAULT_NUMBER", "NUMBER"], "boolean": ["DEFAULT_KEYWORD", "JAVA_KEYWORD"], "type": ["DEFAULT_CLASS_NAME", "CLASS_NAME"], "function": ["DEFAULT_FUNCTION_DECLARATION", "DEFAULT_FUNCTION_CALL", "METHOD_DECLARATION"], "string.special.symbol": ["DEFAULT_CONSTANT", "STATIC_FINAL_FIELD"]] {
            for key in keys {
                let attributes = attribute(key)
                if let color = hex(attributes["FOREGROUND"]) { syntax[token] = ["color": color, "font_style": (Int(attributes["FONT_TYPE"] ?? "0") ?? 0) & 2 != 0 ? "italic" : "normal"]; break }
            }
        }
        return (normalized(selected), ["editor.background": background, "editor.foreground": foreground, "editor.line_number": hex(value.colors["LINE_NUMBERS_COLOR"]) ?? foreground, "syntax": syntax])
    }
}
