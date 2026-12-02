import SwiftUI
import AppKit

// Addresses only: history must not retain evicted diffs, comments or PR payloads.
struct WorkspaceVisit: Hashable {
    let location: WorkspaceLocation
    let repository: String
    let prID: String?
    let tab: String
    let author: String?
}
@MainActor @Observable final class ViewHistory<Value: Equatable> {
    private(set) var entries: [Value] = []
    private(set) var index = -1
    var current: Value? { entries.indices.contains(index) ? entries[index] : nil }
    func clear() { entries = []; index = -1 }
    func record(_ value: Value) {
        guard current != value else { return }
        entries = Array(entries.prefix(index + 1)); entries.append(value)
        if entries.count > 100 { entries.removeFirst(entries.count - 100) }
        index = entries.count - 1
    }
    func destination(_ direction: Int) -> Value? {
        let next = index + direction
        return entries.indices.contains(next) ? entries[next] : nil
    }
    func move(_ direction: Int) { if destination(direction) != nil { index += direction } }
}

// One deliberate horizontal gesture, independent of the natural-scroll preference.
struct HistorySwipe {
    private var horizontal: CGFloat = 0
    private var vertical: CGFloat = 0
    private var eligible = false
    mutating func begin(allowed: Bool) { horizontal = 0; vertical = 0; eligible = allowed }
    mutating func add(x: CGFloat, y: CGFloat) { horizontal += x; vertical += abs(y) }
    mutating func end(cancelled: Bool = false) -> Int? {
        defer { eligible = false }
        guard eligible, !cancelled, abs(horizontal) >= 60, abs(horizontal) > vertical * 1.5 else { return nil }
        // Finger-left goes back; finger-right goes forward.
        return horizontal > 0 ? 1 : -1
    }
}

// Menu shortcuts own Cmd+[ / Cmd+]; these aliases avoid duplicate menu items.
struct HistoryArrowShortcuts: NSViewRepresentable {
    let actions: WorkspaceActions
    @Binding var commandHeld: Bool
    func makeNSView(context: Context) -> NSView { let view = NSView(); context.coordinator.view = view; return view }
    func updateNSView(_ view: NSView, context: Context) { context.coordinator.actions = actions; context.coordinator.commandHeld = $commandHeld }
    func makeCoordinator() -> Coordinator { Coordinator(actions, commandHeld: $commandHeld) }
    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) { coordinator.stop() }
    @MainActor final class Coordinator {
        weak var view: NSView?
        var actions: WorkspaceActions
        var commandHeld: Binding<Bool>
        private var resignObserver: NSObjectProtocol?
        private var monitor: Any?
        private var swipe = HistorySwipe()
        private var tracking = false
        private var checkedScroll = false
        init(_ actions: WorkspaceActions, commandHeld: Binding<Bool>) {
            self.actions = actions
            self.commandHeld = commandHeld
            resignObserver = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.commandHeld.wrappedValue = false }
            }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .scrollWheel, .swipe, .flagsChanged]) { [weak self] event in
                guard let self, let window = self.view?.window, event.window === window else { return event }
                if event.type == .flagsChanged {
                    self.commandHeld.wrappedValue = event.modifierFlags.contains(.command)
                    return event
                }
                // Discrete three-finger page swipes are delivered by AppKit only
                // when configured by the user; don't gate them on the two-finger preference.
                if event.type == .swipe {
                    guard window.attachedSheet == nil, abs(event.deltaX) > abs(event.deltaY) else { return event }
                    return self.navigate(event.deltaX > 0 ? -1 : 1) ? nil : event
                }
                if event.type == .scrollWheel { return self.scroll(event, window: window) }
                guard event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command else { return event }
                if event.keyCode == 123, self.actions.backEnabled { self.actions.back(); return nil }
                if event.keyCode == 124, self.actions.forwardEnabled { self.actions.forward(); return nil }
                return event
            }
        }
        private func navigate(_ direction: Int) -> Bool {
            if direction == -1, actions.backEnabled { actions.back(); return true }
            if direction == 1, actions.forwardEnabled { actions.forward(); return true }
            return false
        }
        private func scroll(_ event: NSEvent, window: NSWindow) -> NSEvent? {
            // Query live, rather than caching: Off and three-finger-only must
            // leave two-finger horizontal scrolling alone, including after settings change.
            guard NSEvent.isSwipeTrackingFromScrollEventsEnabled else {
                tracking = false; swipe.begin(allowed: false)
                return event
            }
            guard event.hasPreciseScrollingDeltas, event.momentumPhase.isEmpty else { return event }
            if event.phase.contains(.began) || (!tracking && event.phase.contains(.changed)) {
                tracking = true; checkedScroll = false
                swipe.begin(allowed: window.attachedSheet == nil &&
                            event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty)
            }
            if tracking, !checkedScroll, abs(event.scrollingDeltaX) + abs(event.scrollingDeltaY) > 0 {
                checkedScroll = true
                // Let a horizontally scrollable view consume movement while it has
                // content in that direction; at its edge, allow browser-style history.
                var target = window.contentView?.hitTest(event.locationInWindow)
                var blocked = false
                while let current = target {
                    if let scroll = current as? NSScrollView, let document = scroll.documentView {
                        let clip = scroll.contentView.bounds
                        let maximum = max(0, document.frame.width - clip.width)
                        if maximum > 1 && ((event.scrollingDeltaX < 0 && clip.minX < maximum - 1) ||
                                           (event.scrollingDeltaX > 0 && clip.minX > 1)) { blocked = true }
                    }
                    if let text = current as? NSTextView, text.isEditable { blocked = true }
                    if let field = current as? NSTextField, field.isEditable { blocked = true }
                    target = current.superview
                }
                if blocked { swipe.begin(allowed: false) }
            }
            swipe.add(x: event.scrollingDeltaX * (event.isDirectionInvertedFromDevice ? 1 : -1), y: event.scrollingDeltaY)
            if event.phase.contains(.ended) || event.phase.contains(.cancelled) {
                tracking = false
                if let direction = swipe.end(cancelled: event.phase.contains(.cancelled)), navigate(direction) { return nil }
            }
            return event
        }
        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil
            if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }; resignObserver = nil
            commandHeld.wrappedValue = false
        }
    }
}
