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

// Menu shortcuts own Cmd+[ / Cmd+]; these aliases avoid duplicate menu items.
struct HistoryArrowShortcuts: NSViewRepresentable {
    let actions: WorkspaceActions
    func makeNSView(context: Context) -> NSView { let view = NSView(); context.coordinator.view = view; return view }
    func updateNSView(_ view: NSView, context: Context) { context.coordinator.actions = actions }
    func makeCoordinator() -> Coordinator { Coordinator(actions) }
    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) { coordinator.stop() }
    @MainActor final class Coordinator {
        weak var view: NSView?
        var actions: WorkspaceActions
        private var monitor: Any?
        init(_ actions: WorkspaceActions) {
            self.actions = actions
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let window = self.view?.window, event.window === window,
                      event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command else { return event }
                if event.keyCode == 123, self.actions.backEnabled { self.actions.back(); return nil }
                if event.keyCode == 124, self.actions.forwardEnabled { self.actions.forward(); return nil }
                return event
            }
        }
        func stop() { if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil }
    }
}
