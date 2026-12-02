import SwiftUI
import WebKit

indirect enum CommentBlock: Equatable {
    case paragraph(String), heading(Int, String), code(String, String), quote(String)
    case item(String, String), table([String], [[String]], [String])
    case details(String, [CommentBlock], Bool), rule
}
enum CommentMarkdown {
    static func inline(_ text: String) -> AttributedString {
        let cleaned = CommentEmoji.expand(text).replacingOccurrences(of: "<br>", with: "\n").replacingOccurrences(of: "<br/>", with: "\n")
            .replacingOccurrences(of: "</?(sub|sup)>", with: "", options: .regularExpression)
        var result = (try? AttributedString(markdown: cleaned, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(cleaned)
        for run in result.runs {
            if let url = run.link, !["https", "http", "mailto"].contains(url.scheme?.lowercased() ?? "") { result[run.range].link = nil }
        }
        return result
    }
    static func cells(_ line: String) -> [String] {
        var line = line.trimmingCharacters(in: .whitespaces)
        if line.hasPrefix("|") { line.removeFirst() }
        if line.hasSuffix("|") && !line.hasSuffix("\\|") { line.removeLast() }
        var cells: [String] = [], cell = "", escaped = false, code = false
        for character in line {
            if escaped { cell.append(character); escaped = false; continue }
            if character == "\\" { escaped = true; continue }
            if character == "`" { code.toggle() }
            if character == "|" && !code { cells.append(cell.trimmingCharacters(in: .whitespaces)); cell = "" }
            else { cell.append(character) }
        }
        if escaped { cell += "\\" }
        cells.append(cell.trimmingCharacters(in: .whitespaces))
        return cells
    }
    static func parse(_ source: String) -> [CommentBlock] {
        // Split structural HTML tags outside code fences; all rendering remains native SwiftUI.
        var lines: [String] = [], fence: String?
        for line in source.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let current = fence {
                lines.append(line)
                if trimmed.hasPrefix(current) { fence = nil }
            } else if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                fence = String(trimmed.prefix(3)); lines.append(line)
            } else {
                let separated = line.replacingOccurrences(of: "(<details(?: open)?>|</details>|<summary>.*?</summary>)", with: "\n$1\n", options: .regularExpression)
                lines += separated.components(separatedBy: "\n")
            }
        }
        var index = 0
        return parse(lines, index: &index, depth: 0)
    }
    private static func parse(_ lines: [String], index: inout Int, depth: Int) -> [CommentBlock] {
        var result: [CommentBlock] = [], paragraph: [String] = []
        func flush() { if !paragraph.isEmpty { result.append(.paragraph(paragraph.joined(separator: "\n"))); paragraph = [] } }
        while index < lines.count {
            let line = lines[index], text = line.trimmingCharacters(in: .whitespaces)
            if text == "</details>" && depth > 0 { flush(); index += 1; return result }
            if text.hasPrefix("```") || text.hasPrefix("~~~") {
                flush(); let marker = String(text.prefix(3)); let language = String(text.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                index += 1; var code: [String] = []
                while index < lines.count && !lines[index].trimmingCharacters(in: .whitespaces).hasPrefix(marker) { code.append(lines[index]); index += 1 }
                if index < lines.count { index += 1 }
                result.append(.code(language, code.joined(separator: "\n"))); continue
            }
            if text.hasPrefix("<!--") {
                flush(); index += 1
                if !text.contains("-->") { while index < lines.count { let end = lines[index].contains("-->"); index += 1; if end { break } } }
                continue
            }
            if (text == "<details>" || text == "<details open>") && depth < 16 {
                flush(); let open = text.contains(" open"); index += 1
                while index < lines.count && lines[index].trimmingCharacters(in: .whitespaces).isEmpty { index += 1 }
                var title = "Details"
                if index < lines.count {
                    let summary = lines[index].trimmingCharacters(in: .whitespaces)
                    if summary.hasPrefix("<summary>"), summary.hasSuffix("</summary>") { title = String(summary.dropFirst(9).dropLast(10)); index += 1 }
                }
                result.append(.details(title, parse(lines, index: &index, depth: depth + 1), open)); continue
            }
            if text.isEmpty { flush(); index += 1; continue }
            if ["---", "***", "___"].contains(text) { flush(); result.append(.rule); index += 1; continue }
            let hashes = text.prefix(while: { $0 == "#" }).count
            if (1...6).contains(hashes), text.dropFirst(hashes).hasPrefix(" ") {
                flush(); result.append(.heading(hashes, String(text.dropFirst(hashes + 1)))); index += 1; continue
            }
            if text.hasPrefix(">") {
                flush(); var quote: [String] = []
                while index < lines.count && lines[index].trimmingCharacters(in: .whitespaces).hasPrefix(">") { quote.append(String(lines[index].trimmingCharacters(in: .whitespaces).dropFirst()).trimmingCharacters(in: .whitespaces)); index += 1 }
                result.append(.quote(quote.joined(separator: "\n"))); continue
            }
            if index + 1 < lines.count && text.contains("|") {
                let separator = cells(lines[index + 1])
                if !separator.isEmpty && separator.allSatisfy({ $0.range(of: "^:?-{3,}:?$", options: .regularExpression) != nil }) && separator.count == cells(text).count {
                    flush(); let headers = cells(text); index += 2; var rows: [[String]] = []
                    while index < lines.count && lines[index].contains("|") && !lines[index].trimmingCharacters(in: .whitespaces).isEmpty { rows.append(cells(lines[index])); index += 1 }
                    result.append(.table(headers, rows, separator)); continue
                }
            }
            if let range = text.range(of: "^(?:[-*+] |[0-9]+[.)] )", options: .regularExpression) {
                flush(); var content = String(text[range.upperBound...]); var marker = String(text[range]).trimmingCharacters(in: .whitespaces)
                if content.hasPrefix("[ ] ") { marker = "☐"; content = String(content.dropFirst(4)) }
                else if content.lowercased().hasPrefix("[x] ") { marker = "☑"; content = String(content.dropFirst(4)) }
                else if ["-", "*", "+"].contains(marker) { marker = "•" }
                result.append(.item(marker, content)); index += 1; continue
            }
            paragraph.append(line); index += 1
        }
        flush(); return result
    }
}
struct MarkdownComment: View {
    let source: String
    let blocks: [CommentBlock]
    var codeLanguage: String
    @State private var raw = false
    init(_ source: String, codeLanguage: String = "") { self.source = source; self.codeLanguage = codeLanguage; blocks = CommentMarkdown.parse(source) }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if raw { Text(source).font(.system(.callout, design: .monospaced)).textSelection(.enabled) }
            else { CommentBlocksView(blocks: blocks, codeLanguage: codeLanguage) }
            Button(raw ? "Show formatted comment" : "Show Markdown source") { raw.toggle() }.buttonStyle(.link).font(AppTheme.metadataFont)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
struct CommentBlocksView: View {
    let blocks: [CommentBlock]
    var codeLanguage = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                CommentBlockView(block: block, codeLanguage: codeLanguage)
                    .padding(.top, index == 0 ? 0 : blockSpacing(before: index))
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func blockSpacing(before index: Int) -> CGFloat {
        if case .item = blocks[index], case .item = blocks[index - 1] { return 4 }
        return 8
    }
}
struct CommentBlockView: View {
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.syntaxThemeRevision) var syntaxThemeRevision
    let block: CommentBlock
    var codeLanguage = ""
    @ViewBuilder var body: some View {
        switch block {
        case .paragraph(let text): CommentImageParagraph(text: text)
        case .heading(let level, let text): CommentImageParagraph(text: text).font(level <= 2 ? .title3 : .headline).fontWeight(.semibold).textSelection(.enabled)
        case .code(let language, let text):
            if language.lowercased() == "mermaid" { MermaidDiagram(source: text) } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(language.isEmpty ? "Code" : language).foregroundStyle(AppTheme.secondary)
                    Spacer()
                    Button("Copy") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string) }
                }.font(AppTheme.metadataFont)
                ScrollView(.horizontal) { Text(CodeGem.code(text, language: language.isEmpty || language == "suggestion" ? codeLanguage : language)).font(.system(.callout, design: .monospaced)).textSelection(.enabled).fixedSize(horizontal: true, vertical: false) }
            }.padding(12).background(CodeGem.background, in: RoundedRectangle(cornerRadius: 6))
            }
        case .quote(let text):
            HStack(alignment: .top) { Rectangle().fill(.secondary.opacity(0.4)).frame(width: 3); CommentImageParagraph(text: text).foregroundStyle(AppTheme.secondary).textSelection(.enabled) }.fixedSize(horizontal: false, vertical: true)
        case .item(let marker, let text):
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                if marker == "☐" || marker == "☑" {
                    Image(systemName: marker == "☑" ? "checkmark.square" : "square")
                        .font(.system(size: 13)).frame(width: 14)
                        .accessibilityLabel(marker == "☑" ? "Checked" : "Unchecked")
                } else {
                    Text(marker).frame(minWidth: marker == "•" ? 8 : 14)
                }
                CommentImageParagraph(text: text)
            }
        case .rule: Divider()
        case .table(let headers, let rows, let alignments):
            ScrollView(.horizontal) {
                Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
                    GridRow { ForEach(headers.indices, id: \.self) { i in cell(headers[i], index: i, alignments: alignments).fontWeight(.semibold).background(.quaternary.opacity(0.5)) } }
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        GridRow { ForEach(headers.indices, id: \.self) { i in cell(i < row.count ? row[i] : "", index: i, alignments: alignments) } }
                    }
                }
            }
        case .details(let title, let children, let open): CommentDetails(title: title, blocks: children, initiallyOpen: open)
        }
    }
    func cell(_ text: String, index: Int, alignments: [String]) -> some View {
        let spec = alignments[index]
        let alignment: Alignment = spec.hasSuffix(":") ? (spec.hasPrefix(":") ? .center : .trailing) : .leading
        return Text(CommentMarkdown.inline(text)).textSelection(.enabled).frame(width: 210, alignment: alignment).padding(8).overlay(Rectangle().stroke(.separator, lineWidth: 0.5))
    }
}
struct CommentDetails: View {
    let title: String
    let blocks: [CommentBlock]
    @State private var expanded: Bool
    init(title: String, blocks: [CommentBlock], initiallyOpen: Bool) { self.title = title; self.blocks = blocks; _expanded = State(initialValue: initiallyOpen) }
    var body: some View {
        DisclosureGroup(isExpanded: $expanded) { CommentBlocksView(blocks: blocks).padding(.top, 8) } label: { CommentImageParagraph(text: title).fontWeight(.medium) }
    }
}


