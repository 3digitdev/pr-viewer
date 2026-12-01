import AppKit
import SwiftUI

/// Explicit widths prevent split-view intrinsic content from expanding sidebars.
struct WorkspacePaneDivider: NSViewRepresentable {
    @Binding var width: CGFloat
    let maximum: CGFloat
    let enabled: Bool

    func makeNSView(context: Context) -> Handle { Handle() }
    func updateNSView(_ view: Handle, context: Context) {
        view.resize = { width = min(maximum, max(200, $0)) }
        view.currentWidth = width
        view.enabled = enabled
        view.lineColor = NSColor(AppTheme.divider)
        view.toolTip = enabled ? "Drag to resize pane" : nil
        view.needsDisplay = true
        view.window?.invalidateCursorRects(for: view)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: Handle, context: Context) -> CGSize? {
        CGSize(width: enabled ? 7 : 1, height: proposal.height ?? 0)
    }

    final class Handle: NSView {
        var resize: (CGFloat) -> Void = { _ in }
        var currentWidth: CGFloat = 200
        var enabled = true
        var lineColor = NSColor.separatorColor
        private var origin: (x: CGFloat, width: CGFloat)?
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() {
            if enabled { addCursorRect(bounds, cursor: .resizeLeftRight) }
        }
        override func mouseDown(with event: NSEvent) {
            if enabled { origin = (event.locationInWindow.x, currentWidth) }
        }
        override func mouseDragged(with event: NSEvent) {
            guard enabled, let origin else { return }
            resize(origin.width + event.locationInWindow.x - origin.x)
        }
        override func mouseUp(with event: NSEvent) { origin = nil }
        override func draw(_ dirtyRect: NSRect) {
            lineColor.setFill()
            NSRect(x: floor(bounds.midX), y: 0, width: 1, height: bounds.height).fill()
        }
    }
}
