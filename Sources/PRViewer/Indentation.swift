import AppKit

/// Infer an indentation unit only when repeated changes in depth agree.
/// Literal tabs cannot reveal their visual width, so tab-only files use the fallback.
enum Indentation {
    static func guess(lines: [DiffLine]) -> Int? {
        var previous: Int?, steps: [Int: Int] = [:]
        for line in lines.prefix(2500) where line.kind != .removed {
            if line.kind == .header { previous = nil; continue }
            let text = line.text
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { continue }
            let leading = text.prefix { $0 == " " || $0 == "\t" }
            if leading.contains("\t") { previous = nil; continue }
            let depth = leading.count
            if let before = previous {
                let step = abs(depth - before)
                if (1...8).contains(step) { steps[step, default: 0] += 1 }
            }
            previous = depth
        }
        guard let winner = steps.keys.sorted(by: { steps[$0]! == steps[$1]! ? $0 < $1 : steps[$0]! > steps[$1]! }).first,
              steps[winner, default: 0] >= 2,
              steps[winner, default: 0] * 2 > steps.values.reduce(0, +) else { return nil }
        return winner
    }
    static func paragraph(font: NSFont, size: Int) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.tabStops = []
        style.defaultTabInterval = (" " as NSString).size(withAttributes: [.font: font]).width * CGFloat(min(8, max(1, size)))
        return style
    }
    @MainActor static func apply(to editor: NSTextView, size: Int, backwards: Bool) {
        let size = min(8, max(1, size)), text = editor.string as NSString, selection = editor.selectedRange()
        guard selection.location <= text.length else { return }
        if !backwards && selection.length == 0 {
            let start = text.lineRange(for: selection).location
            let prefix = text.substring(with: NSRange(location: start, length: selection.location - start))
            let column = prefix.reduce(0) { $1 == "\t" ? $0 + size - $0 % size : $0 + 1 }
            editor.insertText(String(repeating: " ", count: size - column % size), replacementRange: selection)
            return
        }
        // A selection ending at the start of a line does not include that line.
        let covered = NSRange(location: selection.location, length: max(0, selection.length - (selection.length > 0 ? 1 : 0)))
        let range = text.lineRange(for: covered)
        let original = text.substring(with: range)
        var delta = 0, firstDelta = 0
        let lines = original.components(separatedBy: "\n")
        let replacement = lines.enumerated().map { index, line in
            // Keep the terminating newline, without indenting an extra empty line.
            if line.isEmpty && original.hasSuffix("\n") && index == lines.count - 1 { return line }
            let changed: String, adjustment: Int
            if backwards {
                let count = line.hasPrefix("\t") ? 1 : min(size, line.prefix { $0 == " " }.count)
                changed = String(line.dropFirst(count)); adjustment = -count
            } else { changed = String(repeating: " ", count: size) + line; adjustment = size }
            delta += adjustment
            if index == 0 { firstDelta = adjustment }
            return changed
        }.joined(separator: "\n")
        guard replacement != original else { return }
        editor.insertText(replacement, replacementRange: range)
        if selection.length == 0 { editor.setSelectedRange(NSRange(location: max(range.location, selection.location + firstDelta), length: 0)) }
        else { editor.setSelectedRange(NSRange(location: range.location, length: max(0, range.length + delta))) }
    }
}
