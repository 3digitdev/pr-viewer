import SwiftUI

struct WorkspaceActions {
    var backEnabled: Bool
    var forwardEnabled: Bool
    var back: () -> Void
    var forward: () -> Void
    var enabled: Bool
    var switchViewEnabled: Bool
    var showReviewView: () -> Void
    var showMyPRsView: () -> Void
    var refreshEnabled: Bool
    var reviewEnabled: Bool
    var previousPageEnabled: Bool
    var nextPageEnabled: Bool
    var search: () -> Void
    var quickSearch: () -> Void
    var focusPRs: () -> Void
    var focusFiles: () -> Void
    var diff: () -> Void
    var conversations: () -> Void
    var refresh: () -> Void
    var openURL: () -> Void
    var openRepository: () -> Void
    var previousPR: () -> Void
    var nextPR: () -> Void
    var previousFile: () -> Void
    var nextFile: () -> Void
    var previousPage: () -> Void
    var nextPage: () -> Void
    var finishReview: () -> Void
}
struct WorkspaceActionsKey: FocusedValueKey { typealias Value = WorkspaceActions }
extension FocusedValues {
    var workspaceActions: WorkspaceActions? {
        get { self[WorkspaceActionsKey.self] }
        set { self[WorkspaceActionsKey.self] = newValue }
    }
}
struct ReviewMenuCommands: SwiftUI.Commands {
    @FocusedValue(\.workspaceActions) private var actions
    var body: some SwiftUI.Commands {
        CommandGroup(after: .newItem) {
            Button("Open Pull Request URL…") { actions?.openURL() }.keyboardShortcut("o").disabled(actions?.enabled != true)
            Button("Open Local Repository…") { actions?.openRepository() }.keyboardShortcut("o", modifiers: [.command, .shift]).disabled(actions?.enabled != true)
        }
        CommandMenu("Review") {
            Button("Back") { actions?.back() }.keyboardShortcut("[").disabled(actions?.backEnabled != true)
            Button("Forward") { actions?.forward() }.keyboardShortcut("]").disabled(actions?.forwardEnabled != true)
            Divider()
            Button("Find Pull Request…") { actions?.quickSearch() }.keyboardShortcut("k").disabled(actions?.enabled != true)
            Button("Search Pull Requests") { actions?.search() }.keyboardShortcut("f").disabled(actions?.enabled != true)
            Button("Refresh") { actions?.refresh() }.keyboardShortcut("r").disabled(actions?.refreshEnabled != true)
            Divider()
            Button("PR Review") { actions?.showReviewView() }.keyboardShortcut("1").disabled(actions?.switchViewEnabled != true)
            Button("My PRs") { actions?.showMyPRsView() }.keyboardShortcut("2").disabled(actions?.switchViewEnabled != true)
            Divider()
            Button("Focus Pull Requests") { actions?.focusPRs() }.disabled(actions?.enabled != true)
            Button("Focus Changed Files") { actions?.focusFiles() }.disabled(actions?.enabled != true)
            Button("Show Diff") { actions?.diff() }.keyboardShortcut("3").disabled(actions?.enabled != true)
            Button("Show Conversations") { actions?.conversations() }.keyboardShortcut("4").disabled(actions?.enabled != true)
            Divider()
            Button("Previous Pull Request") { actions?.previousPR() }.keyboardShortcut(.upArrow, modifiers: [.command, .option]).disabled(actions?.enabled != true)
            Button("Next Pull Request") { actions?.nextPR() }.keyboardShortcut(.downArrow, modifiers: [.command, .option]).disabled(actions?.enabled != true)
            Button("Previous File") { actions?.previousFile() }.keyboardShortcut(.upArrow, modifiers: [.command, .control]).disabled(actions?.enabled != true)
            Button("Next File") { actions?.nextFile() }.keyboardShortcut(.downArrow, modifiers: [.command, .control]).disabled(actions?.enabled != true)
            Divider()
            Button("Previous Page") { actions?.previousPage() }.keyboardShortcut(.leftArrow, modifiers: [.command, .option]).disabled(actions?.previousPageEnabled != true)
            Button("Next Page") { actions?.nextPage() }.keyboardShortcut(.rightArrow, modifiers: [.command, .option]).disabled(actions?.nextPageEnabled != true)
            Divider()
            Button("Finish Review…") { actions?.finishReview() }.keyboardShortcut(.return, modifiers: [.command, .shift]).disabled(actions?.reviewEnabled != true)
        }
    }
}
enum ListNavigation {
    static func destination<ID: Equatable>(in ids: [ID], selected: ID?, direction: Int) -> ID? {
        guard !ids.isEmpty else { return nil }
        guard let selected, let index = ids.firstIndex(of: selected) else { return direction < 0 ? ids.last : ids.first }
        let next = index + direction
        return ids[ min(max(next, 0), ids.count - 1) ]
    }
}
