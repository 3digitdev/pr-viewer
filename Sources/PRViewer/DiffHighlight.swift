import SwiftUI
import AppKit

@MainActor enum CodeGem {
    static var isDark: Bool { NSApp?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }
    static var style: [String: Any] { EditorSyntaxTheme.style ?? styles[isDark ? "code-gem-dark" : "code-gem"] ?? [:] }
    static let styles: [String: [String: Any]] = {
        #if VERIFY
        return [:]
        #else
        guard let url = AppResources.url("code-gem", extension: "json"),
              let data = try? Data(contentsOf: url), let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let themes = root["themes"] as? [[String: Any]] else { return [:] }
        return Dictionary(uniqueKeysWithValues: themes.compactMap { theme in
            guard let name = theme["name"] as? String, let style = theme["style"] as? [String: Any] else { return nil }
            return (name, style)
        })
        #endif
    }()
    nonisolated static func color(_ hex: String) -> NSColor {
        var value = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        if value.count == 3 || value.count == 4 { value = value.map { String(repeating: String($0), count: 2) }.joined() }
        let hasAlpha = value.count == 8
        let n = UInt32(value, radix: 16) ?? 0x1e1408
        let rgb = hasAlpha ? n >> 8 : n
        return NSColor(srgbRed: CGFloat((rgb >> 16) & 255)/255, green: CGFloat((rgb >> 8) & 255)/255, blue: CGFloat(rgb & 255)/255, alpha: hasAlpha ? CGFloat(n & 255)/255 : 1)
    }
    static var background: Color { Color(nsColor: color(EditorSyntaxTheme.style?["editor.background"] as? String ?? (isDark ? "#29333d" : (style["editor.background"] as? String ?? "#F6EFE2")))) }
    static var selection: Color { Color(nsColor: color(isDark ? "#537b9c" : "#a8c4e0")) }
    static var gutter: Color { Color(nsColor: color(style["editor.line_number"] as? String ?? "#9a8060")) }
    private struct CacheKey: Hashable {
        let revision: UUID
        let side: String
        let dark: Bool
        let theme: Int
    }
    private static var cache: [CacheKey: [Int: AttributedString]] = [:]
    static func clearCache() { cache.removeAll() }
    static func discardCache(for files: [ChangedFile]) {
        let revisions = Set(files.map(\.syntaxRevision))
        cache = cache.filter { !revisions.contains($0.key.revision) }
    }
    static func retainCache(for files: [ChangedFile]) {
        let revisions = Set(files.map(\.syntaxRevision))
        cache = cache.filter { revisions.contains($0.key.revision) }
    }
    private static var syntaxSnapshot: [String: [String: String]] {
        (style["syntax"] as? [String: [String: Any]] ?? [:]).mapValues { $0.compactMapValues { $0 as? String } }
    }
    static func warm(_ file: ChangedFile, side: String, priority: TaskPriority = .userInitiated) async {
        let key = CacheKey(revision: file.syntaxRevision, side: side, dark: isDark, theme: EditorSyntaxTheme.revision)
        guard cache[key] == nil, !Task.isCancelled else { return }
        let dark = isDark, foreground = style["editor.foreground"] as? String, syntax = syntaxSnapshot
        let task = Task.detached(priority: priority) { render(file, side: side, dark: dark, foreground: foreground, syntax: syntax) }
        let result = await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
        guard !Task.isCancelled, key.dark == isDark, key.theme == EditorSyntaxTheme.revision else { return }
        if cache.count > 1000 { cache.removeAll() }
        cache[key] = result
    }
    nonisolated private static func render(_ file: ChangedFile, side: String, dark: Bool, foreground: String?, syntax: [String: [String: String]]) -> [Int: AttributedString] {
        let lines = file.lines.filter { $0.kind != .header && (side == "LEFT" ? $0.old != nil : $0.new != nil) }
        let ext = (file.id as NSString).pathExtension.lowercased()
        let fullSource = side == "LEFT" ? file.oldSource : file.newSource
        let rawSource = lines.map(\.text).joined(separator: "\n")
        // A patch can begin inside an Elixir documentation heredoc. A standalone
        // first delimiter after prose closes that string rather than opening one.
        var prefix = ""
        if fullSource == nil, ["ex", "exs"].contains(ext), let delimiter = lines.firstIndex(where: { $0.text.contains("\"\"\"") }), delimiter > 0,
           lines[delimiter].text.trimmingCharacters(in: .whitespaces) == "\"\"\"",
           !lines.prefix(delimiter).contains(where: { $0.text.range(of: #"^\s*(?:def|@|alias|import|use|require|end\b)"#, options: .regularExpression) != nil }) {
            prefix = "\"\"\"\n"
        }
        let source = fullSource ?? (prefix + rawSource)
        let nsSource = source as NSString
        let text = NSMutableAttributedString(string: source, attributes: [.foregroundColor: color(foreground ?? (dark ? "#f0e0bc" : "#1e1408"))])
        let supported = ["ex", "exs", "swift", "js", "jsx", "ts", "tsx", "json", "py", "rb", "sh", "bash", "yml", "yaml", "css", "scss", "html", "heex", "sql", "go", "rs", "java", "c", "h", "cpp"]
        if supported.contains(ext) {
            let hashComment = ["ex", "exs", "py", "rb", "sh", "bash", "yml", "yaml"].contains(ext)
            let commentPattern = hashComment ? "#[^\\n]*" : (ext == "sql" ? "--[^\\n]*" : "//[^\\n]*|/\\*[\\s\\S]*?\\*/")
            let stringPattern = #"\"\"\"[\s\S]*?\"\"\"|'''[\s\S]*?'''|\"(?:\\.|[^\"\\])*\"|'(?:\\.|[^'\\])*'|`(?:\\.|[^`\\])*`"#
            let rules: [(String, String)] = [
                (stringPattern + "|" + commentPattern, "lexical"),
                (#"\b(?:defmodule|defp?|defmacro|defimpl|defstruct|defprotocol|do|end|fn|case|cond|with|when|unless|use|import|alias|require|quote|unquote|if|else|elif|then|for|while|return|func|let|var|class|struct|enum|protocol|extension|guard|switch|case|break|continue|throw|throws|try|catch|async|await|public|private|static|const|function|export|default|from|new|in|of|interface|type|match|impl|pub|mut|self|SELECT|FROM|WHERE|JOIN|AS|AND|OR|NOT|NULL)\b"#, "keyword"),
                (#"\b(?:true|false|nil|null|None|True|False)\b"#, "boolean"),
                (#"\b(?:0x[\da-fA-F]+|\d+(?:\.\d+)?)\b"#, "number"),
                (#"\b[A-Z][\w.]*"#, "type"),
                (#"\b[a-z_][\w!?]*(?=\s*\()"#, "function"),
                (#":[a-z_][\w!?]*"#, "string.special.symbol")
            ]
                let defaults = ["comment":"#1878c0", "string":"#0a7878", "keyword":"#c03818", "boolean":"#108848", "number":"#c87010", "type":"#5040c0", "function":"#0a9850", "string.special.symbol":"#B66F4E"]
            var resolvedColors = defaults.mapValues { color($0) }
            for token in defaults.keys {
                if let hex = syntax[token]?["color"] { resolvedColors[token] = color(hex) }
            }
            let italicFont = NSFont(descriptor: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular).fontDescriptor.withSymbolicTraits(.italic), size: 12) ?? NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
            text.beginEditing()
            // Earlier lexical categories own their spans, so keywords inside strings/comments stay untouched.
            var occupied = [Bool](repeating: false, count: text.length)
            for (pattern, category) in rules {
                if Task.isCancelled { return [:] }
                guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
                for match in regex.matches(in: source, range: NSRange(location: 0, length: text.length)) {
                    let indices = match.range.location..<NSMaxRange(match.range)
                    guard !indices.contains(where: { occupied[$0] }) else { continue }
                    for index in indices { occupied[index] = true }
                    let matched = nsSource.substring(with: match.range)
                    let token = category == "lexical" ? ((matched.hasPrefix("#") || matched.hasPrefix("//") || matched.hasPrefix("/*") || matched.hasPrefix("--")) ? "comment" : "string") : category
                    text.addAttribute(.foregroundColor, value: resolvedColors[token]!, range: match.range)
                    if syntax[token]?["font_style"] == "italic" {
                        text.addAttribute(.font, value: italicFont, range: match.range)
                    }
                }
            }
            text.endEditing()
        }
        var result: [Int: AttributedString] = [:], offset = (prefix as NSString).length
        var sourceRanges: [NSRange] = []
        if fullSource != nil {
            var position = 0
            for value in source.components(separatedBy: "\n") {
                let length = (value as NSString).length
                sourceRanges.append(NSRange(location: position, length: length))
                position += length + 1
            }
        }
        for line in lines {
            let length = (line.text as NSString).length
            if fullSource != nil {
                let number = (side == "LEFT" ? line.old : line.new) ?? 0
                if number > 0, number <= sourceRanges.count {
                    let range = sourceRanges[number - 1]
                    // Never display source from a mismatched revision in a diff row.
                    if nsSource.substring(with: range) == line.text {
                        result[line.id] = AttributedString(text.attributedSubstring(from: range))
                    }
                }
            } else {
                result[line.id] = AttributedString(text.attributedSubstring(from: NSRange(location: offset, length: length)))
                offset += length + 1
            }
        }
        return result
    }
    static func highlighted(_ file: ChangedFile, side: String) -> [Int: AttributedString] {
        let key = CacheKey(revision: file.syntaxRevision, side: side, dark: isDark, theme: EditorSyntaxTheme.revision)
        if let cached = cache[key] { return cached }
        let result = render(file, side: side, dark: isDark, foreground: style["editor.foreground"] as? String, syntax: syntaxSnapshot)
        if cache.count > 1000 { cache.removeAll() }
        cache[key] = result
        return result
    }
}
struct GutterFrames: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) { value.merge(nextValue(), uniquingKeysWith: { _, new in new }) }
}
struct LineRange: Equatable {
    let start: Int
    let end: Int
    static func selection(file: ChangedFile, from: Int, to: Int, side: String) -> Self? {
        guard let a = file.lines.firstIndex(where: { $0.id == from }), let b = file.lines.firstIndex(where: { $0.id == to }) else { return nil }
        let slice = file.lines[min(a,b)...max(a,b)]
        guard !slice.contains(where: { $0.kind == .header }) else { return nil }
        let numbers = slice.compactMap { side == "LEFT" ? $0.old : $0.new }
        guard let start = numbers.min(), let end = numbers.max() else { return nil }
        return Self(start: start, end: end)
    }
}
extension ReviewComment {
    var apiPayload: [String: Any] {
        var payload: [String: Any] = ["path": file, "line": line, "side": side, "body": body]
        if let startLine, startLine < line { payload["start_line"] = startLine; payload["start_side"] = side }
        return payload
    }
}

extension CodeGem {
    static func code(_ source: String, language: String) -> AttributedString {
        let aliases = ["elixir":"ex", "javascript":"js", "typescript":"ts", "python":"py", "ruby":"rb", "shell":"sh", "bash":"sh", "rust":"rs", "c++":"cpp", "csharp":"cs", "golang":"go", "html":"html"]
        let lang = language.lowercased().split(separator: " ").first.map(String.init) ?? ""
        let ext = aliases[lang] ?? lang
        let lines = source.components(separatedBy: "\n").enumerated().map { DiffLine(id: $0.offset, old: $0.offset + 1, new: $0.offset + 1, text: $0.element, kind: .context) }
        let highlighted = highlighted(ChangedFile(id: "preview." + ext, lines: lines), side: "RIGHT")
        var result = AttributedString()
        for line in lines {
            if line.id > 0 { result += AttributedString("\n") }
            result += highlighted[line.id] ?? AttributedString(line.text)
        }
        return result
    }
    static func styleEditor(_ editor: NSTextView, fallbackLanguage: String) {
        guard let storage = editor.textStorage else { return }
        let source = editor.string
        let full = NSRange(location: 0, length: (source as NSString).length)
        storage.beginEditing()
        storage.setAttributes([.font: NSFont.systemFont(ofSize: 14), .foregroundColor: NSColor(AppTheme.text)], range: full)
        let rules: [(String, NSFont)] = [
            (#"\*\*[^\n]+?\*\*|__[^\n]+?__"#, .boldSystemFont(ofSize: 14)),
            (#"(?<!\*)\*[^*\n]+\*(?!\*)|(?<!_)_[^_\n]+_(?!_)"#, NSFontManager.shared.convert(.systemFont(ofSize: 14), toHaveTrait: .italicFontMask))
        ]
        for (pattern, font) in rules {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                for match in regex.matches(in: source, range: full) { storage.addAttribute(.font, value: font, range: match.range) }
            }
        }
        if let regex = try? NSRegularExpression(pattern: #"(?m)^>.*$"#) {
            for match in regex.matches(in: source, range: full) { storage.addAttribute(.foregroundColor, value: NSColor(AppTheme.secondary), range: match.range) }
        }
        if let regex = try? NSRegularExpression(pattern: #"(?m)^```([^\n]*)\n([\s\S]*?)(?:^```|\z)"#) {
            for match in regex.matches(in: source, range: full) {
                let label = (source as NSString).substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespaces)
                let bodyRange = match.range(at: 2)
                let body = (source as NSString).substring(with: bodyRange)
                let language = label.isEmpty || label == "suggestion" ? fallbackLanguage : label
                let colored = NSAttributedString(code(body, language: language))
                storage.addAttributes([.font: NSFont.monospacedSystemFont(ofSize: 13, weight: .regular), .backgroundColor: NSColor(background)], range: bodyRange)
                colored.enumerateAttributes(in: NSRange(location: 0, length: colored.length)) { attrs, range, _ in
                    storage.addAttributes(attrs, range: NSRange(location: bodyRange.location + range.location, length: range.length))
                }
            }
        }
        storage.endEditing()
        editor.typingAttributes = [.font: NSFont.systemFont(ofSize: 14), .foregroundColor: NSColor(AppTheme.text)]
    }
}