struct CommentHTMLImage: Equatable {
    let url: URL
    let width: CGFloat
    let height: CGFloat
    let alt: String
}
extension CommentMarkdown {
    static func htmlImages(_ text: String) -> (images: [CommentHTMLImage], text: String) {
        let pattern = #"(?is)<img\b[^>]*>"#
        let regex = try! NSRegularExpression(pattern: pattern)
        let ns = text as NSString
        let images = regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { match -> CommentHTMLImage? in
            let tag = ns.substring(with: match.range)
            func attribute(_ name: String) -> String? {
                let expression = try! NSRegularExpression(pattern: "(?i)\\b" + name + #"\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))"#)
                guard let found = expression.firstMatch(in: tag, range: NSRange(location: 0, length: (tag as NSString).length)) else { return nil }
                for i in 1...3 where found.range(at: i).location != NSNotFound { return (tag as NSString).substring(with: found.range(at: i)) }
                return nil
            }
            guard let src = attribute("src"), let url = URL(string: src.replacingOccurrences(of: "&amp;", with: "&")), ["https", "http"].contains(url.scheme?.lowercased() ?? "") else { return nil }
            let width = min(600, max(1, Double(attribute("width") ?? "") ?? 300))
            let height = min(400, max(1, Double(attribute("height") ?? "") ?? 180))
            return CommentHTMLImage(url: url, width: width, height: height, alt: attribute("alt") ?? "Image")
        }
        let stripped = regex.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: ns.length), withTemplate: "")
            .replacingOccurrences(of: #"(?is)</?picture\b[^>]*>|<source\b[^>]*>"#, with: "", options: .regularExpression)
        let formatted = stripped.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"^(\*\*|__)[ \t]+"#, with: "$1", options: .regularExpression)
        return (images, formatted)
    }
}
struct CommentImageParagraph: View {
    let text: String
    var body: some View {
        let content = CommentMarkdown.htmlImages(text)
        HStack(alignment: .top, spacing: 5) {
            ForEach(Array(content.images.enumerated()), id: \.offset) { _, image in
                CommentRemoteImage(image: image).frame(width: image.width, height: image.height).accessibilityLabel(image.alt)
            }
            if !content.text.isEmpty {
                if CommentMarkdown.inline(content.text).runs.contains(where: { $0.inlinePresentationIntent?.contains(.code) == true }) { CommentInlineText(text: content.text).alignmentGuide(.firstTextBaseline) { _ in NSFont.systemFont(ofSize: 13).ascender + 2 } }
                else { Text(CommentMarkdown.inline(content.text)).textSelection(.enabled) }
            }
        }
    }
}
// WebKit supplies SVG support as well as ordinary image formats. The document is
// generated locally: no comment HTML or scripts are executed.
struct CommentRemoteImage: NSViewRepresentable {
    let image: CommentHTMLImage
    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.setValue(false, forKey: "drawsBackground")
        return view
    }
    func updateNSView(_ view: WKWebView, context: Context) {
        guard view.identifier?.rawValue != image.url.absoluteString else { return }
        view.identifier = NSUserInterfaceItemIdentifier(image.url.absoluteString)
        let escaped = image.url.absoluteString.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "\"", with: "&quot;").replacingOccurrences(of: "<", with: "&lt;")
        view.loadHTMLString("<html><head><meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; img-src https: http:; style-src 'unsafe-inline'\"></head><body style=\"margin:0;overflow:hidden\"><img src=\"" + escaped + "\" style=\"width:100%;height:100%;object-fit:contain\"></body></html>", baseURL: nil)
    }
}


// Unicode aliases from GitHub's public /emojis endpoint, bundled for offline rendering.
enum CommentEmoji {
    static let aliases: [String: String] = {
        #if VERIFY
        let url = URL(fileURLWithPath: "Sources/PRViewer/Resources/github-emoji.json")
        #else
        guard let url = AppResources.url("github-emoji", extension: "json") else { return [:] }
        #endif
        guard let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }()
    static func expand(_ text: String) -> String {
        // Leave inline code and Markdown link destinations unchanged.
        let regex = try! NSRegularExpression(pattern: #"(`+)[\s\S]*?\1|\]\([^)]*\)|:([a-zA-Z0-9_+\-]+):"#)
        let ns = text as NSString
        var result = text
        for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).reversed() {
            let name = match.range(at: 2)
            guard name.location != NSNotFound, let emoji = aliases[ns.substring(with: name)], let range = Range(match.range, in: result) else { continue }
            result.replaceSubrange(range, with: emoji)
        }
        return result
    }
}
