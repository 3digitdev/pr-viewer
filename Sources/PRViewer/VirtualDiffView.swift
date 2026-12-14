import SwiftUI
import AppKit

/// A single reusable native row per visible code line. Annotation rows retain the
/// existing SwiftUI conversation controls, while code never creates a SwiftUI tree.
struct VirtualDiffView: NSViewRepresentable {
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.syntaxThemeRevision) var syntaxThemeRevision
    var textStyle = AppPreferences.shared.value.style(.diff)
    var indentationSize = 2
    let file: ChangedFile
    let unified: Bool
    let annotations: [Int: AnyView]
    let outside: AnyView?
    var fileRevision: String = ""
    let revision: String
    var navigationID: String = ""
    var navigationRow: Int? = nil
    var navigationStartRow: Int? = nil
    let comment: (CommentTarget) -> Void
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> DiffScrollContainer {
        let view = DiffScrollContainer()
        context.coordinator.container = view
        view.table.dataSource = context.coordinator
        view.table.delegate = context.coordinator
        view.table.owner = context.coordinator
        view.onResize = { [weak coordinator = context.coordinator] in coordinator?.resized() }
        view.onHorizontalScroll = { [weak coordinator = context.coordinator] side, value in coordinator?.scroll(side: side, value: value) }
        return view
    }
    func updateNSView(_ view: DiffScrollContainer, context: Context) { context.coordinator.update(self) }

    @MainActor final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        weak var container: DiffScrollContainer?
        var parent: VirtualDiffView?
        var rows: [RenderRow] = []
        var heights: [Int: CGFloat] = [:]
        var annotationHeights: [String: CGFloat] = [:]
        var annotationHosts: [String: NativeAnnotationCell] = [:]
        var left: [Int: NSAttributedString] = [:], right: [Int: NSAttributedString] = [:]
        var offsets: [CGFloat] = [0, 0]
        var splitOffsets: [CGFloat] = [0, 0], unifiedOffset: CGFloat = 0
        var contentWidth: CGFloat = 800
        var mouseOrigin = NSPoint.zero, didDrag = false, clickedAdd = false
        var dragStart: Int?, dragSide = "RIGHT", range: LineRange?
        var lastNavigationID = ""
        var navigationTopRow: Int?
        var identity = "", lastRevision = "", lastUnified = false, lastWidth: CGFloat = 0
        enum RenderRow { case code(DiffLine), annotation(Int), outside }
        func update(_ value: VirtualDiffView) {
            let themedIdentity = value.file.id + value.fileRevision + value.file.syntaxRevision.uuidString + (CodeGem.isDark ? "-dark" : "-light") + String(value.syntaxThemeRevision) + String(value.textStyle.size) + value.textStyle.family + "|indent=\(value.indentationSize)"
            let changed = identity != themedIdentity
            let modeChanged = lastUnified != value.unified
            parent = value
            if modeChanged && !changed {
                if value.unified { splitOffsets = offsets; offsets = [unifiedOffset, 0] }
                else { unifiedOffset = offsets[0]; offsets = splitOffsets }
            }
            if changed {
                identity = themedIdentity
                annotationHosts.removeAll(); annotationHeights.removeAll(); navigationTopRow = nil
                container?.scroll.contentInsets.bottom = 0
                offsets = [0, 0]; splitOffsets = [0, 0]; unifiedOffset = 0; range = nil
                let font = value.textStyle.family.isEmpty ? NSFont.monospacedSystemFont(ofSize: value.textStyle.size, weight: .regular) : value.textStyle.nsFont()
                let paragraph = Indentation.paragraph(font: font, size: value.indentationSize)
                func convert(_ values: [Int: AttributedString]) -> [Int: NSAttributedString] {
                    values.mapValues { attributed in
                        let result = NSMutableAttributedString(attributedString: NSAttributedString(attributed))
                        result.enumerateAttribute(.font, in: NSRange(location: 0, length: result.length)) { attr, span, _ in
                            let traits = (attr as? NSFont)?.fontDescriptor.symbolicTraits ?? []
                            let styled = NSFont(descriptor: font.fontDescriptor.withSymbolicTraits(traits), size: value.textStyle.size) ?? font
                            result.addAttribute(.font, value: styled, range: span)
                        }
                        result.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: result.length))
                        return result
                    }
                }
                left = convert(CodeGem.highlighted(value.file, side: "LEFT")); right = convert(CodeGem.highlighted(value.file, side: "RIGHT"))
                contentWidth = max(800, (Array(left.values) + Array(right.values)).map { $0.size().width + 100 }.max() ?? 800)
            }
            if changed || modeChanged || lastRevision != value.revision {
                rows = value.file.lines.flatMap { line -> [RenderRow] in
                    [.code(line)] + (value.annotations[line.id] == nil ? [] : [.annotation(line.id)])
                }
                if value.outside != nil { rows.append(.outside) }
                lastRevision = value.revision; lastUnified = value.unified
                heights = Dictionary(uniqueKeysWithValues: rows.indices.compactMap { row in
                    annotationHeights[annotationKey(row)].map { (row, $0) }
                })
                container?.table.reloadData()
                if changed { container?.table.scrollRowToVisible(0) }
            } else {
                // Only live annotation hosts need updating when reply/resolve state changes.
                let visible = container?.table.rows(in: container?.table.visibleRect ?? .zero) ?? NSRange(location: 0, length: 0)
                let start = visible.location == NSNotFound ? 0 : visible.location
                for row in start..<min(rows.count, start + visible.length) {
                    guard case .code = rows[row] else {
                        if let host = container?.table.view(atColumn: 0, row: row, makeIfNecessary: false) as? NativeAnnotationCell {
                            host.host.rootView = annotationView(at: row)
                            measureHost(host, row: row)
                        }
                        continue
                    }
                }
            }
            if let container {
                let background = NSColor(CodeGem.background)
                container.layer?.backgroundColor = background.cgColor
                container.scroll.backgroundColor = background
                container.table.backgroundColor = background
            }
            configureScrollers(); redraw()
            if !value.navigationID.isEmpty, lastNavigationID != value.navigationID {
                lastNavigationID = value.navigationID
                let target = rows.firstIndex { row in
                    switch row {
                    case .annotation(let id): return id == value.navigationRow
                    case .outside: return value.navigationRow == -1
                    case .code: return false
                    }
                }
                if let target {
                    let codeID = value.navigationStartRow ?? value.navigationRow
                    navigationTopRow = rows.firstIndex { row in
                        if case .code(let line) = row { return line.id == codeID }
                        return false
                    } ?? target
                    alignNavigationToTop()
                }
            }
        }
        func alignNavigationToTop() {
            guard let container, let row = navigationTopRow, rows.indices.contains(row) else { return }
            let table = container.table
            table.layoutSubtreeIfNeeded()
            let top = table.rect(ofRow: row).minY
            // Permit the final comment's code line to reach the top too.
            container.scroll.contentInsets.bottom = max(0, container.scroll.contentSize.height - (table.bounds.height - top))
            table.scroll(NSPoint(x: table.visibleRect.minX, y: top))
        }
        func annotationKey(_ row: Int) -> String {
            guard rows.indices.contains(row) else { return "invalid" }
            let anchor: String
            switch rows[row] {
            case .annotation(let id): anchor = "line-\(id)"
            case .outside: anchor = "outside"
            case .code(let line): anchor = "code-\(line.id)"
            }
            return anchor + (parent?.unified == true ? "-unified" : "-split")
        }
        func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
            let view = NSTableRowView()
            view.wantsLayer = true
            view.layer?.masksToBounds = true
            return view
        }
        func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
        func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
            if case .code = rows[row] { return max(22, (parent?.textStyle.size ?? 12) + 10) }
            return heights[row] ?? 180
        }
        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            if case .code(let line) = rows[row] {
                let cell = (tableView.makeView(withIdentifier: NSUserInterfaceItemIdentifier("code"), owner: nil) as? NativeCodeCell) ?? NativeCodeCell()
                cell.wantsLayer = true; cell.layer?.masksToBounds = true
                cell.identifier = NSUserInterfaceItemIdentifier("code"); cell.owner = self; cell.line = line
                cell.setAccessibilityElement(true); cell.setAccessibilityRole(.staticText)
                cell.setAccessibilityLabel("Original \(line.old.map(String.init) ?? "") Modified \(line.new.map(String.init) ?? ""): \(line.text)")
                cell.setAccessibilityCustomActions([NSAccessibilityCustomAction(name: "Add inline comment", target: cell, selector: #selector(NativeCodeCell.addAccessibleComment))])
                cell.toolTip = nil; cell.needsLayout = true
                cell.needsDisplay = true
                return cell
            }
            let key = annotationKey(row)
            if let host = annotationHosts[key] { host.host.rootView = annotationView(at: row); measureHost(host, row: row); return host }
            let host = NativeAnnotationCell(rootView: annotationView(at: row))
            annotationHosts[key] = host
            measureHost(host, row: row)
            return host
        }
        func measureHost(_ host: NativeAnnotationCell, row: Int) {
            guard heights[row] == nil else { return }
            let expectedIdentity = identity, expectedKey = annotationKey(row)
            Task { @MainActor [weak self, weak host] in
                guard let self, host != nil, self.identity == expectedIdentity, self.annotationKey(row) == expectedKey else { return }
                // Measure outside NSTableView: its current placeholder frame can
                // otherwise constrain the hosting view's fitting size.
                let probe = NSHostingView(rootView: self.annotationView(at: row))
                probe.frame.size.width = max(100, self.container?.table.bounds.width ?? 800)
                probe.layoutSubtreeIfNeeded()
                self.measured(probe.fittingSize.height, row: row)
            }
        }
        func annotationView(at row: Int) -> AnyView {
            guard let parent, rows.indices.contains(row) else { return AnyView(EmptyView()) }
            let content: AnyView
            switch rows[row] {
            case .annotation(let id): content = parent.annotations[id] ?? AnyView(EmptyView())
            case .outside: content = parent.outside ?? AnyView(EmptyView())
            case .code: return AnyView(EmptyView())
            }
            let width = max(100, (container?.table.tableColumns.first?.width ?? 800) - 16)
            let expectedIdentity = identity, expectedMode = parent.unified
            let expectedKey = annotationKey(row)
            return AnyView(content.frame(width: width).fixedSize(horizontal: false, vertical: true)
                .background(GeometryReader { proxy in Color.clear.preference(key: NativeAnnotationHeight.self, value: proxy.size.height) })
                .onPreferenceChange(NativeAnnotationHeight.self) { [weak self] height in
                    Task { @MainActor in
                        guard let self, self.identity == expectedIdentity, self.parent?.unified == expectedMode, self.annotationKey(row) == expectedKey else { return }
                        self.measured(height, row: row)
                    }
                })
        }
        func measured(_ height: CGFloat, row: Int) {
            guard rows.indices.contains(row), abs((heights[row] ?? 180) - height) > 0.5 else { return }
            heights[row] = max(1, ceil(height)); annotationHeights[annotationKey(row)] = heights[row]; container?.table.noteHeightOfRows(withIndexesChanged: IndexSet(integer: row))
            alignNavigationToTop()
        }
        func resized() {
            guard let table = container?.table, abs(table.bounds.width - lastWidth) > 1 else { return }
            lastWidth = table.bounds.width
            let indices = IndexSet(rows.indices.filter { if case .code = rows[$0] { return false }; return true })
            heights.removeAll(); annotationHeights.removeAll()
            for row in indices { if let host = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? NativeAnnotationCell { host.host.rootView = annotationView(at: row); measureHost(host, row: row) } }
            table.noteHeightOfRows(withIndexesChanged: indices); configureScrollers(); redraw()
        }
        func configureScrollers() {
            guard let parent, let container else { return }
            container.unified = parent.unified
            let viewport = max(1, container.table.bounds.width / (parent.unified ? 1 : 2))
            let maximum = max(0, contentWidth - viewport)
            for (index, scroller) in container.horizontal.enumerated() {
                offsets[index] = min(offsets[index], maximum)
                scroller.knobProportion = min(1, viewport / contentWidth)
                scroller.doubleValue = maximum == 0 ? 0 : Double(offsets[index] / maximum)
                scroller.isEnabled = maximum > 0
            }
        }
        func scroll(side: Int, value: CGFloat) {
            guard let parent, let container else { return }
            let viewport = container.table.bounds.width / (parent.unified ? 1 : 2)
            offsets[side] = min(max(0, value), max(0, contentWidth - viewport))
            configureScrollers(); redraw()
        }
        func redraw() {
            guard let table = container?.table else { return }
            let visible = table.rows(in: table.visibleRect)
            guard visible.location != NSNotFound else { return }
            for row in visible.location..<min(rows.count, NSMaxRange(visible)) {
                table.view(atColumn: 0, row: row, makeIfNecessary: false)?.needsDisplay = true
            }
        }
        func begin(_ event: NSEvent) {
            navigationTopRow = nil
            guard let table = container?.table, let parent else { return }
            let point = table.convert(event.locationInWindow, from: nil)
            let row = table.row(at: point)
            guard rows.indices.contains(row), case .code(let line) = rows[row], line.kind != .header else { return }
            let side = parent.unified ? (line.kind == .removed ? "LEFT" : "RIGHT") : (point.x < table.bounds.width / 2 ? "LEFT" : "RIGHT")
            guard (side == "LEFT" ? line.old : line.new) != nil else { return }
            mouseOrigin = point; didDrag = false
            let localX = parent.unified || side == "LEFT" ? point.x : point.x - table.bounds.width / 2
            clickedAdd = localX < 28
            dragStart = line.id; dragSide = side; range = LineRange.selection(file: parent.file, from: line.id, to: line.id, side: side)
            redraw()
        }
        func drag(_ event: NSEvent) {
            guard let table = container?.table, let parent, let start = dragStart else { return }
            let point = table.convert(event.locationInWindow, from: nil)
            if abs(point.x - mouseOrigin.x) + abs(point.y - mouseOrigin.y) > 2 { didDrag = true }
            table.autoscroll(with: event)
            let row = table.row(at: table.convert(event.locationInWindow, from: nil))
            guard rows.indices.contains(row), case .code(let line) = rows[row] else { return }
            range = LineRange.selection(file: parent.file, from: start, to: line.id, side: dragSide); redraw()
        }
        func end() {
            defer { dragStart = nil; range = nil; redraw() }
            guard let parent, let range, didDrag || clickedAdd else { return }
            parent.comment(CommentTarget(file: parent.file.id, line: range.end, startLine: range.start == range.end ? nil : range.start, side: dragSide))
        }
    }
}
private struct NativeAnnotationHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
@MainActor final class DiffScrollContainer: NSView {
    let scroll = NSScrollView(), table = NativeDiffTable()
    let horizontal = [NSScroller(frame: NSRect(x: 0, y: 0, width: 100, height: 14)), NSScroller(frame: NSRect(x: 0, y: 0, width: 100, height: 14))]
    let labels = [NSTextField(labelWithString: "Original"), NSTextField(labelWithString: "Modified")]
    var onResize: (() -> Void)?, onHorizontalScroll: ((Int, CGFloat) -> Void)?
    var unified = false { didSet { if oldValue != unified { needsLayout = true } } }
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor(CodeGem.background).cgColor
        scroll.documentView = table; scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true
        scroll.drawsBackground = true; scroll.backgroundColor = NSColor(CodeGem.background)
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("diff")); column.resizingMask = .autoresizingMask
        table.addTableColumn(column); table.headerView = nil; table.intercellSpacing = .zero; table.rowHeight = 22
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle; table.backgroundColor = NSColor(CodeGem.background)
        table.usesAutomaticRowHeights = false
        table.selectionHighlightStyle = .none; table.allowsEmptySelection = true; table.focusRingType = .none
        addSubview(scroll)
        for label in labels { label.font = .systemFont(ofSize: 11); label.textColor = .secondaryLabelColor; label.alignment = .center; addSubview(label) }
        for (index, scroller) in horizontal.enumerated() {
            scroller.scrollerStyle = .legacy
            scroller.tag = index; scroller.target = self; scroller.action = #selector(horizontalChanged(_:))
            addSubview(scroller)
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layout() {
        super.layout()
        let bar: CGFloat = 14, header: CGFloat = unified ? 0 : 20
        scroll.frame = NSRect(x: 0, y: bar, width: bounds.width, height: max(0, bounds.height - bar - header))
        labels[0].stringValue = "Original"
        labels[0].isHidden = unified
        labels[0].frame = NSRect(x: 0, y: max(0, bounds.height - header), width: bounds.width / (unified ? 1 : 2), height: 18)
        labels[1].isHidden = unified
        labels[1].frame = NSRect(x: bounds.width / 2, y: max(0, bounds.height - header), width: bounds.width / 2, height: 18)
        table.frame.size.width = scroll.contentSize.width
        table.tableColumns.first?.width = scroll.contentSize.width
        horizontal[0].frame = NSRect(x: 0, y: 0, width: bounds.width / (unified ? 1 : 2), height: bar)
        horizontal[1].isHidden = unified
        horizontal[1].frame = NSRect(x: bounds.width / 2, y: 0, width: bounds.width / 2, height: bar)
        onResize?()
    }
    @objc func horizontalChanged(_ sender: NSScroller) {
        guard let owner = table.owner else { return }
        let viewport = table.bounds.width / (unified ? 1 : 2)
        let maximum = max(0, owner.contentWidth - viewport)
        var value = CGFloat(sender.doubleValue) * maximum
        switch sender.hitPart {
        case .decrementPage: value = owner.offsets[sender.tag] - viewport * 0.8
        case .incrementPage: value = owner.offsets[sender.tag] + viewport * 0.8
        default: break
        }
        onHorizontalScroll?(sender.tag, value)
    }
}
@MainActor final class NativeDiffTable: NSTableView {
    weak var owner: VirtualDiffView.Coordinator?
    override func mouseDown(with event: NSEvent) { owner?.begin(event) }
    override func mouseDragged(with event: NSEvent) { owner?.drag(event) }
    override func mouseUp(with event: NSEvent) { owner?.end() }
    override func scrollWheel(with event: NSEvent) {
        if abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY), let owner, let parent = owner.parent {
            let point = convert(event.locationInWindow, from: nil)
            let side = parent.unified || point.x < bounds.width / 2 ? 0 : 1
            owner.scroll(side: side, value: owner.offsets[side] - event.scrollingDeltaX)
        } else { owner?.navigationTopRow = nil; super.scrollWheel(with: event) }
    }
}
// NSTableView controls the cell frame; the hosting view must follow that
// frame rather than imposing its own cached intrinsic size after row resizing.
@MainActor final class NativeAnnotationCell: NSView {
    let host: NSHostingView<AnyView>
    init(rootView: AnyView) {
        host = NSHostingView(rootView: rootView)
        super.init(frame: .zero)
        wantsLayer = true; layer?.masksToBounds = true
        host.sizingOptions = []
        host.autoresizingMask = [.width, .height]
        addSubview(host)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layout() {
        super.layout()
        host.frame = bounds
    }
}
@MainActor final class NativeCodeCell: NSView {
    weak var owner: VirtualDiffView.Coordinator?
    var line: DiffLine?
    override var isFlipped: Bool { true }
    override func layout() {
        super.layout()
        removeAllToolTips()
        guard let parent = owner?.parent, let line, line.kind != .header else { return }
        let sides = parent.unified ? [line.kind == .removed ? "LEFT" : "RIGHT"] : ["LEFT", "RIGHT"]
        let width = bounds.width / CGFloat(sides.count)
        for (index, side) in sides.enumerated() {
            guard !((side == "LEFT" && line.old == nil) || (side == "RIGHT" && line.new == nil)) else { continue }
            addToolTip(NSRect(x: CGFloat(index) * width + 5, y: 2, width: 18, height: 18), owner: self, userData: nil)
        }
    }
    @objc func view(_ view: NSView, stringForToolTip tag: Int, point: NSPoint, userData: UnsafeMutableRawPointer?) -> String { "Comment" }
    override func hitTest(_ point: NSPoint) -> NSView? { nil } // Table owns range selection across recycled rows.
    @objc func addAccessibleComment() -> Bool { accessibilityPerformPress() }
    override func accessibilityPerformPress() -> Bool {
        guard let owner, let parent = owner.parent, let line, line.kind != .header else { return false }
        let side = line.new != nil ? "RIGHT" : "LEFT"
        guard let number = side == "RIGHT" ? line.new : line.old else { return false }
        parent.comment(CommentTarget(file: parent.file.id, line: number, side: side))
        return true
    }
    override func draw(_ dirtyRect: NSRect) {
        guard let owner, let parent = owner.parent, let line else { return }
        NSColor(CodeGem.background).setFill(); bounds.fill()
        let sides = parent.unified ? [line.kind == .removed ? "LEFT" : "RIGHT"] : ["LEFT", "RIGHT"]
        let width = bounds.width / CGFloat(sides.count)
        for (index, side) in sides.enumerated() {
            let pane = NSRect(x: CGFloat(index) * width, y: 0, width: width, height: bounds.height)
            guard parent.unified || !((side == "LEFT" && line.kind == .added) || (side == "RIGHT" && line.kind == .removed)) else { continue }
            NSGraphicsContext.saveGraphicsState(); pane.clip()
            if line.kind == .added || line.kind == .removed {
                (line.kind == .added ? NSColor.systemGreen : NSColor.systemRed).withAlphaComponent(0.12).setFill(); pane.fill()
            }
            let number = side == "LEFT" ? line.old : line.new
            if let range = owner.range, owner.dragSide == side, let number, (range.start...range.end).contains(number) {
                NSColor(CodeGem.selection).withAlphaComponent(0.35).setFill(); pane.fill()
            }
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedSystemFont(ofSize: parent.textStyle.size, weight: .regular), .foregroundColor: NSColor(CodeGem.gutter)]
            if line.kind != .header {
                // Draw a crisp 14 pt plus in an 18 pt rounded target; the
                // previous text glyph was too small at the 12 pt code font.
                let addRect = NSRect(x: pane.minX + 5, y: 2, width: 18, height: 18)
                NSColor(AppTheme.secondary).withAlphaComponent(0.14).setFill()
                NSBezierPath(roundedRect: addRect, xRadius: 4, yRadius: 4).fill()
                NSColor(AppTheme.secondary).setStroke()
                let plus = NSBezierPath()
                plus.lineWidth = 1.6
                plus.lineCapStyle = .round
                plus.move(to: NSPoint(x: addRect.midX - 4, y: addRect.midY))
                plus.line(to: NSPoint(x: addRect.midX + 4, y: addRect.midY))
                plus.move(to: NSPoint(x: addRect.midX, y: addRect.midY - 4))
                plus.line(to: NSPoint(x: addRect.midX, y: addRect.midY + 4))
                plus.stroke()
                if let number {
                    let text = String(number) as NSString
                    text.draw(at: NSPoint(x: pane.minX + 62 - text.size(withAttributes: attrs).width, y: 3), withAttributes: attrs)
                }
                (line.kind == .added ? "+" : line.kind == .removed ? "−" : " " as NSString).draw(at: NSPoint(x: pane.minX + 70, y: 3), withAttributes: attrs)
            }
            let codeRect = NSRect(x: pane.minX + 88, y: 0, width: max(0, width - 88), height: bounds.height); codeRect.clip()
            let text = (side == "LEFT" ? owner.left : owner.right)[line.id] ?? NSAttributedString(string: line.text, attributes: attrs)
            text.draw(at: NSPoint(x: codeRect.minX - owner.offsets[parent.unified ? 0 : index], y: 3))
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}

struct DiffAnnotationRow: View {
    @Bindable var store: ReviewStore
    let pr: PullRequest
    let file: ChangedFile
    let row: Int
    let unified: Bool
    var body: some View {
        if unified {
            VStack(spacing: 0) {
                InlineThreadGroup(store: store, pr: pr, file: file, row: row)
                InlineDraftGroup(store: store, pr: pr, file: file, row: row)
            }
        } else {
            HStack(alignment: .top, spacing: 0) {
                side("LEFT").frame(maxWidth: .infinity)
                side("RIGHT").frame(maxWidth: .infinity)
            }
        }
    }
    func side(_ side: String) -> some View {
        VStack(spacing: 0) {
            InlineThreadGroup(store: store, pr: pr, file: file, row: row, side: side)
            InlineDraftGroup(store: store, pr: pr, file: file, row: row, side: side)
        }
    }
}
