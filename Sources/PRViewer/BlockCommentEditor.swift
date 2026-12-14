import SwiftUI

struct EditableCommentBlock: Identifiable, Equatable {
    var id = UUID()
    var language: String? // nil is prose
    var text: String
}
enum CommentDocument {
    static func parse(_ source: String) -> [EditableCommentBlock] {
        let lines = source.components(separatedBy: "\n")
        var blocks: [EditableCommentBlock] = [], prose: [String] = []
        var index = 0
        while index < lines.count {
            if lines[index].hasPrefix("```") {
                if !prose.isEmpty { blocks.append(.init(language: nil, text: prose.joined(separator: "\n"))); prose = [] }
                let language = String(lines[index].dropFirst(3)).trimmingCharacters(in: .whitespaces)
                index += 1
                var code: [String] = []
                while index < lines.count && !lines[index].hasPrefix("```") { code.append(lines[index]); index += 1 }
                blocks.append(.init(language: language, text: code.joined(separator: "\n")))
                if index < lines.count { index += 1 }
            } else { prose.append(lines[index]); index += 1 }
        }
        if !prose.isEmpty { blocks.append(.init(language: nil, text: prose.joined(separator: "\n"))) }
        if blocks.isEmpty || blocks.last?.language != nil { blocks.append(.init(language: nil, text: "")) }
        return blocks
    }
    static func markdown(_ blocks: [EditableCommentBlock]) -> String {
        blocks.map { block in
            if let language = block.language { return "```" + language + "\n" + block.text + "\n```" }
            return block.text
        }.joined(separator: "\n")
    }
}
struct BlockCommentEditor: View {
    @Binding var text: String
    @Binding var selection: NSRange
    let disabled: Bool
    let fallbackLanguage: String
    var indentationSize: Int? = nil
    @State private var blocks: [EditableCommentBlock] = []
    @State private var codeFocus: UUID?
    @State private var proseFocus: UUID?
    @FocusState private var languageFocus: UUID?
    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                ForEach(blocks) { block in
                    if let language = block.language {
                        VStack(spacing: 0) {
                            HStack {
                                Image(systemName: "chevron.left.forwardslash.chevron.right").foregroundStyle(AppTheme.secondary)
                                if language == "suggestion" {
                                    Text("Suggested change").font(AppTheme.font(12, weight: .medium))
                                } else {
                                    TextField("Language (e.g. swift)", text: binding(block.id, language: true))
                                        .textFieldStyle(.plain).font(AppTheme.font(12))
                                        .focused($languageFocus, equals: block.id)
                                        .onSubmit { proseFocus = nil; codeFocus = block.id; languageFocus = nil }
                                        .accessibilityLabel("Code block language")
                                }
                                Spacer()
                                Button {
                                    blocks.removeAll { $0.id == block.id }; sync()
                                } label: { Image(systemName: "xmark").font(.system(size: 10)) }
                                    .buttonStyle(.plain).help("Remove")
                            }.padding(10).background(AppTheme.subtle)
                            Divider()
                            MarkdownTextInput(text: binding(block.id), selection: codeSelection(block.id), disabled: disabled,
                                codeLanguage: language.isEmpty || language == "suggestion" ? fallbackLanguage : language,
                                plainCode: true, focusRequested: codeFocus == block.id, onExitDown: { exitCode(block.id) }, indentationSize: indentationSize)
                                .frame(height: height(block.text, minimum: 90))
                        }.clipShape(RoundedRectangle(cornerRadius: 6))
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(AppTheme.border, lineWidth: 0.75))
                    } else {
                        MarkdownTextInput(text: binding(block.id), selection: proseSelection(block.id), disabled: disabled, codeLanguage: fallbackLanguage, focusRequested: proseFocus == block.id)
                            .frame(height: height(block.text, minimum: blocks.count == 1 ? 210 : 56))
                    }
                }
            }.padding(8)
        }.frame(minHeight: 230, maxHeight: 400)
            .onAppear { blocks = CommentDocument.parse(text) }
            .onChange(of: text) { _, value in
                if CommentDocument.markdown(blocks) != value { blocks = CommentDocument.parse(value) }
            }
    }
    @State private var selections: [UUID: NSRange] = [:]
    private func height(_ value: String, minimum: CGFloat) -> CGFloat {
        let rows = value.components(separatedBy: "\n").reduce(0) { $0 + max(1, Int(ceil(Double($1.count + 1) / 70))) }
        return max(minimum, CGFloat(rows) * 19 + 26)
    }
    private func binding(_ id: UUID, language: Bool = false) -> Binding<String> {
        Binding(get: { guard let block = blocks.first(where: { $0.id == id }) else { return "" }; return language ? block.language ?? "" : block.text }, set: { value in
            guard let index = blocks.firstIndex(where: { $0.id == id }) else { return }
            if language { blocks[index].language = value.filter { !$0.isNewline && $0 != "`" } }
            else {
                blocks[index].text = value
                if blocks[index].language == nil && value.components(separatedBy: "\n").contains(where: { $0.hasPrefix("```") }) {
                    let parsed = CommentDocument.parse(value)
                    blocks.replaceSubrange(index...index, with: parsed)
                    if let code = parsed.first(where: { $0.language != nil }) { languageFocus = code.id }
                }
            }
            sync()
        })
    }
    private func exitCode(_ id: UUID) {
        guard let index = blocks.firstIndex(where: { $0.id == id }) else { return }
        let next: UUID
        if blocks.indices.contains(index + 1), blocks[index + 1].language == nil {
            next = blocks[index + 1].id
        } else {
            let prose = EditableCommentBlock(language: nil, text: "")
            blocks.insert(prose, at: index + 1)
            next = prose.id
            sync()
        }
        selections[next] = NSRange(location: 0, length: 0)
        selection = NSRange(location: offset(next), length: 0)
        codeFocus = nil; languageFocus = nil
        // Reset the request when returning to an already-used prose editor.
        proseFocus = nil
        DispatchQueue.main.async { proseFocus = next }
    }
    private func sync() { text = CommentDocument.markdown(blocks) }
    private func offset(_ id: UUID) -> Int {
        guard let index = blocks.firstIndex(where: { $0.id == id }), index > 0 else { return 0 }
        return (CommentDocument.markdown(Array(blocks.prefix(index))) as NSString).length + 1
    }
    private func proseSelection(_ id: UUID) -> Binding<NSRange> {
        Binding(get: {
            let start = offset(id), length = ((blocks.first { $0.id == id }?.text ?? "") as NSString).length
            if selection.location >= start && selection.location <= start + length { return NSRange(location: selection.location - start, length: min(selection.length, start + length - selection.location)) }
            return selections[id] ?? NSRange(location: 0, length: 0)
        }, set: { value in selections[id] = value; selection = NSRange(location: offset(id) + value.location, length: value.length) })
    }
    private func codeSelection(_ id: UUID) -> Binding<NSRange> {
        Binding(get: { selections[id] ?? NSRange(location: 0, length: 0) }, set: { selections[id] = $0 })
    }
}
