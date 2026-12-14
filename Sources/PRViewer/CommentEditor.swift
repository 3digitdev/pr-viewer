import SwiftUI
import AppKit

struct CommentEditor: View {
    @Binding var text: String
    let suggestion: String?
    var codeLanguage = ""
    var disabled = false
    var indentationSize: Int? = nil
    @State private var tab = "Write"
    @State private var selection = NSRange(location: 0, length: 0)
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                AppSegments(title: "Comment editor", selection: $tab, options: [("Write", "Write"), ("Preview", "Preview")]).frame(width: 170)
                Spacer()
                if tab == "Write" {
                    tool("Bold", "bold") { wrap("**", "**", placeholder: "bold text") }
                    tool("Italic", "italic") { wrap("_", "_", placeholder: "italic text") }
                    tool("Strikethrough", "strikethrough") { wrap("~~", "~~", placeholder: "text") }
                    tool("Code block", "chevron.left.forwardslash.chevron.right") { wrap("\n```\n", "\n```\n", placeholder: "") }
                    tool("Link", "link") { wrap("[", "](https://)", placeholder: "link text") }
                    tool("Quote", "text.quote") { wrap("\n> ", "\n", placeholder: "quote") }
                    tool("Bulleted list", "list.bullet") { wrap("\n- ", "\n", placeholder: "list item") }
                }
            }.padding(8).background(AppTheme.subtle)
            Divider()
            if tab == "Write" {
                BlockCommentEditor(text: $text, selection: $selection, disabled: disabled, fallbackLanguage: codeLanguage, indentationSize: indentationSize)
            } else {
                ScrollView {
                    if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text("Nothing to preview").foregroundStyle(AppTheme.secondary).padding()
                    } else { MarkdownComment(text, codeLanguage: codeLanguage).frame(maxWidth: .infinity, alignment: .leading).padding(12) }
                }.frame(height: 230)
            }
            Divider()
            HStack {
                Button { insertSuggestion() } label: { Label("Suggested change", systemImage: "text.badge.checkmark") }
                    .disabled(suggestion == nil || disabled)
                    .help(suggestion == nil ? "Suggestions require modified-side lines with available source." : "Insert the selected source lines as an editable GitHub suggestion")
                Spacer()
            }.padding(8)
        }.background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 8))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(AppTheme.border, lineWidth: 0.75))
            .disabled(disabled)
    }
    private func tool(_ label: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon).frame(width: 20, height: 22) }
            .buttonStyle(.plain).help(label == "Code block" ? "Code" : label == "Bulleted list" ? "List" : label).accessibilityLabel(label)
    }
    private func wrap(_ before: String, _ after: String, placeholder: String) {
        let source = text as NSString
        let range = NSRange(location: min(selection.location, source.length), length: min(selection.length, max(0, source.length - selection.location)))
        let chosen = range.length > 0 ? source.substring(with: range) : placeholder
        text = source.replacingCharacters(in: range, with: before + chosen + after)
        selection = NSRange(location: range.location + (before as NSString).length, length: (chosen as NSString).length)
    }
    private func insertSuggestion() {
        guard let suggestion else { return }
        tab = "Write"
        let source = text as NSString
        let location = min(selection.location, source.length)
        let content = "\n```suggestion\n" + suggestion + "\n```\n"
        text = source.replacingCharacters(in: NSRange(location: location, length: 0), with: content)
        selection = NSRange(location: location + 15, length: (suggestion as NSString).length)
    }
}
struct MarkdownTextInput: NSViewRepresentable {
    @Binding var text: String
    @Binding var selection: NSRange
    let disabled: Bool
    let codeLanguage: String
    var plainCode = false
    var focusRequested = false
    var onExitDown: (() -> Void)? = nil
    var indentationSize: Int? = nil
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.autohidesScrollers = true
        let editor = scroll.documentView as! NSTextView
        editor.isRichText = false; editor.allowsUndo = true
        editor.font = .systemFont(ofSize: 14)
        editor.textContainerInset = NSSize(width: 10, height: 12)
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.delegate = context.coordinator
        editor.backgroundColor = NSColor(AppTheme.surface)
        editor.textColor = NSColor(AppTheme.text)
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        let editor = scroll.documentView as! NSTextView
        context.coordinator.updating = true
        if editor.string != text { editor.string = text }
        let range = NSRange(location: min(selection.location, (text as NSString).length), length: min(selection.length, max(0, (text as NSString).length - selection.location)))
        if editor.selectedRange() != range { editor.setSelectedRange(range); editor.scrollRangeToVisible(range) }
        if plainCode { styleCode(editor) } else { CodeGem.styleEditor(editor, fallbackLanguage: codeLanguage) }
        if focusRequested && !context.coordinator.requestedFocus {
            context.coordinator.requestedFocus = true
            DispatchQueue.main.async { editor.window?.makeFirstResponder(editor) }
        }
        if !focusRequested { context.coordinator.requestedFocus = false }
        editor.isEditable = !disabled
        context.coordinator.updating = false
    }
    func styleCode(_ editor: NSTextView) {
        guard let storage = editor.textStorage else { return }
        let source = editor.string
        let highlighted = NSAttributedString(CodeGem.code(source, language: codeLanguage))
        let range = NSRange(location: 0, length: storage.length)
        // Attribute-only edits preserve AppKit's caret, selection and undo history.
        // Replacing the string here moves the caret to the end on every update.
        storage.beginEditing()
        let font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        let paragraph = Indentation.paragraph(font: font, size: indentationSize ?? AppPreferences.shared.value.validTabSize)
        storage.setAttributes([.font: font, .foregroundColor: NSColor(AppTheme.text), .paragraphStyle: paragraph], range: range)
        highlighted.enumerateAttributes(in: range) { attributes, span, _ in
            storage.addAttributes(attributes.filter { $0.key != .font }, range: span)
        }
        storage.endEditing()
        editor.backgroundColor = NSColor(CodeGem.background)
        editor.typingAttributes = [.font: font, .foregroundColor: NSColor(AppTheme.text), .paragraphStyle: paragraph]
    }
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MarkdownTextInput
        var updating = false
        var requestedFocus = false
        init(_ parent: MarkdownTextInput) { self.parent = parent }
        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if parent.plainCode && [#selector(NSResponder.insertTab(_:)), #selector(NSResponder.insertBacktab(_:))].contains(commandSelector) {
                guard !parent.disabled else { return true }
                Indentation.apply(to: textView, size: parent.indentationSize ?? AppPreferences.shared.value.validTabSize, backwards: commandSelector == #selector(NSResponder.insertBacktab(_:)))
                return true
            }
            guard parent.plainCode, commandSelector == #selector(NSResponder.moveDown(_:)),
                  textView.selectedRange().length == 0, let exit = parent.onExitDown else { return false }
            let source = textView.string as NSString
            let caret = min(textView.selectedRange().location, source.length)
            let remainder = source.substring(from: caret)
            guard !remainder.contains("\n") else { return false }
            exit()
            return true
        }
        func textDidChange(_ notification: Notification) {
            guard !updating, let editor = notification.object as? NSTextView else { return }
            updating = true
            if parent.plainCode { parent.styleCode(editor) } else { CodeGem.styleEditor(editor, fallbackLanguage: parent.codeLanguage) }
            updating = false
            parent.text = editor.string; parent.selection = editor.selectedRange()
        }
        func textViewDidChangeSelection(_ notification: Notification) {
            guard !updating, let editor = notification.object as? NSTextView else { return }
            parent.selection = editor.selectedRange()
        }
    }
}
