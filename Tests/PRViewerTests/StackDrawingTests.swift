import AppKit
import SwiftUI

@MainActor func stackPrefetchDoesNotCreateFontsWhileDiffDraws() async {
    _ = NSApplication.shared
    let savedTheme = EditorSyntaxTheme.snapshot
    defer { EditorSyntaxTheme.snapshot = savedTheme; CodeGem.clearCache() }
    EditorSyntaxTheme.snapshot = ["style": ["syntax": ["comment": ["font_style": "italic"]]]]
    let files = (0..<24).map { index in
        ChangedFile(id: "stack\(index).ex", lines: PatchParser.parse("@@ -1,2 +1,2 @@\n # italic comment\n-old()\n+new()"))
    }
    let owner = VirtualDiffView.Coordinator(), cell = NativeCodeCell()
    cell.owner = owner; cell.frame = NSRect(x: 0, y: 0, width: 900, height: 24)
    let jobs = files.map { file in Task { await CodeGem.warm(file, side: "RIGHT", priority: .utility) } }
    for (index, file) in files.enumerated() {
        owner.update(VirtualDiffView(file: file, unified: index.isMultiple(of: 2), annotations: [:], outside: nil, revision: "", comment: { _ in }))
        cell.line = file.lines.first { $0.new != nil }
        let image = NSImage(size: cell.frame.size)
        image.lockFocus(); cell.draw(cell.bounds); image.unlockFocus()
        await Task.yield()
    }
    for job in jobs { await job.value }
    for file in files {
        let highlighted = CodeGem.highlighted(file, side: "RIGHT")
        let comment = file.lines.first { $0.text.contains("italic") }!
        let text = NSAttributedString(highlighted[comment.id]!)
        precondition(text.attribute(.font, at: 0, effectiveRange: nil) == nil, "Background syntax must not carry AppKit fonts")
        precondition((text.attribute(.obliqueness, at: 0, effectiveRange: nil) as? NSNumber)?.doubleValue == 0.2, "Italic syntax must remain styled")
    }
}
