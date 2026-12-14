import AppKit

@MainActor func indentationDetectionEditingAndPreferences() throws {
    func lines(_ source: String) -> [DiffLine] {
        source.components(separatedBy: "\n").enumerated().map { DiffLine(id: $0.offset, old: nil, new: $0.offset + 1, text: $0.element, kind: .added) }
    }
    let two = lines("root\n  child\n    grandchild\n  sibling\nroot")
    let four = lines("root\n    child\n        grandchild\n    sibling\nroot")
    precondition(Indentation.guess(lines: two) == 2)
    precondition(Indentation.guess(lines: four) == 4)
    precondition(Indentation.guess(lines: lines("root\n   child\n      nested\nroot")) == 3)
    precondition(Indentation.guess(lines: lines("root\n\tchild\n\t\tdeep\nroot")) == nil)
    precondition(Indentation.guess(lines: lines("root\n    onlyOneChange")) == nil)
    precondition(Indentation.guess(lines: []) == nil)
    let separateHunks = [DiffLine(id: 0, old: nil, new: 1, text: "    one", kind: .context),
        DiffLine(id: 1, old: nil, new: nil, text: "@@", kind: .header),
        DiffLine(id: 2, old: nil, new: 100, text: "        two", kind: .context)]
    precondition(Indentation.guess(lines: separateHunks) == nil)
    var preferences = AppSettingsValue()
    let file = ChangedFile(id: "test.swift", lines: four)
    precondition(preferences.indentation(for: file) == 2)
    preferences.autoDetectIndentation = true
    precondition(preferences.indentation(for: file) == 4)
    preferences.tabSize = 3
    precondition(preferences.indentation(for: ChangedFile(id: "unknown", lines: [])) == 3)
    precondition(preferences.indentation(for: nil) == 3)
    let old = try JSONDecoder().decode(AppSettingsValue.self, from: Data(#"{"text":{"diff":{"size":17,"family":"Menlo"}},"reviewDecision":"COMMENT","commentImmediately":true}"#.utf8))
    precondition(old.tabSize == 2 && !old.autoDetectIndentation)
    precondition(old.style(.diff).size == 17 && old.validReviewDecision == "COMMENT" && old.commentImmediately)
    let roundtrip = try JSONDecoder().decode(AppSettingsValue.self, from: JSONEncoder().encode(preferences))
    precondition(roundtrip.tabSize == 3 && roundtrip.autoDetectIndentation)
    let editor = NSTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 200))
    editor.string = "a"
    editor.setSelectedRange(NSRange(location: 1, length: 0))
    Indentation.apply(to: editor, size: 2, backwards: false)
    precondition(editor.string == "a " && editor.selectedRange().location == 2)
    editor.string = "one\ntwo\nthree"
    editor.setSelectedRange(NSRange(location: 0, length: 8))
    Indentation.apply(to: editor, size: 2, backwards: false)
    precondition(editor.string == "  one\n  two\nthree")
    Indentation.apply(to: editor, size: 2, backwards: true)
    precondition(editor.string == "one\ntwo\nthree")
    editor.string = "    value"
    editor.setSelectedRange(NSRange(location: 6, length: 0))
    Indentation.apply(to: editor, size: 4, backwards: true)
    precondition(editor.string == "value" && editor.selectedRange().location == 2)
    let font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
    let tab = Indentation.paragraph(font: font, size: 2).defaultTabInterval
    precondition(abs(tab - ("  " as NSString).size(withAttributes: [.font: font]).width) < 0.01)
}
