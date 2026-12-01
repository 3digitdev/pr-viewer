import SwiftUI
import AppKit
@main enum RenderBenchmark {
    @MainActor static func main() throws {
        let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
        let envelope = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        let source = String(data: Data(base64Encoded: envelope["content"] as! String, options: .ignoreUnknownCharacters)!, encoding: .utf8)!
        let lines = [DiffLine(id: 0, old: nil, new: nil, text: "@@ -0,0 +1,1861 @@", kind: .header)] + source.components(separatedBy: "\n").enumerated().map { DiffLine(id: $0.offset + 1, old: nil, new: $0.offset + 1, text: $0.element, kind: .added) }
        let file = ChangedFile(id: "large-fixture.json", lines: lines, newSource: source)
        func time(_ name: String, _ body: () -> Void) {
            let start = CFAbsoluteTimeGetCurrent(); body(); print("\(name): \(String(format: "%.2f", (CFAbsoluteTimeGetCurrent() - start) * 1000)) ms")
        }
        _ = NSApplication.shared
        time("highlight cold") { _ = CodeGem.highlighted(file, side: "LEFT"); _ = CodeGem.highlighted(file, side: "RIGHT") }
        time("highlight warm x100") { for _ in 0..<100 { _ = CodeGem.highlighted(file, side: "RIGHT") } }
        let workspace = ReviewWorkspace()
        time("current eager both: mount+layout") {
            let host = NSHostingView(rootView: ScrollView { workspace.legacyDiffBody(file, availableWidth: 1200) })
            host.frame = NSRect(x: 0, y: 0, width: 1200, height: 800)
            host.layoutSubtreeIfNeeded()
            print("root fitting height \(host.fittingSize.height)")
        }
        let nativeHost = NSHostingView(rootView: VirtualDiffView(file: file, unified: false, annotations: [:], outside: nil, revision: "benchmark", comment: { _ in }))
        time("native virtual table: mount+layout") {
            nativeHost.frame = NSRect(x: 0, y: 0, width: 1200, height: 800); nativeHost.layoutSubtreeIfNeeded()
        }
        func find(_ view: NSView) -> DiffScrollContainer? {
            if let value = view as? DiffScrollContainer { return value }
            return view.subviews.compactMap(find).first
        }
        if let view = find(nativeHost), let owner = view.table.owner {
            var created = 0
            view.table.enumerateAvailableRowViews { _, _ in created += 1 }
            print("native available row views: \(created) / \(owner.rows.count)")
            precondition(created < 100 && owner.rows.count > 1800)
            time("native warm switch x20") {
                for index in 0..<20 {
                    owner.update(VirtualDiffView(file: file, unified: index % 2 == 0, annotations: [:], outside: nil, revision: "benchmark", comment: { _ in }))
                    view.layoutSubtreeIfNeeded()
                }
            }
        }
        let attributed = CodeGem.highlighted(file, side: "RIGHT")
        for lazy in [false, true] {
            time(lazy ? "LazyVStack active: mount+layout" : "VStack active: mount+layout") {
                let host = NSHostingView(rootView: ScrollView {
                    if lazy {
                        LazyVStack(spacing: 0) { ForEach(lines) { line in Text(attributed[line.id] ?? AttributedString(line.text)).font(.system(size: 12, design: .monospaced)).frame(maxWidth: .infinity, minHeight: 28, maxHeight: 28, alignment: .leading) } }
                    } else {
                        VStack(spacing: 0) { ForEach(lines) { line in Text(attributed[line.id] ?? AttributedString(line.text)).font(.system(size: 12, design: .monospaced)).frame(maxWidth: .infinity, minHeight: 28, maxHeight: 28, alignment: .leading) } }
                    }
                })
                host.frame = NSRect(x: 0, y: 0, width: 1200, height: 800); host.layoutSubtreeIfNeeded()
            }
        }
    }
}
